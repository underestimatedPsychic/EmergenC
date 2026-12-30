#!/usr/bin/env python3
"""Ask the local llama.cpp model using the drive's indexed documents.

Flow (deterministic retrieve -> prompt -> answer -> verify):

1. Retrieve: SQLite chunks (``docsindex.search``) and ZIM hits
   (``docsindex.search_zim``) are ranked in two separate lists and interleaved
   by rank position - a BM25 score is never compared with a Xapian score.
   Per-source budgets are explicit (``--sql-chunks``, ``--sql-docs``,
   ``--per-doc``, ``--zim-per-zim``, ``--zim-max``).
2. Prompt: the excerpts are numbered ``[1..N]``; the model must cite every
   claim as ``[n]`` and quote the supporting words.
3. Answer: by default a free loopback port is chosen and the drive's build is
   started for the question, then stopped again on exit, on Ctrl-C, and on kill
   of the wrapper (no orphan children).  An existing server is only reused when
   ``--reuse-server`` asks for it (or an explicit ``--port`` names it) and
   ``/v1/models`` confirms a live llama-server there; a port held by anything
   else is never mistaken for one.
4. Verify: the Sources block is built from the retrieved excerpts (never from
   the model's text); every ``[n]`` must be a retrieved source, every citation
   must have a quote in its sentence, and a quote of >= 20 characters must be
   found in the cited chunk after normalisation (whitespace, markup, case,
   curly quotes, de-hyphenated line breaks).

Examples
--------
    python ask_docs.py "How much chlorine per litre for clear water?"
    python ask_docs.py --sources-only "sourdough starter"
    python ask_docs.py --gpu --model gemma-4-12b-it-Q4_K_M.gguf "..."
"""

from __future__ import annotations

import argparse
import atexit
import json
import os
import re
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import docsindex

NO_SOURCE_SENTINEL = "NO_SOURCE_FOUND"
CITATION_RE = re.compile(r"\[(\d+)\]")
QUOTE_RE = re.compile(
    r'"([^"\n]{3,})"|\u201c([^\u201d\n]{3,})\u201d|\u2018([^\u2019\n]{3,})\u2019'
)
SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?])\s+|\n+")
THINK_RE = re.compile(r"(?is)<think>.*?</think>")
MIN_QUOTE_FOR_MATCH = 20

SYSTEM_RULES = (
    "You answer questions using ONLY the numbered source excerpts below.\n"
    "Rules:\n"
    "1. Every factual sentence ends with the excerpt number in square brackets, like [2].\n"
    "2. After a citation, quote the exact supporting words from that excerpt in double quotes.\n"
    "3. Do not use any knowledge beyond the excerpts.\n"
    "4. If the excerpts do not answer the question, reply with exactly "
    + NO_SOURCE_SENTINEL
    + " and nothing else.\n"
    'Example: Two drops per litre are enough for clear water [2]: "two drops per litre".\n'
)

DEFAULT_PROBE_PORT = 8080
DEFAULT_MODEL_ID = "local-model"

DEFAULT_SQL_CHUNKS = 8
DEFAULT_SQL_DOCS = 4
DEFAULT_PER_DOC = 2
DEFAULT_ZIM_PER_ZIM = 2
DEFAULT_ZIM_MAX = 6
DEFAULT_CTX = 8192
DEFAULT_ANSWER_TOKENS = 512
PROMPT_OVERHEAD_TOKENS = 512
CHARS_PER_TOKEN = 4

_ACTIVE_CHILD = None


# --------------------------------------------------------------------------- #
# Retrieval
# --------------------------------------------------------------------------- #


def _stop_embed_server():
    try:
        import vectors
        vectors.stop_shared_embed_server()
    except Exception:
        pass


