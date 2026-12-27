#!/usr/bin/env python3
"""EmergenC offline docs search and MCP stdio server.

Indexes the offline documentation on the drive into a local SQLite FTS5 database
and exposes it two ways:

1. As a Model Context Protocol server over stdio (newline-delimited JSON-RPC 2.0),
   with the tools search_docs, read_doc and list_sources.
2. As a command line tool for quick lookups (see --search / --stats).

Corpora indexed (when present):
  - Dev/Reference/tldr, PowerShell-docs, Python-Doc  (reference docs next to this script)
  - Docs/Index/rfc                                   (plain-text RFCs and rfc-index.txt)
  - Docs, Comms, Bench, Power, Mobility, FieldOps, Recovery, Printing
                                                     (the authored HTML/markdown field guides)

HTML files are converted to text with their headings preserved, so the same chunker
works for both markdown and HTML. Everything stays on the drive: the index is written
next to this script as docs-index.sqlite and nothing is downloaded.

Examples
--------
    python mcp-docs-server.py --search "git commit amend"
    python mcp-docs-server.py --search "water treatment chlorine dose"
    python mcp-docs-server.py --rebuild-index
    python mcp-docs-server.py --stats
"""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import sqlite3
import sys
from pathlib import Path

SERVER_NAME = "emergenc-docs"
SERVER_VERSION = "1.1.0"
PROTOCOL_FALLBACK = "2024-11-05"
INDEX_VERSION = "2"

RAG_DIR = Path(__file__).resolve().parent
REFERENCE_ROOT = RAG_DIR.parent
DRIVE_ROOT = REFERENCE_ROOT.parent.parent
INDEX_PATH = RAG_DIR / "docs-index.sqlite"

# Corpus names resolved under this script's Reference folder.
REFERENCE_CORPORA = ("tldr", "PowerShell-docs", "Python-Doc")
# Authored documentation folders resolved from the drive root.
DRIVE_CORPORA = ("Docs", "Comms", "Bench", "Power", "Mobility", "FieldOps", "Recovery", "Printing")
# Extra corpora with a custom base directory: name -> base (relative paths start here).
EXTRA_CORPORA = {"rfc": DRIVE_ROOT / "Docs" / "Index"}
DOC_EXTENSIONS = {".md", ".rst", ".txt", ".html", ".htm"}
HTML_EXTENSIONS = {".html", ".htm"}
MAX_INDEXED_FILE_BYTES = 2 * 1024 * 1024
MAX_CHUNK_CHARS = 1800
MAX_READ_CHARS = 20000

MD_HEADING_RE = re.compile(r"^(#{1,6})\s+(.*)$")
RST_UNDERLINE_RE = re.compile(r"^[=\-~^\"'`#*+]{3,}\s*$")
HTML_SCRIPT_STYLE_RE = re.compile(r"(?is)<(script|style)\b.*?</\1>")
HTML_HEADING_RE = re.compile(r"(?is)<h([1-3])\b[^>]*>(.*?)</h\1>")
HTML_BREAK_RE = re.compile(r"(?is)<br\s*/?>")
HTML_BLOCK_END_RE = re.compile(r"(?is)</(p|div|li|tr|td|th|h[1-6]|table|thead|tbody|ul|ol|section|article|pre|blockquote)>")
HTML_TAG_RE = re.compile(r"(?s)<[^>]+>")

TOOLS = [
    {
        "name": "search_docs",
        "description": "Full-text search the offline documentation set (tldr pages, PowerShell docs, Python Doc sources, RFCs, and the authored Comms/Bench/Power/Mobility/FieldOps/Printing/Docs/Recovery field guides). Returns the best matching chunks with their file paths.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "query": {"type": "string", "description": "Search terms, for example 'git commit amend', 'Start-Process wait' or 'water treatment chlorine dose'."},
                "limit": {"type": "integer", "minimum": 1, "maximum": 25, "description": "Maximum number of results (default 8)."},
            },
            "required": ["query"],
        },
    },
    {
        "name": "read_doc",
        "description": "Read a document from the offline documentation set by its path as returned by search_docs (for example 'PowerShell-docs/reference/7.7/Microsoft.PowerShell.Management/Get-ChildItem.md', 'rfc/rfc1918.txt' or 'Comms/Comms-Reference.html').",
        "inputSchema": {
            "type": "object",
            "properties": {
                "path": {"type": "string", "description": "Path as returned by search_docs (relative to the Reference folder or the drive root)."},
                "max_chars": {"type": "integer", "minimum": 1, "maximum": 100000, "description": "Truncate the output after this many characters (default 20000)."},
            },
            "required": ["path"],
        },
    },
    {
        "name": "list_sources",
        "description": "List the document corpora in the offline documentation index and how many documents/chunks each one has.",
        "inputSchema": {"type": "object", "properties": {}},
    },
]


