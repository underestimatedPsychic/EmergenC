#!/usr/bin/env python3
"""Survival on a Stick offline docs search and MCP stdio server.

A thin Model Context Protocol / CLI front over ``docsindex.py`` (schema v3):

* MCP server over stdio (newline-delimited JSON-RPC 2.0) with the tools
  ``search_docs``, ``read_doc``, ``list_sources``, ``search_zim``,
  ``read_zim_article`` and ``list_zims``.
* CLI for quick lookups: ``--search``, ``--read``, ``--search-zim``,
  ``--list-zims``, ``--stats``, ``--verify``.
* Blocking ingest only through ``--update-index`` (incremental) and
  ``--rebuild-index`` (from scratch). When the server starts it answers
  ``initialize`` immediately and runs the incremental scan in a background
  thread (single-writer lock, so a second server or an explicit
  ``--update-index`` simply skips while a scan is running).

Indexed corpora: authored field guides (Docs, Comms, Bench, Power, Mobility,
FieldOps, Recovery, Printing), the Dev reference set (tldr, PowerShell-docs,
Python-Doc), the RFC set, the operator's EPUB/MOBI books under Docs/Books,
PDFs, and the embedded PDFs of the index-less ZIM shelves. Indexed ZIMs are
searched at query time through their own Xapian index (libzim).

Examples
--------
    python mcp-docs-server.py --search "water treatment chlorine dose"
    python mcp-docs-server.py --update-index
    python mcp-docs-server.py --stats
    python mcp-docs-server.py --verify
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import docsindex  # noqa: E402

SERVER_NAME = docsindex.SERVER_NAME
SERVER_VERSION = "2.0.0"
PROTOCOL_FALLBACK = "2024-11-05"

TOOLS = [
    {
        "name": "search_docs",
        "description": (
            "Full-text search the offline documentation set: the authored field guides "
            "(Docs, Comms, Bench, Power, Mobility, FieldOps, Recovery, Printing), the Dev "
            "reference (tldr, PowerShell-docs, Python-Doc), the RFCs, the EPUB/MOBI books "
            "under Docs/Books, PDFs and the PDF shelves inside the index-less ZIMs. "
            "Returns the best matching chunks with their drive-relative path and a snippet. "
            "Default mode is hybrid: keyword search fused with semantic vector search "
            "(Reciprocal Rank Fusion), which also finds paraphrases. Falls back to keyword "
            "search when the vector sidecar or embedding model is not available."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "query": {"type": "string",
                          "description": "Search terms, e.g. 'water treatment chlorine dose'."},
                "limit": {"type": "integer", "minimum": 1, "maximum": 25,
                          "description": "Maximum number of results (default 8)."},
                "mode": {"type": "string", "enum": ["hybrid", "lexical", "vector"],
                         "description": "hybrid (default: keyword + vector RRF), lexical "
                                        "(keyword only) or vector (semantic only)."},
            },
            "required": ["query"],
        },
    },
    {
        "name": "read_doc",
        "description": (
            "Read a document from the offline documentation set by its drive-relative path "
            "as returned by search_docs (for example 'Docs/Water-Treatment.html', "
            "'Docs/Books/Prepper collection six/<book>.epub' or 'Docs/Index/rfc/rfc1918.txt'). "
            "Binary documents (EPUB, MOBI, PDF) are read from their indexed text."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "path": {"type": "string", "description": "Drive-relative path from search_docs."},
                "max_chars": {"type": "integer", "minimum": 1, "maximum": 100000,
                              "description": "Truncate the output after this many characters "
                                             "(default 20000)."},
                "offset": {"type": "integer", "minimum": 0,
                           "description": "Start character offset (default 0)."},
            },
            "required": ["path"],
        },
    },
    {
        "name": "list_sources",
        "description": "List the indexed corpora with document/chunk/error counts and the "
                       "registered ZIM archives.",
        "inputSchema": {"type": "object", "properties": {}},
    },
    {
        "name": "search_zim",
        "description": (
            "Full-text search inside the Kiwix ZIM archives that carry their own search index "
            "(Wikipedia, iFixit, Stack Exchange sites, NHS Medicines). Returns article "
            "titles, entry paths and snippets. Use read_zim_article to read one."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "query": {"type": "string", "description": "Search terms, e.g. 'faraday cage'."},
                "limit": {"type": "integer", "minimum": 1, "maximum": 10,
                          "description": "Results per ZIM (default 2)."},
                "zims": {"type": "array", "items": {"type": "string"},
                         "description": "Optional: restrict to ZIM paths containing one of these."},
            },
            "required": ["query"],
        },
    },
    {
        "name": "read_zim_article",
        "description": "Read one article from a ZIM archive (path as returned by search_zim).",
        "inputSchema": {
            "type": "object",
            "properties": {
                "zim": {"type": "string", "description": "Drive-relative ZIM path from search_zim."},
                "path": {"type": "string", "description": "Entry path inside the ZIM."},
                "max_chars": {"type": "integer", "minimum": 1, "maximum": 100000,
                              "description": "Truncate after this many characters (default 20000)."},
            },
            "required": ["zim", "path"],
        },
    },
    {
        "name": "list_zims",
        "description": "List the ZIM archives on the drive and whether each carries a search index.",
        "inputSchema": {"type": "object", "properties": {}},
    },
]


# --------------------------------------------------------------------------- #
# Formatting
# --------------------------------------------------------------------------- #


def format_search_results(results):
    if not results:
        return "No matches. Try fewer or more specific terms."
    lines = []
    for position, result in enumerate(results, start=1):
        location = "{0}  ({1})".format(result["path"], result["corpus"])
        if result.get("page"):
            location += "  [p. {0}]".format(result["page"])
        lines.append("{0}. {1}".format(position, location))
        if result.get("title"):
            lines.append("   title: {0}".format(result["title"]))
        if result.get("heading"):
            lines.append("   heading: {0}".format(result["heading"]))
        snippet = " ".join((result.get("snippet") or "").split())
        lines.append("   {0}".format(snippet))
        lines.append("")
    return "\n".join(lines).strip()


def format_sources_list(stats):
    lines = ["Corpora:"]
    for item in stats["corpora"]:
        lines.append("  {0}: {1} documents, {2} chunks (errors {3}, empty {4})".format(
            item["corpus"], item["documents"], item["chunks"], item["errors"], item["empty"]))
    lines.append("Total: {0} documents, {1} chunks, {2} errors, {3} empty".format(
        stats["documents"], stats["chunks"], stats["errors"], stats["empty"]))
    if stats["zims"]:
        lines.append("ZIM sources:")
        for zim in stats["zims"]:
            state = "indexed" if zim["has_index"] else "no index (PDF shelf)"
            lines.append("  {0}: {1}, articles={2}, status={3}".format(
                zim["rel_path"], state, zim["articles"], zim["status"]))
    else:
        lines.append("ZIM sources: none registered")
    lines.append(format_vectors_line(stats.get("vectors") or {}))
    return "\n".join(lines)


def format_vectors_line(info):
    if not info.get("present"):
        return "Vectors: none ({0})".format(info.get("reason") or "run --embed")
    if not info.get("valid"):
        return "Vectors: unreadable sidecar {0} ({1})".format(
            info.get("path") or "docs-vectors.bin", info.get("reason") or "error")
    return ("Vectors: {0} / {1} chunks ({2} %), {3:.1f} MB {4}, model {5}...".format(
        info.get("count", 0), info.get("chunks", 0), info.get("coverage_pct", 0.0),
        (info.get("bytes") or 0) / 1048576.0, info.get("dtype", "float16"),
        (info.get("model_sha256") or "")[:12]))


def format_zim_results(results):
    if not results:
        return "No ZIM matches."
    lines = []
    for position, result in enumerate(results, start=1):
        lines.append("{0}. {1} :: {2}".format(position, result["zim"], result["path"]))
        if result.get("title"):
            lines.append("   title: {0}".format(result["title"]))
        snippet = " ".join((result.get("snippet") or "").split())
        if snippet:
            lines.append("   {0}".format(snippet))
        lines.append("")
    return "\n".join(lines).strip()


def scan_note():
    status = docsindex.scan_status()
    if status.get("running"):
        return "(index update is running in the background; recent files may not be included yet)"
    if status.get("error"):
        return "(last background index update failed: {0})".format(status["error"])
    return ""


# --------------------------------------------------------------------------- #
# Tools
# --------------------------------------------------------------------------- #


def _index_ready(index_path=None):
    path = Path(index_path) if index_path else docsindex.DEFAULT_INDEX_PATH
    return path.exists()


def _index_missing_message():
    return ("The offline docs index is not built yet. Run Update-DocsIndex.cmd "
            "(or `python mcp-docs-server.py --update-index`) and try again.")


def stop_embed_server():
    try:
        import vectors
        vectors.stop_shared_embed_server()
    except Exception:
        pass


def call_tool(name, arguments, index_path=None, drive_root=None):
    if name == "search_docs":
        limit = int(arguments.get("limit") or 8)
        mode = str(arguments.get("mode") or "hybrid")
        outcome = docsindex.search_ex(str(arguments.get("query", "")), limit=limit,
                                      index_path=index_path, mode=mode, drive_root=drive_root)
        results = outcome["results"]
        if not results and not _index_ready(index_path):
            return _index_missing_message(), True
        text = format_search_results(results)
        if outcome.get("reason"):
            text += ("\n\n(mode: {0}; {1} fell back to keyword results: {2})".format(
                outcome.get("mode_used"), outcome.get("mode_requested"), outcome["reason"]))
        note = scan_note()
        return (text + ("\n\n" + note if note else "")), False

    if name == "read_doc":
        max_chars = int(arguments.get("max_chars") or docsindex.MAX_READ_CHARS)
        offset = int(arguments.get("offset") or 0)
        text = docsindex.read_doc(str(arguments.get("path", "")), max_chars=max_chars,
                                  offset=offset, index_path=index_path, drive_root=drive_root)
        if text is None:
            return "Document not found in the offline index: {0}".format(arguments.get("path", "")), True
        return text, False

    if name == "list_sources":
        text = format_sources_list(docsindex.stats(index_path=index_path))
        note = scan_note()
        return (text + ("\n\n" + note if note else "")), False

    if name == "search_zim":
        query = str(arguments.get("query", ""))
        limit = int(arguments.get("limit") or 2)
        zims = arguments.get("zims") or None
        results = docsindex.search_zim(query, zims=zims, limit_per_zim=limit, max_results=10,
                                       drive_root=drive_root)
        return format_zim_results(results), False

    if name == "read_zim_article":
        max_chars = int(arguments.get("max_chars") or docsindex.MAX_READ_CHARS)
        text = docsindex.read_zim_article(str(arguments.get("zim", "")),
                                          str(arguments.get("path", "")), max_chars=max_chars,
                                          drive_root=drive_root)
        if text is None:
            return "ZIM article not found: {0} :: {1}".format(
                arguments.get("zim", ""), arguments.get("path", "")), True
        return text, False

    if name == "list_zims":
        zims = docsindex.list_zims(drive_root=drive_root, index_path=index_path)
        if not zims:
            return "No ZIM archives registered yet.", False
        lines = []
        for zim in zims:
            state = "indexed" if zim["has_index"] else "no index (PDF shelf)"
            lines.append("{0}: {1}, articles={2}, status={3}".format(
                zim["rel_path"], state, zim["articles"], zim["status"]))
        return "\n".join(lines), False

    raise KeyError(name)


# --------------------------------------------------------------------------- #
# MCP stdio server
# --------------------------------------------------------------------------- #


def error_response(message_id, code, message):
    return {"jsonrpc": "2.0", "id": message_id, "error": {"code": code, "message": message}}


def ok_response(message_id, result):
    return {"jsonrpc": "2.0", "id": message_id, "result": result}


def handle_message(message, index_path=None, drive_root=None):
    if not isinstance(message, dict):
        return None
    method = message.get("method")
    message_id = message.get("id")

    if method == "initialize":
        params = message.get("params") or {}
        result = {
            "protocolVersion": params.get("protocolVersion") or PROTOCOL_FALLBACK,
            "capabilities": {"tools": {"listChanged": False}},
            "serverInfo": {"name": SERVER_NAME, "version": SERVER_VERSION},
            "instructions": (
                "Offline documentation search for the Survival on a Stick drive: authored field guides, "
                "Dev reference, RFCs, EPUB/MOBI books, PDFs, index-less ZIM PDF shelves "
                "(search_docs / read_doc) and the indexed Kiwix ZIM archives "
                "(search_zim / read_zim_article). Answer with [n] citations from these results."
            ),
        }
        return None if message_id is None else ok_response(message_id, result)

    if message_id is None:
        return None  # notifications such as notifications/initialized need no reply

    if method == "ping":
        return ok_response(message_id, {})
    if method == "tools/list":
        return ok_response(message_id, {"tools": TOOLS})
    if method == "resources/list":
        return ok_response(message_id, {"resources": []})
    if method == "prompts/list":
        return ok_response(message_id, {"prompts": []})
    if method == "tools/call":
        params = message.get("params") or {}
        tool_name = str(params.get("name", ""))
        arguments = params.get("arguments") or {}
        try:
            text, is_error = call_tool(tool_name, arguments, index_path=index_path,
                                       drive_root=drive_root)
        except KeyError:
            return error_response(message_id, -32602, "Unknown tool: {0}".format(tool_name))
        except Exception as exc:  # keep the server alive on unexpected failures
            return ok_response(message_id, {
                "content": [{"type": "text", "text": "Error: {0}".format(exc)}],
                "isError": True,
            })
        return ok_response(message_id, {
            "content": [{"type": "text", "text": text}],
            "isError": bool(is_error),
        })

    return error_response(message_id, -32601, "Method not found: {0}".format(method))


def serve(index_path=None, drive_root=None):
    # initialize must answer immediately: the incremental scan runs in a daemon thread.
    docsindex.start_background_scan(index_path=index_path, drive_root=drive_root)
    try:
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            try:
                message = json.loads(line)
            except json.JSONDecodeError:
                continue
            response = handle_message(message, index_path=index_path, drive_root=drive_root)
            if response is not None:
                sys.stdout.write(json.dumps(response, separators=(",", ":")) + "\n")
                sys.stdout.flush()
    finally:
        stop_embed_server()


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #


def main(argv=None):
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")
        except (AttributeError, ValueError):
            pass
    parser = argparse.ArgumentParser(description="Survival on a Stick offline docs search (MCP stdio server)")
    parser.add_argument("--search", help="search the indexed documentation and print the results")
    parser.add_argument("--limit", type=int, default=8, help="maximum results for --search")
    parser.add_argument("--mode", choices=("hybrid", "lexical", "vector"), default="hybrid",
                        help="search mode for --search (default: hybrid, falls back to lexical)")
    parser.add_argument("--read", help="print a document by its drive-relative path and exit")
    parser.add_argument("--max-chars", type=int, default=docsindex.MAX_READ_CHARS)
    parser.add_argument("--search-zim", help="search the indexed ZIM archives and print results")
    parser.add_argument("--zims", nargs="*", default=None)
    parser.add_argument("--list-zims", action="store_true", help="list the ZIM archives")
    parser.add_argument("--update-index", action="store_true",
                        help="incrementally update docs-index.sqlite (blocking) and exit")
    parser.add_argument("--rebuild-index", action="store_true",
                        help="delete docs-index.sqlite and rebuild it from scratch and exit")
    parser.add_argument("--embed", action="store_true",
                        help="build/extend docs-vectors.bin for the indexed chunks (blocking) and exit")
    parser.add_argument("--gpu", action="store_true",
                        help="with --embed: use the CUDA llama-server build (bulk embedding); "
                             "query-time embedding always uses the CPU build")
    parser.add_argument("--embed-model", help="embedding GGUF path (default: AI/models/"
                                              "bge-base-en-v1.5-f16.gguf)")
    parser.add_argument("--vectors", help="vector sidecar path (default: docs-vectors.bin next "
                                          "to the index)")
    parser.add_argument("--stats", action="store_true", help="show corpus/index statistics")
    parser.add_argument("--verify", action="store_true",
                        help="run PRAGMA quick_check and a sample query")
    parser.add_argument("--index", help="index SQLite path (default: docs-index.sqlite next to this script)")
    parser.add_argument("--drive", help="drive root (default: the drive containing this script)")
    arguments = parser.parse_args(argv)
    index_path = Path(arguments.index) if arguments.index else None
    drive_root = arguments.drive

    if arguments.rebuild_index:
        result = docsindex.rebuild_index(drive_root=drive_root, index_path=index_path, quiet=False)
        print(json.dumps(result))
        return 0 if not result.get("locked") else 1
    if arguments.update_index:
        result = docsindex.update_index(drive_root=drive_root, index_path=index_path, quiet=False)
        print(json.dumps(result))
        return 0 if not result.get("locked") else 1
    if arguments.embed:
        import vectors
        try:
            result = vectors.embed_with_server(
                index_path=index_path, vectors_path=arguments.vectors, drive_root=drive_root,
                model_path=arguments.embed_model, gpu=arguments.gpu, progress=print)
        except (vectors.EmbedError, vectors.SidecarError) as exc:
            print("embed failed: {0}".format(exc), file=sys.stderr)
            return 3
        print(json.dumps(result))
        return 0 if not result.get("failed_chunks") else 1
    if arguments.verify:
        report = docsindex.verify_index(index_path=index_path)
        print(json.dumps(report))
        return 0 if report.get("ok") else 1
    if arguments.stats:
        stats = docsindex.stats(index_path=index_path)
        print(format_sources_list(stats))
        return 0
    if arguments.list_zims:
        zims = docsindex.list_zims(drive_root=drive_root, index_path=index_path)
        for zim in zims:
            state = "indexed" if zim["has_index"] else "no index"
            print("{0}: {1}, articles={2}, status={3}".format(
                zim["rel_path"], state, zim["articles"], zim["status"]))
        return 0
    if arguments.search is not None:
        path = Path(arguments.index) if arguments.index else docsindex.DEFAULT_INDEX_PATH
        if not path.exists():
            print(_index_missing_message(), file=sys.stderr)
            return 1
        try:
            outcome = docsindex.search_ex(arguments.search, limit=arguments.limit,
                                          index_path=index_path, mode=arguments.mode,
                                          drive_root=drive_root, vectors_path=arguments.vectors)
        finally:
            stop_embed_server()
        print(format_search_results(outcome["results"]))
        if outcome.get("reason"):
            print("\n(mode: {0}; {1} fell back to keyword results: {2})".format(
                outcome.get("mode_used"), outcome.get("mode_requested"), outcome["reason"]),
                file=sys.stderr)
        elif arguments.mode != "lexical":
            print("(mode: {0})".format(outcome.get("mode_used")), file=sys.stderr)
        note = scan_note()
        if note:
            print("\n" + note, file=sys.stderr)
        return 0
    if arguments.search_zim is not None:
        results = docsindex.search_zim(arguments.search_zim, zims=arguments.zims,
                                       limit_per_zim=arguments.limit, max_results=10,
                                       drive_root=drive_root)
        print(format_zim_results(results))
        return 0
    if arguments.read is not None:
        text = docsindex.read_doc(arguments.read, max_chars=arguments.max_chars,
                                  index_path=index_path, drive_root=drive_root)
        if text is None:
            print("Document not found: {0}".format(arguments.read), file=sys.stderr)
            return 1
        print(text)
        return 0

    serve(index_path=index_path, drive_root=drive_root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