def retrieve(query, drive_root=None, index_path=None, sql_chunks=DEFAULT_SQL_CHUNKS,
             sql_docs=DEFAULT_SQL_DOCS, per_doc=DEFAULT_PER_DOC,
             zim_per_zim=DEFAULT_ZIM_PER_ZIM, zim_max=DEFAULT_ZIM_MAX,
             zims=None, use_zim=True, mode="hybrid"):
    """Return numbered source dicts: SQLite and ZIM lists interleaved by rank.

    The SQLite search runs in ``mode`` ("hybrid" by default: keyword + vector RRF via
    docsindex.search_ex, which falls back to keyword results when vectors are absent).
    """
    sql_sources = []
    docs_used = {}
    sql_results = docsindex.search(query, limit=int(sql_chunks), index_path=index_path,
                                   mode=mode, drive_root=drive_root)
    for hit in sql_results:
        path = hit["path"]
        if path not in docs_used:
            if len(docs_used) >= int(sql_docs):
                continue
            docs_used[path] = 0
        if docs_used[path] >= int(per_doc):
            continue
        docs_used[path] += 1
        chunk = docsindex.chunk_by_ord(path, hit.get("ord", 0), index_path=index_path) or {}
        body = chunk.get("body") or hit.get("snippet") or ""
        sql_sources.append({
            "retriever": "sqlite",
            "path": path,
            "title": hit.get("title") or chunk.get("title") or "",
            "heading": hit.get("heading") or chunk.get("heading") or "",
            "page": hit.get("page") if hit.get("page") is not None else chunk.get("page"),
            "snippet": hit.get("snippet") or "",
            "text": body,
        })

    zim_sources = []
    if use_zim:
        for zh in docsindex.search_zim(query, zims=zims, limit_per_zim=int(zim_per_zim),
                                       max_results=int(zim_max), drive_root=drive_root):
            text = docsindex.read_zim_article(zh["zim"], zh["path"], max_chars=1600,
                                             drive_root=drive_root) or zh["snippet"]
            zim_sources.append({
                "retriever": "zim",
                "path": zh["zim"] + "::" + zh["path"],
                "title": zh.get("title") or "",
                "heading": "",
                "page": None,
                "snippet": zh.get("snippet") or "",
                "text": text,
            })

    interleaved = []
    for index in range(max(len(sql_sources), len(zim_sources))):
        if index < len(sql_sources):
            interleaved.append(sql_sources[index])
        if index < len(zim_sources):
            interleaved.append(zim_sources[index])
    for number, source in enumerate(interleaved, start=1):
        source["n"] = number
    return interleaved


# --------------------------------------------------------------------------- #
# Prompt budget
# --------------------------------------------------------------------------- #


def excerpt_label(source):
    parts = [source.get("path") or ""]
    title = (source.get("title") or "").strip()
    heading = (source.get("heading") or "").strip()
    if title or heading:
        detail = " - " + title if title else ""
        if heading and heading != title:
            detail += " > " + heading
        parts.append(detail)
    if source.get("page"):
        parts.append(" [p. %s]" % source["page"])
    if source.get("retriever") == "zim":
        parts.append(" (ZIM)")
    return "".join(parts)


def _excerpt_block(source):
    return "[%d] %s\n\"\"\"%s\"\"\"\n" % (source["n"], excerpt_label(source), source.get("text") or "")


def build_prompt(question, sources, ctx=DEFAULT_CTX, answer_tokens=DEFAULT_ANSWER_TOKENS,
                 overhead_tokens=PROMPT_OVERHEAD_TOKENS, chars_per_token=CHARS_PER_TOKEN):
    """Fit the highest-ranked excerpts into the context budget; return (prompt, kept_sources)."""
    max_chars = max(1000, (int(ctx) - int(answer_tokens) - int(overhead_tokens)) * int(chars_per_token))
    header = "SYSTEM\n%s\n\nEXCERPTS\n" % SYSTEM_RULES
    tail = "\nQUESTION\n%s\n\nANSWER\n" % question
    fixed = len(header) + len(tail)

    kept = []
    used = fixed
    for source in sources:
        block = _excerpt_block(source)
        if used + len(block) > max_chars:
            if not kept:
                # even the best excerpt is too big: truncate it to the budget
                room = max(200, max_chars - used - 40)
                trimmed = dict(source)
                trimmed["text"] = (source.get("text") or "")[:room] + "..."
                kept.append(trimmed)
                used += len(_excerpt_block(trimmed))
            break
        kept.append(source)
        used += len(block)
    if not kept:
        return None, []

    renumbered = []
    for number, source in enumerate(kept, start=1):
        item = dict(source)
        item["n"] = number
        renumbered.append(item)
    body = "".join(_excerpt_block(source) for source in renumbered)
    prompt = header + body + tail
    return prompt, renumbered


