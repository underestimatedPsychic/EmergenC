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

``--tools`` swaps steps 1-2 for a multi-turn ``llama-server --jinja`` tool loop:
the model calls ``search_docs`` / ``read_doc`` / ``search_zim`` /
``read_zim_article`` itself (at most ``--max-turns`` tool rounds, argument
validation and unknown names answered as tool errors), every chunk or article a
tool returns is appended to the same numbered ``[1..N]`` Sources list, and the
final answer goes through the same citation check.  If the model spends every
allowed round on tools, one last request is sent without offering the tools so it
must answer from the sources already collected (``--ctx`` defaults to 16384 there,
because the tool template and tool results share the window).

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

# --tools: the model drives retrieval itself through these OpenAI-format tools.  Every
# chunk/article a tool returns is appended to the same numbered [1..N] Sources list the
# deterministic path uses, and the final answer goes through check_answer() unchanged.
DEFAULT_MAX_TURNS = 4
MAX_TOOL_CALLS = 24

TOOL_SYSTEM_RULES = (
    "You answer questions using the drive's offline documents through the provided tools.\n"
    "Rules:\n"
    "1. Start with search_docs (and search_zim when it is available). One or two searches\n"
    "   are normally enough: answer as soon as the numbered excerpts support it; call\n"
    "   read_doc or read_zim_article only when a listed excerpt is too short to quote.\n"
    "2. Every factual sentence ends with the source number in square brackets, like [2].\n"
    "3. After a citation, quote the exact supporting words from that source in double quotes.\n"
    "4. Do not use any knowledge beyond the tool results.\n"
    "5. If the tool results do not answer the question, reply with exactly "
    + NO_SOURCE_SENTINEL
    + " and nothing else.\n"
    'Example: Two drops per litre are enough for clear water [1]: "two drops per litre".\n'
)

FINAL_ANSWER_INSTRUCTION = (
    "Answer the question now using only the numbered sources above. Cite every factual\n"
    "sentence as [n] and quote the exact words from that source in double quotes. Do not\n"
    "call any more tools; if the sources do not answer the question, reply with exactly "
    + NO_SOURCE_SENTINEL + "."
)

TOOL_CALL_MARKUP_RE = re.compile(r"(?is)<tool_call>.*?</tool_call>")