# --------------------------------------------------------------------------- #
# Indexing
# --------------------------------------------------------------------------- #
def corpus_roots():
    """Return (corpus, base_directory, root_directory) for every indexable corpus."""
    entries = []
    for name in REFERENCE_CORPORA:
        entries.append((name, REFERENCE_ROOT, REFERENCE_ROOT / name))
    for name in DRIVE_CORPORA:
        entries.append((name, DRIVE_ROOT, DRIVE_ROOT / name))
    for name, base in EXTRA_CORPORA.items():
        entries.append((name, base, base / name))
    return entries


def html_to_text(markup):
    """Convert an HTML document to plain text, keeping h1-h3 as markdown headings."""
    text = HTML_SCRIPT_STYLE_RE.sub(" ", markup)

    def heading(match):
        level = int(match.group(1))
        inner = HTML_TAG_RE.sub(" ", match.group(2))
        inner = re.sub(r"\s+", " ", html.unescape(inner)).strip()
        return "\n\n" + ("#" * level) + " " + inner + "\n\n"

    text = HTML_HEADING_RE.sub(heading, text)
    text = HTML_BREAK_RE.sub("\n", text)
    text = HTML_BLOCK_END_RE.sub("\n", text)
    text = HTML_TAG_RE.sub(" ", text)
    text = html.unescape(text)
    text = text.replace("\u00a0", " ")
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n[ \t]+", "\n", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip()


def iter_corpus_files():
    """Yield (corpus, relative_posix_path, path) for every indexable document."""
    extra_roots = [(base / name).resolve() for name, base in EXTRA_CORPORA.items()]
    for corpus, base, root in corpus_roots():
        if not root.is_dir():
            continue
        root_resolved = root.resolve()
        is_extra_corpus = root_resolved in extra_roots
        for path in sorted(root.rglob("*")):
            try:
                if not path.is_file() or path.suffix.lower() not in DOC_EXTENSIONS:
                    continue
                if path.stat().st_size > MAX_INDEXED_FILE_BYTES:
                    continue
                if not is_extra_corpus:
                    resolved = path.resolve()
                    if any(resolved == extra or extra in resolved.parents for extra in extra_roots):
                        continue
                relative = path.relative_to(base).as_posix()
            except (OSError, ValueError):
                continue
            yield corpus, relative, path


def chunk_document(text):
    """Split a document into (title, body) chunks on markdown/rst headings."""
    lines = text.splitlines()
    chunks = []
    title = ""
    buffer = []
    size = 0

    def flush():
        nonlocal buffer, size
        body = "\n".join(buffer).strip()
        if body:
            chunks.append((title, body))
        buffer = []
        size = 0

    index = 0
    in_fence = False
    while index < len(lines):
        raw = lines[index].rstrip()
        stripped = raw.strip()
        if stripped.startswith("```") or stripped.startswith("~~~"):
            in_fence = not in_fence
            buffer.append(raw)
            size += len(raw) + 1
            index += 1
            continue
        match = MD_HEADING_RE.match(raw)
        if not in_fence and match and len(match.group(1)) <= 3:
            flush()
            if len(match.group(1)) <= 2:
                title = match.group(2).strip()
            buffer.append(raw)
            size = len(raw)
            index += 1
            continue

        next_line = lines[index + 1].rstrip() if index + 1 < len(lines) else ""
        if not in_fence and raw.strip() and RST_UNDERLINE_RE.match(next_line):
            flush()
            title = raw.strip()
            buffer.append(raw)
            buffer.append(next_line)
            size = len(raw) + len(next_line)
            index += 2
            continue

        buffer.append(raw)
        size += len(raw) + 1
        if size >= MAX_CHUNK_CHARS:
            flush()
        index += 1

    flush()
    return chunks