# --------------------------------------------------------------------------- #
# Citation check
# --------------------------------------------------------------------------- #


def _quotes_in(sentence):
    found = []
    for groups in QUOTE_RE.findall(sentence):
        for value in groups:
            if value:
                found.append(value)
    return found


def _sentences(text):
    """Split an answer into sentences without breaking a quoted ellipsis apart."""
    safe = text.replace("...", "\u2026")
    return [part for part in SENTENCE_SPLIT_RE.split(safe) if part]


def check_answer(answer, sources):
    """Return a list of warning lines; empty means every citation held up."""
    text = (answer or "").strip()
    if not text:
        return ["\u26a0 answer is empty"]
    known = {int(s["n"]) for s in sources if "n" in s}
    normalised_text = {
        int(s["n"]): docsindex.normalise_for_match(s.get("text") or "")
        for s in sources if "n" in s
    }
    issues = []

    def add(message):
        if message not in issues:
            issues.append(message)

    citations = [int(match.group(1)) for match in CITATION_RE.finditer(text)]
    if not citations:
        if text != NO_SOURCE_SENTINEL and NO_SOURCE_SENTINEL not in text:
            add("\u26a0 answer cites no source")
        return issues

    for number in citations:
        if number not in known:
            add("\u26a0 [%d] is not a retrieved source" % number)

    for sentence in _sentences(text):
        numbers = [int(match.group(1)) for match in CITATION_RE.finditer(sentence)]
        if not numbers:
            continue
        quotes = _quotes_in(sentence)
        for number in numbers:
            if number not in known:
                continue
            if not quotes:
                add("\u26a0 [%d] has no quote" % number)
                continue
            for quote in quotes:
                if len(quote) < MIN_QUOTE_FOR_MATCH:
                    continue
                needle = docsindex.normalise_for_match(quote)
                if needle and needle not in normalised_text.get(number, ""):
                    add("\u26a0 quote for [%d] not found in source" % number)
    return issues


# --------------------------------------------------------------------------- #
# Sources formatting
# --------------------------------------------------------------------------- #


def format_sources(sources):
    lines = ["Sources"]
    for source in sources:
        lines.append("  [%d] %s" % (source["n"], excerpt_label(source)))
    return "\n".join(lines)


# --------------------------------------------------------------------------- #
# llama-server lifecycle (loopback only)
# --------------------------------------------------------------------------- #


def server_health(port, timeout=2.0):
    url = "http://127.0.0.1:%d/health" % int(port)
    try:
        with urllib.request.urlopen(url, timeout=timeout) as response:
            return 200 <= getattr(response, "status", 0) < 300
    except Exception:
        return False


def llama_server_models(port, timeout=2.0):
    """Return the model ids reported by /v1/models, or [] when this is not a llama-server."""
    url = "http://127.0.0.1:%d/v1/models" % int(port)
    try:
        with urllib.request.urlopen(url, timeout=timeout) as response:
            payload = json.loads(response.read().decode("utf-8", "replace"))
    except Exception:
        return []
    data = payload.get("data") if isinstance(payload, dict) else None
    if not isinstance(data, list):
        return []
    models = []
    for item in data:
        if isinstance(item, dict) and item.get("id"):
            models.append(str(item["id"]))
    return models


def is_live_llama_server(port):
    return bool(llama_server_models(port))


def port_is_free(port, host="127.0.0.1"):
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        sock.bind((host, int(port)))
        return True
    except OSError:
        return False
    finally:
        sock.close()