TOOL_DEFINITIONS = [
    {
        "type": "function",
        "function": {
            "name": "search_docs",
            "description": "Search the indexed documents (books, field guides, RFCs, Dev "
                           "reference). Returns numbered source excerpts [n] that can be cited.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "search terms or a question"},
                    "limit": {"type": "integer", "description": "max excerpts (1-10, default 5)"},
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "read_doc",
            "description": "Read an indexed document by its exact path (as returned by "
                           "search_docs) to quote a longer passage.",
            "parameters": {
                "type": "object",
                "properties": {
                    "path": {"type": "string", "description": "document path from search_docs"},
                    "max_chars": {"type": "integer",
                                  "description": "characters to read (200-8000, default 4000)"},
                },
                "required": ["path"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "search_zim",
            "description": "Search inside the indexed ZIM archives (Wikipedia, iFixit, Stack "
                           "Exchange, NHS). Returns numbered source excerpts [n] that can be cited.",
            "parameters": {
                "type": "object",
                "properties": {
                    "query": {"type": "string", "description": "search terms or a question"},
                    "limit": {"type": "integer", "description": "max excerpts (1-10, default 5)"},
                },
                "required": ["query"],
            },
        },
    },
    {
        "type": "function",
        "function": {
            "name": "read_zim_article",
            "description": "Read a ZIM article by the zim archive and article path returned "
                           "by search_zim.",
            "parameters": {
                "type": "object",
                "properties": {
                    "zim": {"type": "string", "description": "archive path, e.g. Kiwix/indexed.zim"},
                    "path": {"type": "string", "description": "article path from search_zim"},
                    "max_chars": {"type": "integer",
                                  "description": "characters to read (200-8000, default 4000)"},
                },
                "required": ["zim", "path"],
            },
        },
    },
]

DEFAULT_SQL_CHUNKS = 8
DEFAULT_SQL_DOCS = 4
DEFAULT_PER_DOC = 2
DEFAULT_ZIM_PER_ZIM = 2
DEFAULT_ZIM_MAX = 6
DEFAULT_CTX = 8192
DEFAULT_TOOL_CTX = 16384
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
    env = os.environ.get("SURVIVALONASTICK_LLAMA")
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


def server_command(port, server_path, model_path, ctx, gpu=False, alias=DEFAULT_MODEL_ID,
                   tools=False):
    """The llama-server argv; `tools` adds --jinja so the chat template can emit tool calls."""
    command = [
        str(server_path), "-m", str(model_path), "--host", "127.0.0.1", "--port", str(int(port)),
        "-c", str(int(ctx)), "--alias", alias,
    ]
    if gpu:
        command += ["-ngl", "99"]
    if tools:
        command.append("--jinja")
    return command


def ensure_server(port, server_path, model_path, ctx, gpu=False, startup_timeout=600,
                  alias=DEFAULT_MODEL_ID, allow_reuse=True, tools=False):
    """Start the drive's llama-server on `port`; reuse only a confirmed live llama-server."""
    global _ACTIVE_CHILD
    if allow_reuse and is_live_llama_server(port):
        return "reused"
    if not port_is_free(port):
        raise RuntimeError("port %d is already in use" % int(port))
    command = server_command(port, server_path, model_path, ctx, gpu=gpu, alias=alias,
                             tools=tools)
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
# Agentic tool loop (--tools)
# --------------------------------------------------------------------------- #


def chat_turn(port, messages, tools=None, max_tokens=DEFAULT_ANSWER_TOKENS, timeout=900,
              model=DEFAULT_MODEL_ID):
    """One /v1/chat/completions turn; returns the assistant message dict."""
    url = "http://127.0.0.1:%d/v1/chat/completions" % int(port)
    payload = {
        "model": model,
        "messages": messages,
        "max_tokens": int(max_tokens),
        "temperature": 0.1,
        "stream": False,
        "chat_template_kwargs": {"enable_thinking": False},
    }
    if tools:
        payload["tools"] = tools
        payload["tool_choice"] = "auto"
    request = urllib.request.Request(
        url, data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=float(timeout)) as response:
        data = json.loads(response.read().decode("utf-8", "replace"))
    try:
        message = data["choices"][0]["message"]
    except (KeyError, IndexError, TypeError):
        return {"role": "assistant", "content": ""}
    return message if isinstance(message, dict) else {"role": "assistant", "content": ""}


def _tool_arguments(raw):
    """Parse a tool call's arguments; returns (dict, error_text) and never raises."""
    if isinstance(raw, dict):
        return raw, None
    if raw in (None, ""):
        return {}, None
    try:
        parsed = json.loads(raw)
    except (TypeError, ValueError) as exc:
        return None, "malformed JSON arguments: %s" % exc
    if not isinstance(parsed, dict):
        return None, "arguments must be a JSON object"
    return parsed, None


def _string_argument(args, name, required=True, max_len=2000):
    value = args.get(name)
    if value is None:
        if required:
            raise ValueError("missing %r" % name)
        return None
    if not isinstance(value, str):
        raise ValueError("%r must be a string" % name)
    value = value.strip()
    if not value:
        raise ValueError("%r must not be empty" % name)
    return value[:max_len]


def _int_argument(args, name, default, low, high):
    value = args.get(name, default)
    if isinstance(value, bool) or not isinstance(value, (int, float, str)):
        raise ValueError("%r must be an integer" % name)
    try:
        number = int(value)
    except (TypeError, ValueError):
        raise ValueError("%r must be an integer" % name)
    return max(int(low), min(int(high), number))


def _clip(text, limit):
    text = str(text or "")
    if len(text) <= limit:
        return text
    return text[:limit].rstrip() + " [...]"


class ToolSession:
    """Executes the --tools retrieval tools and accumulates the numbered Sources list."""

    def __init__(self, index_path=None, drive_root=None, mode="hybrid", zims=None,
                 use_zim=True, max_chars=2500):
        self.index_path = index_path
        self.drive_root = drive_root
        self.mode = mode
        self.zims = zims
        self.use_zim = use_zim
        self.max_chars = max_chars
        self.sources = []
        self._keys = {}
        self.tool_calls = 0

    def add_source(self, key, source):
        if key in self._keys:
            return self._keys[key]
        number = len(self.sources) + 1
        item = dict(source)
        item["n"] = number
        self.sources.append(item)
        self._keys[key] = number
        return number

    @staticmethod
    def _preview(source):
        """Plain excerpt for the tool result: no FTS5 [highlight] brackets (a model that
        quotes them fails check_answer's exact-quote match against the real text)."""
        text = " ".join(str(source.get("text") or source.get("snippet") or "").split())
        return _clip(text, 240)

    def search_docs(self, query, limit=5):
        hits = docsindex.search(query, limit=limit, index_path=self.index_path,
                                mode=self.mode, drive_root=self.drive_root)
        lines = []
        for hit in hits:
            chunk = docsindex.chunk_by_ord(hit["path"], hit.get("ord", 0),
                                           index_path=self.index_path) or {}
            body = chunk.get("body") or hit.get("snippet") or ""
            source = {
                "retriever": "sqlite",
                "path": hit["path"],
                "title": hit.get("title") or chunk.get("title") or "",
                "heading": hit.get("heading") or chunk.get("heading") or "",
                "page": hit.get("page") if hit.get("page") is not None else chunk.get("page"),
                "snippet": hit.get("snippet") or "",
                "text": body,
            }
            number = self.add_source(("chunk", hit["path"], int(hit.get("ord") or 0)), source)
            lines.append("[%d] %s :: %s" % (number, excerpt_label(source),
                                            self._preview(source)))
        return "\n".join(lines) if lines else "No indexed document matched that query."

    def read_doc(self, path, max_chars=None):
        limit = min(int(max_chars or self.max_chars), 8000)
        text = docsindex.read_doc(path, max_chars=limit, index_path=self.index_path,
                                  drive_root=self.drive_root)
        if not text:
            return "No indexed document at %r (use an exact path from search_docs)." % path
        source = {"retriever": "sqlite", "path": path, "title": "", "heading": "",
                  "page": None, "snippet": "", "text": text}
        number = self.add_source(("doc", path), source)
        return "[%d] %s\n%s" % (number, path, text)

    def search_zim(self, query, limit=5):
        if not self.use_zim:
            return "ZIM search is disabled for this run."
        hits = docsindex.search_zim(query, zims=self.zims, limit_per_zim=limit,
                                    max_results=max(1, int(limit)), drive_root=self.drive_root)
        lines = []
        for hit in hits:
            text = (docsindex.read_zim_article(hit["zim"], hit["path"], max_chars=1600,
                                               drive_root=self.drive_root)
                    or hit.get("snippet") or "")
            source = {"retriever": "zim", "path": hit["zim"] + "::" + hit["path"],
                      "title": hit.get("title") or "", "heading": "", "page": None,
                      "snippet": hit.get("snippet") or "", "text": text}
            number = self.add_source(("zim", hit["zim"], hit["path"]), source)
            lines.append("[%d] %s :: %s" % (number, excerpt_label(source),
                                            self._preview(source)))
        return "\n".join(lines) if lines else "No ZIM article matched that query."

    def read_zim_article(self, zim, path, max_chars=None):
        if not self.use_zim:
            return "ZIM search is disabled for this run."
        limit = min(int(max_chars or self.max_chars), 8000)
        text = docsindex.read_zim_article(zim, path, max_chars=limit, drive_root=self.drive_root)
        if not text:
            return "No ZIM article %r in %r (use the zim and path from search_zim)." % (path, zim)
        source = {"retriever": "zim", "path": str(zim) + "::" + str(path),
                  "title": "", "heading": "", "page": None, "snippet": "", "text": text}
        number = self.add_source(("zim", zim, path), source)
        return "[%d] %s\n%s" % (number, source["path"], text)

    def run(self, name, raw_arguments):
        """Run one tool call; returns (result_text, is_error)."""
        self.tool_calls += 1
        if self.tool_calls > MAX_TOOL_CALLS:
            return "Error: tool call limit (%d) reached" % MAX_TOOL_CALLS, True
        args, error = _tool_arguments(raw_arguments)
        if error:
            return "Error: %s" % error, True
        try:
            if name == "search_docs":
                return self.search_docs(_string_argument(args, "query"),
                                        _int_argument(args, "limit", 5, 1, 10)), False
            if name == "read_doc":
                return self.read_doc(_string_argument(args, "path"),
                                     _int_argument(args, "max_chars", self.max_chars, 200, 8000)), False
            if name == "search_zim":
                return self.search_zim(_string_argument(args, "query"),
                                       _int_argument(args, "limit", 5, 1, 10)), False
            if name == "read_zim_article":
                return self.read_zim_article(_string_argument(args, "zim"),
                                             _string_argument(args, "path"),
                                             _int_argument(args, "max_chars", self.max_chars, 200, 8000)), False
        except ValueError as exc:
            return "Error: %s" % exc, True
        return "Error: unknown tool %r" % (name,), True


def answer_with_tools(port, question, session, max_turns=DEFAULT_MAX_TURNS, ctx=DEFAULT_TOOL_CTX,
                      answer_tokens=DEFAULT_ANSWER_TOKENS, timeout=900,
                      model=DEFAULT_MODEL_ID, progress=None):
    """Run the multi-turn tool loop; return (final_text, turns_used, notes)."""
    messages = [
        {"role": "system", "content": TOOL_SYSTEM_RULES},
        {"role": "user", "content": question},
    ]
    # keep the accumulated tool results inside the server context: the system rules,
    # the tool definitions JSON (~900 tokens on Qwen3.5) and the tool-call messages all
    # share the window, and dense text (paths, code, tables) tokenises near 1.5
    # chars/token, not 4.
    budget = max(3000, int((int(ctx) - int(answer_tokens) - 1500) * 1.5))
    used = sum(len(m.get("content") or "") for m in messages)
    notes = []
    final = ""
    last_content = ""
    turns = 0
    limit = max(1, int(max_turns))
    while turns < limit:
        turns += 1
        try:
            message = chat_turn(port, messages, tools=TOOL_DEFINITIONS, max_tokens=answer_tokens,
                                timeout=timeout, model=model)
        except urllib.error.HTTPError as exc:
            detail = ""
            try:
                detail = exc.read().decode("utf-8", "replace")[:300].strip()
            except Exception:
                pass
            notes.append("llama-server rejected turn %d: HTTP %d %s" % (turns, exc.code, detail))
            break
        tool_calls = message.get("tool_calls") or []
        content = strip_reasoning(message.get("content") or "")
        if content:
            last_content = content
        if tool_calls:
            messages.append({"role": "assistant", "content": message.get("content") or "",
                             "tool_calls": tool_calls})
            for call in tool_calls:
                function = (call or {}).get("function") or {}
                name = str(function.get("name") or "")
                result, failed = session.run(name, function.get("arguments"))
                if failed:
                    notes.append("tool %s: %s" % (name or "?", result))
                room = budget - used
                if room < 200:
                    result = "[tool result omitted: context budget reached]"
                elif len(result) > room:
                    result = result[:room].rstrip() + "\n[truncated: context budget]"
                used += len(result)
                messages.append({"role": "tool",
                                 "tool_call_id": str((call or {}).get("id") or ""),
                                 "name": name, "content": result})
            if progress:
                progress("turn %d: %d tool call(s), %d source(s)" % (
                    turns, len(tool_calls), len(session.sources)))
            continue
        final = content or last_content
        break
    else:
        notes.append("stopped after --max-turns %d" % limit)
    if not final:
        # the model spent every turn calling tools: ask once more with the tools
        # removed so it has to answer from the sources already collected
        messages.append({"role": "user", "content": FINAL_ANSWER_INSTRUCTION})
        try:
            message = chat_turn(port, messages, tools=None, max_tokens=answer_tokens,
                                timeout=timeout, model=model)
            notes.append("final answer requested with tools disabled")
            final = strip_reasoning(message.get("content") or "") or last_content
        except urllib.error.HTTPError as exc:
            detail = ""
            try:
                detail = exc.read().decode("utf-8", "replace")[:300].strip()
            except Exception:
                pass
            notes.append("llama-server rejected the final answer request: HTTP %d %s"
                         % (exc.code, detail))
            final = last_content
    if TOOL_CALL_MARKUP_RE.search(final or ""):
        notes.append("model emitted tool-call markup in its answer (ignored)")
        final = TOOL_CALL_MARKUP_RE.sub("", final).strip()
    if not final:
        notes.append("model produced no final answer in %d turn(s)" % turns)
    return final, turns, notes


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #


def build_parser():
    parser = argparse.ArgumentParser(
        description="Ask the local llama.cpp model using the offline Survival on a Stick documents, "
                    "with sources and a citation check.")
    parser.add_argument("question", nargs="+", help="the question text")
    parser.add_argument("--drive", help="drive root (defaults to $SURVIVALONASTICK_DRIVE or the drive "
                                        "containing this script)")
    parser.add_argument("--index", help="index SQLite path (default: docs-index.sqlite next to "
                                        "this script)")
    parser.add_argument("--llama-dir", help="folder holding llama-server.exe (default: "
                                            "$SURVIVALONASTICK_LLAMA or <drive>/AI/llama.cpp/cpu)")
    parser.add_argument("--model", help="GGUF path or file name under AI/models")
    parser.add_argument("--gpu", action="store_true", help="use the CUDA build with -ngl 99 "
                                                            "and the GPU model by default")
    parser.add_argument("--port", type=int, default=None,
                        help="loopback port for llama-server (default: reuse a live llama-server "
                             "on 8080 if /v1/models confirms one, otherwise pick a free port)")
    parser.add_argument("--reuse-server", action="store_true",
                        help="require an existing live llama-server (checked via /v1/models) "
                             "instead of starting one")
    parser.add_argument("--ctx", type=int, default=None,
                        help="llama-server context window (default: %d, or %d with --tools)"
                             % (DEFAULT_CTX, DEFAULT_TOOL_CTX))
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
    parser.add_argument("--tools", action="store_true",
                        help="let the model drive retrieval through search_docs / read_doc / "
                             "search_zim / read_zim_article (multi-turn tool loop instead of "
                             "the deterministic retrieve-then-answer flow)")
    parser.add_argument("--max-turns", type=int, default=DEFAULT_MAX_TURNS,
                        help="with --tools: hard cap on tool-calling rounds (default: %d); after "
                             "that the model is asked for a final answer without tools"
                             % DEFAULT_MAX_TURNS)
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
    ctx = args.ctx if args.ctx is not None else (DEFAULT_TOOL_CTX if args.tools else DEFAULT_CTX)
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
    session = None
    prompt = None
    kept = []
    if args.tools and not args.sources_only:
        session = ToolSession(index_path=index_path, drive_root=root, mode=args.mode,
                              zims=args.zims, use_zim=not args.no_zim)
    else:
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

        prompt, kept = build_prompt(question, sources, ctx=ctx,
                                    answer_tokens=args.answer_tokens)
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
    notes = []
    try:
        port, plan = resolve_port(args.port, args.reuse_server)
        model_id = DEFAULT_MODEL_ID
        if plan == "reused":
            models = llama_server_models(port)
            model_id = models[0] if models else DEFAULT_MODEL_ID
            print("Reusing llama-server on port %d (model %s)" % (port, model_id), file=sys.stderr)
        else:
            state = ensure_server(port, server, model, ctx, gpu=args.gpu,
                                  startup_timeout=args.startup_timeout,
                                  tools=session is not None)
            if state == "reused":
                models = llama_server_models(port)
                model_id = models[0] if models else DEFAULT_MODEL_ID
                print("Reusing llama-server on port %d (model %s)" % (port, model_id),
                      file=sys.stderr)
            else:
                print("Started llama-server on port %d from %s" % (port, server), file=sys.stderr)
        if session is not None:
            progress = lambda line: print("Tool loop: " + line, file=sys.stderr)
            answer, _turns, notes = answer_with_tools(
                port, question, session, max_turns=args.max_turns, ctx=ctx,
                answer_tokens=args.answer_tokens, timeout=args.timeout, model=model_id,
                progress=progress)
            kept = session.sources
        else:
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
            if session is not None:
                _stop_embed_server()

    answer = strip_reasoning(answer)
    if not answer:
        print("The model returned no answer text (it may have spent the whole budget thinking); "
              "try a larger --answer-tokens or a different --model.", file=sys.stderr)
    issues = check_answer(answer, kept)

    print(answer)
    print()
    print(format_sources(kept))
    print()
    if notes:
        print("Tool loop:")
        for note in notes:
            print("  " + note)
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