def rebuild_index(quiet=False):
    """Rebuild the FTS5 index from scratch and return (documents, chunks)."""
    if not REFERENCE_ROOT.is_dir():
        raise SystemExit("Reference folder not found: {0}".format(REFERENCE_ROOT))

    temp_path = INDEX_PATH.with_name(INDEX_PATH.name + ".tmp")
    for stale in (temp_path, Path(str(temp_path) + "-journal")):
        if stale.exists():
            stale.unlink()

    connection = sqlite3.connect(str(temp_path))
    documents = 0
    chunks = 0
    try:
        connection.execute(
            "CREATE VIRTUAL TABLE docs USING fts5("
            "corpus UNINDEXED, path UNINDEXED, title, content, tokenize='unicode61')"
        )
        connection.execute("CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)")
        for corpus, relative, path in iter_corpus_files():
            try:
                text = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            if path.suffix.lower() in HTML_EXTENSIONS:
                text = html_to_text(text)
            documents += 1
            for title, body in chunk_document(text):
                connection.execute(
                    "INSERT INTO docs (corpus, path, title, content) VALUES (?, ?, ?, ?)",
                    (corpus, relative, title, body),
                )
                chunks += 1
        connection.execute("INSERT INTO meta (key, value) VALUES ('documents', ?)", (str(documents),))
        connection.execute("INSERT INTO meta (key, value) VALUES ('chunks', ?)", (str(chunks),))
        connection.execute("INSERT INTO meta (key, value) VALUES ('version', ?)", (INDEX_VERSION,))
        connection.commit()
    finally:
        connection.close()

    os.replace(str(temp_path), str(INDEX_PATH))
    if not quiet:
        print("Indexed {0} documents ({1} chunks) into {2}".format(documents, chunks, INDEX_PATH), file=sys.stderr)
    return documents, chunks


def index_is_current():
    if not INDEX_PATH.exists() or INDEX_PATH.stat().st_size < 4096:
        return False
    try:
        connection = sqlite3.connect(str(INDEX_PATH))
        try:
            row = connection.execute("SELECT value FROM meta WHERE key = 'version'").fetchone()
        finally:
            connection.close()
    except sqlite3.Error:
        return False
    return bool(row and row[0] == INDEX_VERSION)


def ensure_index():
    if not index_is_current():
        rebuild_index()


def index_stats():
    ensure_index()
    connection = sqlite3.connect(str(INDEX_PATH))
    try:
        row = connection.execute("SELECT corpus, COUNT(DISTINCT path), COUNT(*) FROM docs GROUP BY corpus ORDER BY corpus").fetchall()
    finally:
        connection.close()
    return [{"corpus": name, "documents": documents, "chunks": chunks} for name, documents, chunks in row]


# --------------------------------------------------------------------------- #
# Query helpers
# --------------------------------------------------------------------------- #
def escape_fts_query(query):
    tokens = [token for token in re.findall(r"[A-Za-z0-9_]+", (query or "").lower()) if len(token) >= 2]
    tokens = tokens[:12]
    if not tokens:
        return ""
    return " OR ".join('"{0}"'.format(token.replace('"', '""')) for token in tokens)


def search(query, limit=8):
    match = escape_fts_query(query)
    if not match:
        return []
    ensure_index()
    connection = sqlite3.connect(str(INDEX_PATH))
    try:
        rows = connection.execute(
            "SELECT corpus, path, title, snippet(docs, 3, '[', ']', '...', 12) AS snip, bm25(docs) AS score "
            "FROM docs WHERE docs MATCH ? ORDER BY score LIMIT ?",
            (match, int(max(1, min(25, limit)))),
        ).fetchall()
    finally:
        connection.close()
    return [
        {"corpus": corpus, "path": path, "title": title, "snippet": snippet, "score": round(-score, 3)}
        for corpus, path, title, snippet, score in rows
    ]


def resolve_doc_path(relative_path):
    cleaned = str(relative_path or "").replace("\\", "/").lstrip("/")
    if not cleaned:
        return None
    bases = [REFERENCE_ROOT, DRIVE_ROOT] + list(EXTRA_CORPORA.values())
    for base in bases:
        try:
            target = (base / cleaned).resolve()
            target.relative_to(base.resolve())
        except (OSError, ValueError):
            continue
        if target.is_file():
            return target
    return None