def find_free_port(host="127.0.0.1"):
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        sock.bind((host, 0))
        return int(sock.getsockname()[1])
    finally:
        sock.close()


def resolve_port(requested_port=None, reuse_server=False):
    """Pick the llama-server port: (port, 'reused' | 'start').

    Default: reuse an existing server on 8080 only when /v1/models confirms a live
    llama-server there; otherwise pick a free loopback port and start our own.
    An explicit --port is reused only if /v1/models confirms it, refused if something
    else holds it, and started on otherwise.  --reuse-server requires a live server.
    """
    if requested_port is not None:
        if is_live_llama_server(requested_port):
            return int(requested_port), "reused"
        if reuse_server:
            raise RuntimeError("no live llama-server answers /v1/models on port %d"
                               % int(requested_port))
        if not port_is_free(requested_port):
            raise RuntimeError(
                "port %d is in use by something that is not a llama-server; "
                "omit --port to pick a free loopback port" % int(requested_port))
        return int(requested_port), "start"
    if is_live_llama_server(DEFAULT_PROBE_PORT):
        return int(DEFAULT_PROBE_PORT), "reused"
    if reuse_server:
        raise RuntimeError("no live llama-server answers /v1/models on port %d"
                           % DEFAULT_PROBE_PORT)
    return find_free_port(), "start"


def stop_active_child():
    global _ACTIVE_CHILD
    child = _ACTIVE_CHILD
    _ACTIVE_CHILD = None
    if child is None:
        return
    try:
        if child.poll() is None:
            child.terminate()
            try:
                child.wait(timeout=5)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait(timeout=5)
    except Exception:
        pass


atexit.register(stop_active_child)


def _install_signal_handlers():
    def handler(signum, frame):
        stop_active_child()
        _stop_embed_server()
        raise SystemExit(130)

    for name in ("SIGINT", "SIGTERM"):
        sig = getattr(signal, name, None)
        if sig is None:
            continue
        try:
            signal.signal(sig, handler)
        except (ValueError, OSError):
            pass


def find_llama_server(drive_root, llama_dir=None, gpu=False):
    candidates = []
    if llama_dir:
        candidates.append(Path(llama_dir))
    env = os.environ.get("EMERGENC_LLAMA")
    if env:
        candidates.append(Path(env))
    base = docsindex.resolve_drive_root(drive_root) / "AI" / "llama.cpp"
    for name in (("cuda", "cpu") if gpu else ("cpu", "cuda")):
        candidates.append(base / name)
    for candidate in candidates:
        exe = candidate / "llama-server.exe"
        if exe.is_file():
            return exe
    return None


def find_model(drive_root, model=None, gpu=False):
    root = docsindex.resolve_drive_root(drive_root)
    if model:
        candidate = Path(model)
        if candidate.is_file():
            return candidate
        candidate = root / "AI" / "models" / model
        if candidate.is_file():
            return candidate
    default = "gemma-4-12b-it-Q4_K_M.gguf" if gpu else "Qwen3.5-4B-Q4_K_M.gguf"
    candidate = root / "AI" / "models" / default
    return candidate if candidate.is_file() else None


def ensure_server(port, server_path, model_path, ctx, gpu=False, startup_timeout=600,
                  alias=DEFAULT_MODEL_ID, allow_reuse=True):
    """Start the drive's llama-server on `port`; reuse only a confirmed live llama-server."""
    global _ACTIVE_CHILD
    if allow_reuse and is_live_llama_server(port):
        return "reused"
    if not port_is_free(port):
        raise RuntimeError("port %d is already in use" % int(port))
    command = [
        str(server_path), "-m", str(model_path), "--host", "127.0.0.1", "--port", str(int(port)),
        "-c", str(int(ctx)), "--alias", alias,
    ]
    if gpu:
        command += ["-ngl", "99"]
    _ACTIVE_CHILD = subprocess.Popen(
        command,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        creationflags=docsindex._windows_hidden_flags(),
    )
    deadline = time.time() + float(startup_timeout)
    while time.time() < deadline:
        if _ACTIVE_CHILD.poll() is not None:
            code = _ACTIVE_CHILD.returncode
            stop_active_child()
            raise RuntimeError("llama-server exited early with code %s" % code)
        if server_health(port, timeout=1.0):
            return "started"
        time.sleep(0.5)
    stop_active_child()
    raise RuntimeError("llama-server did not become healthy within %d s "
                       "(try a larger --startup-timeout)" % int(startup_timeout))


def chat_completion(port, prompt, max_tokens=DEFAULT_ANSWER_TOKENS, timeout=900,
                    model=DEFAULT_MODEL_ID):
    url = "http://127.0.0.1:%d/v1/chat/completions" % int(port)
    payload = {
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": int(max_tokens),
        "temperature": 0.1,
        "stream": False,
        # Qwen3.5 "thinks" before answering and the reasoning tokens would eat the whole
        # answer budget (content comes back empty). Turn it off for cited Q&A.
        "chat_template_kwargs": {"enable_thinking": False},
    }
    request = urllib.request.Request(
        url, data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=float(timeout)) as response:
        data = json.loads(response.read().decode("utf-8", "replace"))
    try:
        return data["choices"][0]["message"]["content"] or ""
    except (KeyError, IndexError, TypeError):
        return ""


def strip_reasoning(text):
    return THINK_RE.sub("", text or "").strip()


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #


def build_parser():
    parser = argparse.ArgumentParser(
        description="Ask the local llama.cpp model using the offline EmergenC documents, "
                    "with sources and a citation check.")
    parser.add_argument("question", nargs="+", help="the question text")
    parser.add_argument("--drive", help="drive root (defaults to $EMERGENC_DRIVE or the drive "
                                        "containing this script)")
    parser.add_argument("--index", help="index SQLite path (default: docs-index.sqlite next to "
                                        "this script)")
    parser.add_argument("--llama-dir", help="folder holding llama-server.exe (default: "
                                            "$EMERGENC_LLAMA or <drive>/AI/llama.cpp/cpu)")
    parser.add_argument("--model", help="GGUF path or file name under AI/models")
    parser.add_argument("--gpu", action="store_true", help="use the CUDA build with -ngl 99 "
                                                            "and the GPU model by default")
    parser.add_argument("--port", type=int, default=None,
                        help="loopback port for llama-server (default: reuse a live llama-server "
                             "on 8080 if /v1/models confirms one, otherwise pick a free port)")
    parser.add_argument("--reuse-server", action="store_true",
                        help="require an existing live llama-server (checked via /v1/models) "
                             "instead of starting one")
    parser.add_argument("--ctx", type=int, default=DEFAULT_CTX)
    parser.add_argument("--answer-tokens", type=int, default=DEFAULT_ANSWER_TOKENS)
    parser.add_argument("--mode", choices=("hybrid", "lexical", "vector"), default="hybrid",
                        help="SQLite search mode (default: hybrid; falls back to lexical when "
                             "the vector sidecar or embedding model is not available)")
    parser.add_argument("--sql-chunks", type=int, default=DEFAULT_SQL_CHUNKS)
    parser.add_argument("--sql-docs", type=int, default=DEFAULT_SQL_DOCS)
    parser.add_argument("--per-doc", type=int, default=DEFAULT_PER_DOC)
    parser.add_argument("--zim-per-zim", type=int, default=DEFAULT_ZIM_PER_ZIM)
    parser.add_argument("--zim-max", type=int, default=DEFAULT_ZIM_MAX)
    parser.add_argument("--zims", nargs="*", default=None,
                        help="restrict ZIM search to archives whose path contains one of these")
    parser.add_argument("--no-zim", action="store_true", help="do not search ZIM archives")
    parser.add_argument("--sources-only", action="store_true",
                        help="print the retrieved sources and exit (no model call)")
    parser.add_argument("--keep-server", action="store_true",
                        help="leave a server started by this wrapper running")
    parser.add_argument("--startup-timeout", type=int, default=600,
                        help="seconds to wait for llama-server /health (the 6.8 GB Gemma model "
                             "takes ~2-5 min to load from the USB drive)")
    parser.add_argument("--timeout", type=int, default=900)
    return parser