def read_doc(relative_path, max_chars=MAX_READ_CHARS):
    target = resolve_doc_path(relative_path)
    if target is None or not target.is_file():
        return None
    text = target.read_text(encoding="utf-8", errors="replace")
    if len(text) > max_chars:
        text = text[:max_chars] + "\n\n[truncated: {0} of {1} characters shown]".format(max_chars, len(text))
    return text


# --------------------------------------------------------------------------- #
# MCP stdio server
# --------------------------------------------------------------------------- #
def format_search_results(results):
    if not results:
        return "No matches. Try fewer or more specific terms."
    lines = []
    for position, result in enumerate(results, start=1):
        lines.append("{0}. {1}  ({2})".format(position, result["path"], result["corpus"]))
        if result["title"]:
            lines.append("   title: {0}".format(result["title"]))
        snippet = " ".join((result["snippet"] or "").split())
        lines.append("   {0}".format(snippet))
        lines.append("")
    return "\n".join(lines).strip()


def call_tool(name, arguments):
    if name == "search_docs":
        results = search(str(arguments.get("query", "")), int(arguments.get("limit") or 8))
        return format_search_results(results), False
    if name == "read_doc":
        max_chars = int(arguments.get("max_chars") or MAX_READ_CHARS)
        text = read_doc(str(arguments.get("path", "")), max_chars)
        if text is None:
            return "Document not found in the offline index: {0}".format(arguments.get("path", "")), True
        return text, False
    if name == "list_sources":
        stats = index_stats()
        return "\n".join("{0}: {1} documents, {2} chunks".format(item["corpus"], item["documents"], item["chunks"]) for item in stats), False
    raise KeyError(name)


def error_response(message_id, code, message):
    return {"jsonrpc": "2.0", "id": message_id, "error": {"code": code, "message": message}}


def ok_response(message_id, result):
    return {"jsonrpc": "2.0", "id": message_id, "result": result}


def handle_message(message):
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
            "instructions": "Offline documentation search for the EmergenC drive: tldr pages, PowerShell 7.7 docs, CPython Doc sources, RFCs, and the Comms/Bench/Power/Mobility/FieldOps/Printing/Docs/Recovery field guides.",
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
            text, is_error = call_tool(tool_name, arguments)
        except KeyError:
            return error_response(message_id, -32602, "Unknown tool: {0}".format(tool_name))
        except Exception as exc:  # keep the server alive on unexpected failures
            return ok_response(message_id, {"content": [{"type": "text", "text": "Error: {0}".format(exc)}], "isError": True})
        return ok_response(message_id, {"content": [{"type": "text", "text": text}], "isError": bool(is_error)})

    return error_response(message_id, -32601, "Method not found: {0}".format(method))


def serve():
    ensure_index()
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            message = json.loads(line)
        except json.JSONDecodeError:
            continue
        response = handle_message(message)
        if response is not None:
            sys.stdout.write(json.dumps(response, separators=(",", ":")) + "\n")
            sys.stdout.flush()


def main(argv=None):
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")
        except (AttributeError, ValueError):
            pass
    parser = argparse.ArgumentParser(description="EmergenC offline docs search (MCP stdio server)")
    parser.add_argument("--search", help="search the reference set and print the results")
    parser.add_argument("--limit", type=int, default=8, help="maximum results for --search")
    parser.add_argument("--rebuild-index", action="store_true", help="rebuild docs-index.sqlite and exit")
    parser.add_argument("--stats", action="store_true", help="show corpus and index statistics and exit")
    parser.add_argument("--read", help="print a document by its Reference-relative path and exit")
    arguments = parser.parse_args(argv)

    if arguments.rebuild_index:
        documents, chunks = rebuild_index()
        print("Indexed {0} documents ({1} chunks).".format(documents, chunks))
        return 0
    if arguments.stats:
        for item in index_stats():
            print("{0}: {1} documents, {2} chunks".format(item["corpus"], item["documents"], item["chunks"]))
        return 0
    if arguments.search is not None:
        print(format_search_results(search(arguments.search, arguments.limit)))
        return 0
    if arguments.read is not None:
        text = read_doc(arguments.read)
        if text is None:
            print("Document not found: {0}".format(arguments.read), file=sys.stderr)
            return 1
        print(text)
        return 0

    serve()
    return 0


if __name__ == "__main__":
    sys.exit(main())