def main(argv=None):
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")
        except (AttributeError, ValueError):
            pass
    args = build_parser().parse_args(argv)
    question = " ".join(args.question).strip()
    root = docsindex.resolve_drive_root(args.drive)
    index_path = Path(args.index) if args.index else docsindex.DEFAULT_INDEX_PATH

    if not docsindex.index_is_current(index_path):
        if not Path(index_path).exists():
            print("The offline docs index is not built yet. Run Update-DocsIndex.cmd first.",
                  file=sys.stderr)
            return 3
        print("Note: the docs index is stale; run Update-DocsIndex.cmd to include new files.",
              file=sys.stderr)

    _install_signal_handlers()
    try:
        sources = retrieve(
            question,
            drive_root=root,
            index_path=index_path,
            sql_chunks=args.sql_chunks,
            sql_docs=args.sql_docs,
            per_doc=args.per_doc,
            zim_per_zim=args.zim_per_zim,
            zim_max=args.zim_max,
            zims=args.zims,
            use_zim=not args.no_zim,
            mode=args.mode,
        )
    finally:
        # query embedding is only needed for retrieval; do not keep the embed server
        # alive while the chat model loads unless --keep-server was requested
        if not args.keep_server:
            _stop_embed_server()
    if not sources:
        print(NO_SOURCE_SENTINEL)
        print("\nNo source excerpts matched the question.")
        return 2
    if args.sources_only:
        print(format_sources(sources))
        return 0

    prompt, kept = build_prompt(question, sources, ctx=args.ctx, answer_tokens=args.answer_tokens)
    if not prompt:
        print(NO_SOURCE_SENTINEL)
        return 2

    server = find_llama_server(root, args.llama_dir, args.gpu)
    model = find_model(root, args.model, args.gpu)
    if server is None or model is None:
        missing = "llama-server.exe" if server is None else "the GGUF model"
        print("Cannot find %s.\nRun AI\\Extract-LlamaCpp.cmd once, or pass --llama-dir / --model."
              % missing, file=sys.stderr)
        return 3

    _install_signal_handlers()
    try:
        port, plan = resolve_port(args.port, args.reuse_server)
        model_id = DEFAULT_MODEL_ID
        if plan == "reused":
            models = llama_server_models(port)
            model_id = models[0] if models else DEFAULT_MODEL_ID
            print("Reusing llama-server on port %d (model %s)" % (port, model_id), file=sys.stderr)
        else:
            state = ensure_server(port, server, model, args.ctx, gpu=args.gpu,
                                  startup_timeout=args.startup_timeout)
            if state == "reused":
                models = llama_server_models(port)
                model_id = models[0] if models else DEFAULT_MODEL_ID
                print("Reusing llama-server on port %d (model %s)" % (port, model_id),
                      file=sys.stderr)
            else:
                print("Started llama-server on port %d from %s" % (port, server), file=sys.stderr)
        answer = chat_completion(port, prompt, max_tokens=args.answer_tokens,
                                 timeout=args.timeout, model=model_id)
    except (urllib.error.URLError, RuntimeError, OSError) as exc:
        print("llama-server failed: %s" % exc, file=sys.stderr)
        return 3
    except KeyboardInterrupt:
        print("Interrupted.", file=sys.stderr)
        return 130
    finally:
        if not args.keep_server:
            stop_active_child()

    answer = strip_reasoning(answer)
    if not answer:
        print("The model returned no answer text (it may have spent the whole budget thinking); "
              "try a larger --answer-tokens or a different --model.", file=sys.stderr)
    issues = check_answer(answer, kept)

    print(answer)
    print()
    print(format_sources(kept))
    print()
    if issues:
        print("Citation check:")
        for issue in issues:
            print("  " + issue)
        return 1
    print("Citation check: every citation quotes its source.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
