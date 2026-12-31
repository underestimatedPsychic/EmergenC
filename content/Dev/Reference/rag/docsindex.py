#!/usr/bin/env python3
"""Survival on a Stick offline documentation index (schema v3).

Shared core for the MCP docs server and the ask_docs wrapper. Everything is
stdlib-only except two optional vendored wheels (libzim for ZIM archives, pypdf
for PDF text). Those live in ``SURVIVALONASTICK_VENDOR_DIR`` (default: ``vendor`` next
to this file) and are added to ``sys.path`` at import time.

What is indexed: markdown / reStructuredText / plain text / HTML, EPUB, MOBI
(PalmDOC), PDF, and the embedded PDFs of the index-less ZIM shelves (a virtual
document ``<zim>::<entry>``). ZIMs that carry their own Xapian index are
registered in ``zim_sources`` and searched at query time through libzim; their
articles are never copied into SQLite.

All paths in the database are drive-root-relative POSIX strings, so the same
index works no matter which drive letter the stick is mounted on.
"""

from __future__ import annotations

import html
import io
import logging
import os
import re
import sqlite3
import subprocess
import sys
import threading
import time
import unicodedata
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path

SERVER_NAME = "survival-on-a-stick-docs"
SCHEMA_VERSION = "3"
EXTRACTOR_VERSION = "3.1"

RAG_DIR = Path(__file__).resolve().parent
REFERENCE_ROOT = RAG_DIR.parent
DRIVE_ROOT = REFERENCE_ROOT.parent.parent
DEFAULT_INDEX_PATH = RAG_DIR / "docs-index.sqlite"
DEFAULT_LOCK_PATH = RAG_DIR / "docs-index.lock"

REFERENCE_CORPORA = ("tldr", "PowerShell-docs", "Python-Doc")
DRIVE_CORPORA = ("Docs", "Comms", "Bench", "Power", "Mobility", "FieldOps", "Recovery", "Printing")
# Corpora rooted under Docs/ that need their own corpus name.
EXTRA_ROOTS = (("rfc", "Docs/Index/rfc"), ("Books", "Docs/Books"))
# Subtrees skipped while walking a parent corpus (already covered elsewhere).
SKIP_SUBTREES = ("Docs/Index/rfc", "Docs/Books")

TEXT_EXTENSIONS = {".md", ".rst", ".txt", ".html", ".htm"}
BINARY_EXTENSIONS = {".epub", ".mobi", ".pdf"}
DOC_EXTENSIONS = TEXT_EXTENSIONS | BINARY_EXTENSIONS
HTML_EXTENSIONS = {".html", ".htm"}
MAX_TEXT_FILE_BYTES = 2 * 1024 * 1024
MAX_BINARY_FILE_BYTES = 512 * 1024 * 1024
# Hard cap for one chunk body.  Measured on the drive index (2026-12-29): chunks built at
# 1800 chars had p50 1850, p90 2178, max 25,620 chars, and 18.2 % of a sample exceeded the
# 512-token limit of the BGE embedding model (p50 436, p90 673, max 5,453 tokens).  Splitting to
# 1300 chars with a word/hard fallback keeps every chunk under the cap.
MAX_CHUNK_CHARS = 1300
MAX_READ_CHARS = 20000
ZIM_PDF_CORPUS = "ZIM-PDF"
ZIM_WALK_SKIP_DIRS = {"Dev", ".git", "payload", "Vault", "System Volume Information"}
# Bumped when the ZIM classification changes, so the next scan re-opens the archives.
ZIM_SCAN_VERSION = "2"

MAX_CHUNKS_PER_DOC = 20000

STOPWORDS = frozenset(
    """
    a about above after again against all also am an and any are as at be because been before being below
    between both but by can cannot could did do does doing down during each few for from further had has
    have having he her here hers herself him himself his how i if in into is it its itself just me more most
    my myself no nor not of off on once only or other our ours ourselves out over own same she should so some
    such than that the their theirs them themselves then there these they this those through to too under
    until up very was we were what when where which while who whom why will with would you your yours
    yourself yourselves
    """.split()
)

log = logging.getLogger("docsindex")

# --------------------------------------------------------------------------- #
# Vendored wheels (libzim, pypdf) and optional libraries
# --------------------------------------------------------------------------- #


def vendor_dir() -> Path:
    override = os.environ.get("SURVIVALONASTICK_VENDOR_DIR")
    if override:
        return Path(override)
    return RAG_DIR / "vendor"


_VENDOR_READY = False


def prepare_vendor() -> Path:
    """Put the vendored wheel folder on sys.path and on the DLL search path."""
    global _VENDOR_READY
    folder = vendor_dir()
    if folder.is_dir():
        text = str(folder)
        if text not in sys.path:
            sys.path.insert(0, text)
        if not _VENDOR_READY:
            add_dll = getattr(os, "add_dll_directory", None)
            if add_dll is not None:
                try:
                    add_dll(text)
                except OSError:
                    pass
        _VENDOR_READY = True
    return folder


prepare_vendor()


def load_libzim():
    """Import libzim after wiring the vendor dir; returns the module or None."""
    prepare_vendor()
    try:
        import libzim  # type: ignore
    except Exception:  # ImportError or DLL load failure
        return None
    return libzim


def load_pypdf():
    prepare_vendor()
    try:
        import pypdf  # type: ignore
    except Exception:
        return None
    logging.getLogger("pypdf").setLevel(logging.ERROR)
    return pypdf


# --------------------------------------------------------------------------- #
# Optional embedding hook (PR 2 fills this in; PR 1 always returns None)
# --------------------------------------------------------------------------- #


def embedding_backend():
    return None


# --------------------------------------------------------------------------- #
# Paths, corpora, file discovery
# --------------------------------------------------------------------------- #


def resolve_drive_root(drive_root=None) -> Path:
    if drive_root:
        return Path(drive_root).resolve()
    env = os.environ.get("SURVIVALONASTICK_DRIVE")
    if env:
        return Path(env).resolve()
    return DRIVE_ROOT


def corpus_roots(drive_root=None):
    """Return [(corpus_name, root_directory)] for every indexable corpus."""
    root = resolve_drive_root(drive_root)
    reference = root / "Dev" / "Reference"
    entries = [(name, reference / name) for name in REFERENCE_CORPORA]
    entries += [(name, root / name) for name in DRIVE_CORPORA]
    entries += [(name, root / relative) for name, relative in EXTRA_ROOTS]
    return entries


def kind_of(suffix: str) -> str:
    suffix = suffix.lower()
    if suffix in (".md", ".rst", ".txt"):
        return suffix[1:]
    if suffix in (".html", ".htm"):
        return "html"
    return suffix[1:]


def iter_corpus_files(drive_root=None):
    """Yield (corpus, rel_path, path, suffix) for every indexable document."""
    root = resolve_drive_root(drive_root)
    special_names = {name for name, _ in EXTRA_ROOTS}
    skip = [(root / relative).resolve() for relative in SKIP_SUBTREES]
    for corpus, corpus_root in corpus_roots(drive_root):
        corpus_root = corpus_root.resolve()
        if not corpus_root.is_dir():
            continue
        is_special = corpus in special_names
        for path in sorted(corpus_root.rglob("*")):
            try:
                if not path.is_file():
                    continue
                suffix = path.suffix.lower()
                if suffix not in DOC_EXTENSIONS:
                    continue
                resolved = path.resolve()
                if not is_special and any(resolved == s or s in resolved.parents for s in skip):
                    continue
                size = path.stat().st_size
                cap = MAX_TEXT_FILE_BYTES if suffix in TEXT_EXTENSIONS else MAX_BINARY_FILE_BYTES
                if size > cap:
                    continue
                relative = resolved.relative_to(root).as_posix()
            except (OSError, ValueError):
                continue
            yield corpus, relative, path, suffix


def discover_zims(drive_root=None):
    """Return [(rel_path, path)] for every ZIM file on the drive."""
    root = resolve_drive_root(drive_root)
    found = []
    for current, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ZIM_WALK_SKIP_DIRS]
        for name in files:
            if name.lower().endswith(".zim"):
                path = Path(current) / name
                try:
                    relative = path.resolve().relative_to(root).as_posix()
                except ValueError:
                    continue
                found.append((relative, path))
    found.sort()
    return found


# --------------------------------------------------------------------------- #
# Text helpers
# --------------------------------------------------------------------------- #

MD_HEADING_RE = re.compile(r"^(#{1,6})\s+(.*)$")
RST_UNDERLINE_RE = re.compile(r"^[=\-~^\"'`#*+]{3,}\s*$")
HTML_SCRIPT_STYLE_RE = re.compile(r"(?is)<(script|style)\b.*?</\1>")
HTML_HEADING_RE = re.compile(r"(?is)<h([1-3])\b[^>]*>(.*?)</h\1>")
HTML_BREAK_RE = re.compile(r"(?is)<br\s*/?>")
HTML_BLOCK_END_RE = re.compile(
    r"(?is)</(p|div|li|tr|td|th|h[1-6]|table|thead|tbody|ul|ol|section|article|pre|blockquote)>"
)
HTML_TAG_RE = re.compile(r"(?s)<[^>]+>")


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


def split_oversize(text, cap=None):
    """Split a text block into pieces of at most `cap` characters.

    Tries a newline boundary in the second half of the window, then a space or hyphen
    boundary, and falls back to a hard cut at `cap` for unbroken blocks.
    """
    cap = int(cap or MAX_CHUNK_CHARS)
    text = text.strip("\n")
    if len(text) <= cap:
        return [text] if text.strip() else []
    pieces = []
    start = 0
    length = len(text)
    while start < length:
        while start < length and text[start] in " \t\r\n":
            start += 1
        if start >= length:
            break
        end = min(start + cap, length)
        if end < length:
            window = text[start:end]
            cut = window.rfind("\n")
            if cut < cap // 2:
                cut = max(window.rfind(" "), window.rfind("\t"), window.rfind("-"))
            if cut >= cap // 2:
                end = start + cut
        piece = text[start:end].strip()
        if piece:
            pieces.append(piece)
        if end <= start:
            end = start + cap
        start = end
    return pieces


def chunk_document(text):
    """Split a document into (heading, body) chunks on markdown/rst headings.

    Every emitted chunk body is at most MAX_CHUNK_CHARS characters: a line is added only
    while it fits, and an over-long line (or unbroken block) is split at a word boundary
    or hard cut by split_oversize.
    """
    lines = text.splitlines()
    chunks = []
    title = ""
    buffer = []
    size = 0

    def flush():
        nonlocal buffer, size
        body = "\n".join(buffer).strip()
        if body:
            for piece in split_oversize(body):
                chunks.append((title, piece))
        buffer = []
        size = 0

    def append_line(raw):
        nonlocal size
        if buffer and size + len(raw) + 1 > MAX_CHUNK_CHARS:
            flush()
        buffer.append(raw)
        size += len(raw) + 1
        if size >= MAX_CHUNK_CHARS:
            flush()

    index = 0
    in_fence = False
    while index < len(lines):
        raw = lines[index].rstrip()
        stripped = raw.strip()
        if stripped.startswith("```") or stripped.startswith("~~~"):
            in_fence = not in_fence
            append_line(raw)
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

        append_line(raw)
        index += 1

    flush()
    return chunks


def chunks_from_text(text, page=None):
    """Return [(heading, page, char_start, char_end, body)] for a text blob."""
    out = []
    cursor = 0
    for heading, body in chunk_document(text):
        out.append((heading or "", page, cursor, cursor + len(body), body))
        cursor += len(body) + 2
    return out


# --------------------------------------------------------------------------- #
# Extractors
# --------------------------------------------------------------------------- #


@dataclass
class ExtractResult:
    title: str | None = None
    status: str = "ok"  # ok | empty | error
    chunks: list = field(default_factory=list)
    error: str | None = None


def _finish(title, chunks):
    if not chunks or sum(len(c[4]) for c in chunks) < 20:
        return ExtractResult(title=title, status="empty", chunks=[])
    return ExtractResult(title=title, status="ok", chunks=chunks[:MAX_CHUNKS_PER_DOC])


def extract_text_file(path: Path, suffix: str) -> ExtractResult:
    raw = path.read_text(encoding="utf-8", errors="replace")
    text = html_to_text(raw) if suffix in HTML_EXTENSIONS else raw
    return _finish(None, chunks_from_text(text))


def extract_epub(path: Path) -> ExtractResult:
    import zipfile
    import xml.etree.ElementTree as ET
    from urllib.parse import unquote

    def local(tag):
        return tag.rsplit("}", 1)[-1]

    with zipfile.ZipFile(path) as archive:
        names = set(archive.namelist())
        opf_path = None
        if "META-INF/container.xml" in names:
            container = archive.read("META-INF/container.xml").decode("utf-8", "replace")
            match = re.search(r'full-path="([^"]+)"', container)
            if match:
                opf_path = unquote(match.group(1))
        if not opf_path or opf_path not in names:
            candidates = [n for n in names if n.lower().endswith(".opf")]
            if not candidates:
                raise ValueError("epub has no OPF package document")
            opf_path = candidates[0]
        opf_dir = opf_path.rsplit("/", 1)[0] + "/" if "/" in opf_path else ""
        package = ET.fromstring(archive.read(opf_path).decode("utf-8", "replace"))

        title = None
        manifest = {}
        spine = []
        for element in package.iter():
            name = local(element.tag)
            if name == "title" and title is None and element.text:
                title = element.text.strip()
            elif name == "item":
                manifest[element.get("id")] = element.get("href")
            elif name == "itemref":
                spine.append(element.get("idref"))

        parts = []
        for idref in spine:
            href = manifest.get(idref)
            if not href:
                continue
            target = opf_dir + unquote(href.split("#", 1)[0])
            target = target.replace("\\", "/")
            while "/../" in "/" + target:
                target = re.sub(r"[^/]+/\.\./", "", target, count=1)
            target = target.lstrip("/")
            if target not in names:
                continue
            markup = archive.read(target).decode("utf-8", "replace")
            text = html_to_text(markup)
            if text:
                parts.append(text)

        if not parts:
            return ExtractResult(title=title, status="empty", chunks=[])
        return _finish(title, chunks_from_text("\n\n".join(parts)))


def palmdoc_decompress(data: bytes) -> bytes:
    """PalmDOC / LZ77 decompression used by MOBI text records."""
    out = bytearray()
    index = 0
    length = len(data)
    while index < length:
        byte = data[index]
        index += 1
        if byte == 0:
            if index < length:
                out.append(data[index])
                index += 1
        elif byte <= 8:
            out += data[index:index + byte]
            index += byte
        elif byte <= 0x7F:
            out.append(byte)
        elif byte <= 0xBF:
            if index < length:
                word = (byte << 8) | data[index]
                index += 1
                distance = (word >> 3) & 0x07FF
                run = (word & 0x07) + 3
                start = len(out) - distance
                if distance > 0 and start >= 0:
                    for offset in range(run):
                        out.append(out[start + offset])
        else:
            out.append(0x20)
            out.append(byte ^ 0x80)
    return bytes(out)


MOBI_EXTRA_FLAGS_OFFSET = 16 + 0xE0  # "Extra Record Data Flags" at MOBI header offset 0xE0 (record-0 relative)


def extract_mobi(path: Path) -> ExtractResult:
    size = path.stat().st_size
    with open(path, "rb") as handle:
        header = handle.read(78)
        if len(header) < 78:
            raise ValueError("mobi header truncated")
        num_records = int.from_bytes(header[76:78], "big")
        if num_records <= 0:
            raise ValueError("mobi record table is empty (numrec=0)")
        table = handle.read(8 * num_records)
        offsets = []
        for index in range(num_records):
            chunk = table[index * 8:index * 8 + 4]
            if len(chunk) < 4:
                raise ValueError("mobi record table truncated")
            offsets.append(int.from_bytes(chunk, "big"))
        if not offsets or offsets[0] == 0:
            raise ValueError("mobi record 0 offset is invalid")

        handle.seek(offsets[0])
        record0 = handle.read(4096)
        if len(record0) < 16:
            raise ValueError("mobi record 0 truncated")
        compression = int.from_bytes(record0[0:2], "big")
        text_length = int.from_bytes(record0[4:8], "big")
        text_records = int.from_bytes(record0[8:10], "big")
        encryption = int.from_bytes(record0[12:14], "big")
        if encryption != 0:
            raise ValueError("mobi is encrypted (encryption type %d)" % encryption)
        has_mobi_header = record0[16:20] == b"MOBI"
        encoding_code = 65001
        if has_mobi_header:
            encoding_code = int.from_bytes(record0[28:32], "big")
            if len(record0) >= MOBI_EXTRA_FLAGS_OFFSET + 2:
                extra = int.from_bytes(record0[MOBI_EXTRA_FLAGS_OFFSET:MOBI_EXTRA_FLAGS_OFFSET + 2], "big")
                if extra != 0:
                    raise ValueError("mobi extra record data flags %d not supported" % extra)
        if compression not in (0, 1, 2):
            raise ValueError("mobi compression type %d is not supported (HUFF/CDIC)" % compression)

        if text_records <= 0:
            raise ValueError("mobi has no text records")
        pieces = []
        read_records = 0
        for record_index in range(1, 1 + text_records):
            if record_index >= len(offsets):
                break
            start = offsets[record_index]
            end = offsets[record_index + 1] if record_index + 1 < len(offsets) else size
            if end <= start:
                continue
            handle.seek(start)
            raw = handle.read(end - start)
            pieces.append(palmdoc_decompress(raw) if compression == 2 else raw)
            read_records += 1
            if read_records > 40000:
                break

    blob = b"".join(pieces)
    if len(blob) > text_length > 0:
        blob = blob[:text_length]
    if text_length > 0 and len(blob) < text_length * 0.5:
        raise ValueError("mobi text shorter than declared (%d of %d bytes)" % (len(blob), text_length))

    if encoding_code == 65001:
        encoding = "utf-8"
    elif encoding_code == 1252:
        encoding = "cp1252"
    else:
        encoding = "utf-8"
    text = blob.decode(encoding, errors="replace")
    text = html_to_text(text) if ("<" in text and ">" in text) else text
    return _finish(None, chunks_from_text(text))


def extract_pdf_stream(stream) -> ExtractResult:
    pypdf = load_pypdf()
    if pypdf is None:
        raise RuntimeError("pypdf is not available in the vendor folder (see SURVIVALONASTICK_VENDOR_DIR)")
    reader = pypdf.PdfReader(stream)
    title = None
    try:
        meta = reader.metadata
        if meta is not None and getattr(meta, "title", None):
            title = str(meta.title).strip() or None
    except Exception:
        title = None

    chunks = []
    for page_number, page in enumerate(reader.pages, start=1):
        try:
            text = page.extract_text() or ""
        except Exception:
            text = ""
        text = text.strip()
        if not text:
            continue
        for heading, _page, start, end, body in chunks_from_text(text, page=page_number):
            chunks.append((heading, page_number, start, end, body))
    return _finish(title, chunks)


def extract_pdf(path: Path) -> ExtractResult:
    return extract_pdf_stream(str(path))


def extract_file(path: Path, suffix: str) -> ExtractResult:
    if suffix == ".epub":
        return extract_epub(path)
    if suffix == ".mobi":
        return extract_mobi(path)
    if suffix == ".pdf":
        return extract_pdf(path)
    return extract_text_file(path, suffix)


# --------------------------------------------------------------------------- #
# SQLite connection, schema, lock, corruption handling
# --------------------------------------------------------------------------- #

DDL = """
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE IF NOT EXISTS documents (
    doc_id INTEGER PRIMARY KEY,
    rel_path TEXT NOT NULL UNIQUE,
    corpus TEXT NOT NULL,
    kind TEXT NOT NULL,
    title TEXT,
    size INTEGER,
    mtime_ns INTEGER,
    extractor TEXT,
    status TEXT NOT NULL,
    error TEXT,
    updated_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS chunks (
    chunk_id INTEGER PRIMARY KEY,
    doc_id INTEGER NOT NULL REFERENCES documents(doc_id) ON DELETE CASCADE,
    ord INTEGER NOT NULL,
    heading TEXT,
    page INTEGER,
    char_start INTEGER,
    char_end INTEGER,
    body TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS chunks_doc ON chunks(doc_id);
CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(
    heading, body, content='chunks', content_rowid='chunk_id', tokenize='porter unicode61'
);
CREATE TRIGGER IF NOT EXISTS chunks_ai AFTER INSERT ON chunks BEGIN
    INSERT INTO chunks_fts(rowid, heading, body) VALUES (new.chunk_id, new.heading, new.body);
END;
CREATE TRIGGER IF NOT EXISTS chunks_ad AFTER DELETE ON chunks BEGIN
    INSERT INTO chunks_fts(chunks_fts, rowid, heading, body)
    VALUES ('delete', old.chunk_id, old.heading, old.body);
END;
CREATE TRIGGER IF NOT EXISTS chunks_au AFTER UPDATE ON chunks BEGIN
    INSERT INTO chunks_fts(chunks_fts, rowid, heading, body)
    VALUES ('delete', old.chunk_id, old.heading, old.body);
    INSERT INTO chunks_fts(rowid, heading, body) VALUES (new.chunk_id, new.heading, new.body);
END;
CREATE TABLE IF NOT EXISTS zim_sources (
    rel_path TEXT PRIMARY KEY,
    title TEXT,
    uuid TEXT,
    size INTEGER,
    mtime_ns INTEGER,
    has_index INTEGER NOT NULL DEFAULT 0,
    articles INTEGER,
    status TEXT,
    error TEXT
);
"""

CORRUPT_MARKERS = ("malformed", "not a database", "database disk image", "corrupt")
LOCK_MARKERS = ("locked", "busy")


def is_corruption_error(exc: BaseException) -> bool:
    """True only for the malformed/corrupt SQLite signatures, never for lock/IO errors."""
    if not isinstance(exc, sqlite3.DatabaseError):
        return False
    message = str(exc).lower()
    if any(marker in message for marker in LOCK_MARKERS):
        return False
    return any(marker in message for marker in CORRUPT_MARKERS)


def connect(index_path=None, busy_timeout_ms=5000):
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    connection = sqlite3.connect(str(path))
    connection.isolation_level = None  # explicit BEGIN IMMEDIATE / COMMIT
    connection.execute("PRAGMA busy_timeout = %d" % int(busy_timeout_ms))
    connection.execute("PRAGMA foreign_keys = ON")
    return connection


class LockBusy(RuntimeError):
    """Another writer holds the index lock."""


@contextmanager
def writer_lock(lock_path=None, timeout=0.0):
    """OS byte-range lock on a sibling file (released by the OS if the process dies)."""
    path = Path(lock_path) if lock_path else DEFAULT_LOCK_PATH
    path.parent.mkdir(parents=True, exist_ok=True)
    handle = open(path, "a+b")
    try:
        handle.seek(0, os.SEEK_END)
        if handle.tell() == 0:
            handle.write(b"0")
            handle.flush()
        deadline = time.monotonic() + max(0.0, float(timeout))
        while True:
            try:
                handle.seek(0)
                if os.name == "nt":
                    import msvcrt

                    msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl

                    fcntl.flock(handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() >= deadline:
                    raise LockBusy(str(path))
                time.sleep(0.1)
        try:
            yield path
        finally:
            try:
                handle.seek(0)
                if os.name == "nt":
                    import msvcrt

                    msvcrt.locking(handle.fileno(), msvcrt.LK_UNLCK, 1)
                else:
                    import fcntl

                    fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
    finally:
        handle.close()


def _meta_value(connection, key):
    row = connection.execute("SELECT value FROM meta WHERE key = ?", (key,)).fetchone()
    return row[0] if row else None


def _set_meta(connection, key, value):
    connection.execute(
        "INSERT INTO meta (key, value) VALUES (?, ?) "
        "ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        (key, str(value)),
    )


def create_schema(connection):
    connection.executescript(DDL)
    connection.execute("BEGIN IMMEDIATE")
    try:
        _set_meta(connection, "schema_version", SCHEMA_VERSION)
        connection.execute("COMMIT")
    except Exception:
        connection.execute("ROLLBACK")
        raise


def _schema_version(connection):
    try:
        return _meta_value(connection, "schema_version")
    except sqlite3.OperationalError:
        return None  # no meta table yet


def _remove_db_files(path: Path):
    for suffix in ("", "-journal", "-wal", "-shm"):
        candidate = Path(str(path) + suffix)
        try:
            if candidate.exists():
                candidate.unlink()
        except OSError:
            pass


def recover_corrupt_index(index_path=None):
    """Move a corrupt database aside. Must be called with the writer lock held."""
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    backup = Path(str(path) + ".corrupt")
    try:
        if backup.exists():
            backup.unlink()
    except OSError:
        pass
    if path.exists():
        os.replace(str(path), str(backup))
    for suffix in ("-journal", "-wal", "-shm"):
        candidate = Path(str(path) + suffix)
        try:
            if candidate.exists():
                candidate.unlink()
        except OSError:
            pass
    return backup


def verify_index(index_path=None):
    """Run PRAGMA quick_check and a sample query. Only --verify / server startup call this."""
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    if not path.exists():
        return {"ok": False, "detail": "index missing"}
    try:
        connection = connect(path)
        try:
            check = connection.execute("PRAGMA quick_check").fetchone()
            status = check[0] if check else "unknown"
            if status != "ok":
                return {"ok": False, "detail": "quick_check: %s" % status}
            sample = search("water", limit=1, index_path=path)
            return {"ok": True, "detail": "quick_check ok", "sample_hits": len(sample)}
        finally:
            connection.close()
    except sqlite3.DatabaseError as exc:
        return {"ok": False, "detail": str(exc), "corrupt": is_corruption_error(exc)}


# --------------------------------------------------------------------------- #
# Index state
# --------------------------------------------------------------------------- #

_SCAN_STATUS = {"running": False, "started": None, "finished": None, "result": None, "error": None}
_SCAN_LOCK = threading.Lock()


def scan_status():
    return dict(_SCAN_STATUS)


def index_is_current(index_path=None):
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    if not path.exists() or path.stat().st_size < 4096:
        return False
    try:
        connection = connect(path)
        try:
            return _schema_version(connection) == SCHEMA_VERSION
        finally:
            connection.close()
    except sqlite3.DatabaseError:
        return False


def _reset_for_schema(index_path: Path):
    """Drop an old-schema database (schema version mismatch) before rebuilding."""
    _remove_db_files(index_path)


# --------------------------------------------------------------------------- #
# Incremental ingest
# --------------------------------------------------------------------------- #


def _write_document(connection, rel_path, corpus, kind, title, size, mtime_ns, status, error, chunks):
    connection.execute("BEGIN IMMEDIATE")
    try:
        row = connection.execute(
            "SELECT doc_id FROM documents WHERE rel_path = ?", (rel_path,)
        ).fetchone()
        if row:
            doc_id = row[0]
            connection.execute("DELETE FROM chunks WHERE doc_id = ?", (doc_id,))
            connection.execute(
                "UPDATE documents SET corpus = ?, kind = ?, title = ?, size = ?, mtime_ns = ?, "
                "extractor = ?, status = ?, error = ?, updated_at = ? WHERE doc_id = ?",
                (corpus, kind, title, size, mtime_ns, EXTRACTOR_VERSION, status, error,
                 time.strftime("%Y-%m-%dT%H:%M:%S"), doc_id),
            )
        else:
            cursor = connection.execute(
                "INSERT INTO documents (rel_path, corpus, kind, title, size, mtime_ns, extractor, "
                "status, error, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (rel_path, corpus, kind, title, size, mtime_ns, EXTRACTOR_VERSION, status, error,
                 time.strftime("%Y-%m-%dT%H:%M:%S")),
            )
            doc_id = cursor.lastrowid
        rows = [
            (doc_id, ord_, heading, page, start, end, body)
            for ord_, (heading, page, start, end, body) in enumerate(chunks)
        ]
        if rows:
            connection.executemany(
                "INSERT INTO chunks (doc_id, ord, heading, page, char_start, char_end, body) "
                "VALUES (?, ?, ?, ?, ?, ?, ?)",
                rows,
            )
        connection.execute("COMMIT")
    except Exception:
        connection.execute("ROLLBACK")
        raise


def _extract_to_row(path: Path, suffix: str):
    """Return (title, status, error, chunks) without ever raising."""
    try:
        result = extract_file(path, suffix)
        return result.title, result.status, result.error, result.chunks
    except Exception as exc:  # per-file isolation: record the error and move on
        return None, "error", "%s: %s" % (type(exc).__name__, exc), []


def _usable_zim_index(archive):
    """True only for a ZIM with a usable search index.

    Some PDF-shelf ZIMs (the zimgit / usda family) declare a full-text index that is
    an empty stub and have no title index at all - searching them returns nothing.
    The title index is what distinguishes a usable archive.
    """
    try:
        return bool(archive.has_fulltext_index and archive.has_title_index)
    except Exception:
        return False


def _zim_info(libzim, path: Path):
    archive = libzim.reader.Archive(str(path))
    meta = {}
    for key in ("Title", "Name", "Language", "Description"):
        try:
            value = archive.get_metadata(key)
            if isinstance(value, bytes):
                value = value.decode("utf-8", "replace")
            meta[key] = value
        except Exception:
            pass
    try:
        uuid = str(archive.uuid)
    except Exception:
        uuid = None
    return archive, meta, uuid


def _zim_pdf_chunks(archive):
    """Yield (entry_path, ExtractResult) for every PDF entry of an index-less ZIM."""
    pypdf = load_pypdf()
    total = archive.all_entry_count
    for index in range(total):
        try:
            entry = archive.get_entry_by_id(index)
        except Exception:
            continue
        try:
            if getattr(entry, "is_redirect", False):
                continue
            item = entry.get_item()
        except Exception:
            continue
        if item is None:
            continue
        try:
            mimetype = item.mimetype
        except Exception:
            continue
        if mimetype != "application/pdf":
            continue
        entry_path = entry.path
        if pypdf is None:
            yield entry_path, ExtractResult(status="error", error="pypdf is not available")
            continue
        try:
            payload = bytes(item.content)
            result = extract_pdf_stream(io.BytesIO(payload))
        except Exception as exc:
            result = ExtractResult(status="error", error="%s: %s" % (type(exc).__name__, exc))
        yield entry_path, result


def _update_zims(connection, drive_root: Path, stats, include_pdf=True):
    libzim = load_libzim()
    zims = discover_zims(drive_root)
    force = (_meta_value(connection, "zim_scan_version") != ZIM_SCAN_VERSION
             or _meta_value(connection, "extractor_version") != EXTRACTOR_VERSION)
    seen = set()
    for rel_path, path in zims:
        seen.add(rel_path)
        try:
            stat = path.stat()
        except OSError:
            continue
        existing = None
        if not force:
            existing = connection.execute(
                "SELECT size, mtime_ns, has_index FROM zim_sources WHERE rel_path = ?", (rel_path,)
            ).fetchone()
        if existing and existing[0] == stat.st_size and existing[1] == stat.st_mtime_ns:
            stats["zim_unchanged"] += 1
            continue
        if libzim is None:
            status, error, has_index, articles, title, uuid = "error", "libzim is not available", 0, None, None, None
        else:
            try:
                archive, meta, uuid = _zim_info(libzim, path)
                title = meta.get("Title") or meta.get("Name")
                has_index = 1 if _usable_zim_index(archive) else 0
                try:
                    articles = archive.article_count
                except Exception:
                    articles = None
                status, error = "ok", None
            except Exception as exc:
                status, error = "error", "%s: %s" % (type(exc).__name__, exc)
                has_index, articles, title = 0, None, None
        connection.execute("BEGIN IMMEDIATE")
        try:
            connection.execute(
                "INSERT INTO zim_sources (rel_path, title, uuid, size, mtime_ns, has_index, articles, status, error) "
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) "
                "ON CONFLICT(rel_path) DO UPDATE SET title=excluded.title, uuid=excluded.uuid, "
                "size=excluded.size, mtime_ns=excluded.mtime_ns, has_index=excluded.has_index, "
                "articles=excluded.articles, status=excluded.status, error=excluded.error",
                (rel_path, title, uuid, stat.st_size, stat.st_mtime_ns, has_index, articles, status, error),
            )
            connection.execute("COMMIT")
        except Exception:
            connection.execute("ROLLBACK")
            raise
        stats["zims"] += 1
        if status == "error":
            stats["errors"] += 1
            continue
        if has_index or not include_pdf:
            continue
        # index-less ZIM: its PDF entries become virtual documents `<zim>::<entry>`
        prefix = rel_path + "::"
        connection.execute("BEGIN IMMEDIATE")
        try:
            connection.execute("DELETE FROM documents WHERE rel_path LIKE ? ESCAPE '\\'",
                               (prefix.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%",))
            connection.execute("COMMIT")
        except Exception:
            connection.execute("ROLLBACK")
            raise
        try:
            archive = libzim.reader.Archive(str(path))
        except Exception as exc:
            stats["errors"] += 1
            continue
        for entry_path, result in _zim_pdf_chunks(archive):
            virtual = prefix + entry_path
            _write_document(connection, virtual, ZIM_PDF_CORPUS, "zim-pdf", result.title,
                            stat.st_size, stat.st_mtime_ns, result.status, result.error,
                            result.chunks)
            if result.status == "ok":
                stats["added"] += 1
                stats["chunks"] += len(result.chunks)
            elif result.status == "empty":
                stats["empty"] += 1
            else:
                stats["errors"] += 1
    # ZIMs that disappeared
    for (rel_path,) in connection.execute("SELECT rel_path FROM zim_sources").fetchall():
        if rel_path not in seen:
            connection.execute("BEGIN IMMEDIATE")
            try:
                connection.execute("DELETE FROM zim_sources WHERE rel_path = ?", (rel_path,))
                connection.execute(
                    "DELETE FROM documents WHERE rel_path LIKE ? ESCAPE '\\'",
                    (rel_path.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "::%",),
                )
                connection.execute("COMMIT")
            except Exception:
                connection.execute("ROLLBACK")
                raise
            stats["removed"] += 1
    connection.execute("BEGIN IMMEDIATE")
    try:
        _set_meta(connection, "zim_scan_version", ZIM_SCAN_VERSION)
        connection.execute("COMMIT")
    except Exception:
        connection.execute("ROLLBACK")
        raise


def _update_index_locked(drive_root=None, index_path=None, include_zim=True, include_zim_pdf=True,
                         busy_timeout_ms=5000, quiet=True):
    root = resolve_drive_root(drive_root)
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    stats = {"added": 0, "updated": 0, "removed": 0, "unchanged": 0, "errors": 0, "empty": 0,
             "chunks": 0, "documents": 0, "zims": 0, "zim_unchanged": 0, "rebuilt": False,
             "recovered": None, "skipped": 0}

    connection = None
    try:
        if path.exists():
            version = None
            try:
                probe = connect(path, busy_timeout_ms)
                try:
                    version = _schema_version(probe)
                    probe.execute("SELECT COUNT(*) FROM sqlite_master").fetchone()
                finally:
                    probe.close()
            except sqlite3.DatabaseError as exc:
                if not is_corruption_error(exc):
                    raise
                backup = recover_corrupt_index(path)
                stats["recovered"] = str(backup)
                stats["rebuilt"] = True
            else:
                if version != SCHEMA_VERSION:
                    _remove_db_files(path)
                    stats["rebuilt"] = True
        if not path.exists():
            connection = connect(path, busy_timeout_ms)
            create_schema(connection)
            stats["rebuilt"] = True
        else:
            connection = connect(path, busy_timeout_ms)
            connection.execute("SELECT 1 FROM documents LIMIT 1").fetchall()

        _set_meta(connection, "last_scan_started", time.strftime("%Y-%m-%dT%H:%M:%S"))
        existing = {
            rel: (doc_id, size, mtime_ns, extractor, status)
            for doc_id, rel, size, mtime_ns, extractor, status in connection.execute(
                "SELECT doc_id, rel_path, size, mtime_ns, extractor, status FROM documents"
            ).fetchall()
        }
        seen = set()
        for corpus, rel_path, file_path, suffix in iter_corpus_files(root):
            seen.add(rel_path)
            try:
                stat = file_path.stat()
            except OSError:
                stats["skipped"] += 1
                continue
            row = existing.get(rel_path)
            # a file recorded as `error` is retried on every scan (it may have been transient,
            # or the extractor may have been fixed without a version bump)
            if (row and row[1] == stat.st_size and row[2] == stat.st_mtime_ns
                    and row[3] == EXTRACTOR_VERSION and row[4] != "error"):
                stats["unchanged"] += 1
                continue
            title, status, error, chunks = _extract_to_row(file_path, suffix)
            try:
                _write_document(connection, rel_path, corpus, kind_of(suffix), title, stat.st_size,
                                stat.st_mtime_ns, status, error, chunks)
            except sqlite3.Error as exc:
                stats["errors"] += 1
                if not quiet:
                    print("write failed for %s: %s" % (rel_path, exc), file=sys.stderr)
                continue
            if row:
                stats["updated"] += 1
            else:
                stats["added"] += 1
            if status == "ok":
                stats["chunks"] += len(chunks)
            elif status == "empty":
                stats["empty"] += 1
            else:
                stats["errors"] += 1

        # documents whose files vanished (ZIM virtual docs are handled in _update_zims)
        stale = [rel for rel in existing if rel not in seen and "::" not in rel]
        for rel_path in stale:
            connection.execute("BEGIN IMMEDIATE")
            try:
                connection.execute("DELETE FROM documents WHERE rel_path = ?", (rel_path,))
                connection.execute("COMMIT")
            except Exception:
                connection.execute("ROLLBACK")
                raise
            stats["removed"] += 1

        if include_zim:
            _update_zims(connection, root, stats, include_pdf=include_zim_pdf)

        connection.execute("BEGIN IMMEDIATE")
        try:
            total_docs = connection.execute("SELECT COUNT(*) FROM documents").fetchone()[0]
            total_chunks = connection.execute("SELECT COUNT(*) FROM chunks").fetchone()[0]
            stats["documents"] = total_docs
            stats["chunks"] = total_chunks
            _set_meta(connection, "last_scan_ended", time.strftime("%Y-%m-%dT%H:%M:%S"))
            _set_meta(connection, "extractor_version", EXTRACTOR_VERSION)
            connection.execute("COMMIT")
        except Exception:
            connection.execute("ROLLBACK")
            raise
        return stats
    finally:
        if connection is not None:
            connection.close()


def update_index(drive_root=None, index_path=None, include_zim=True, include_zim_pdf=True,
                 timeout=0.0, busy_timeout_ms=5000, quiet=True):
    """Incrementally update the index. Returns a stats dict, or {'locked': True}."""
    try:
        with writer_lock(Path(str(index_path) + ".lock") if index_path else None, timeout=timeout):
            return _update_index_locked(drive_root, index_path, include_zim, include_zim_pdf,
                                        busy_timeout_ms, quiet)
    except LockBusy:
        return {"locked": True}
    except sqlite3.OperationalError as exc:
        if any(marker in str(exc).lower() for marker in LOCK_MARKERS):
            return {"locked": True, "detail": str(exc)}
        raise


def rebuild_index(drive_root=None, index_path=None, include_zim=True, timeout=60.0, quiet=True):
    """Delete the index and rebuild it from scratch under the writer lock."""
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    try:
        with writer_lock(Path(str(path) + ".lock") if index_path else None, timeout=timeout):
            _remove_db_files(path)
            return _update_index_locked(drive_root, index_path, include_zim, True, 5000, quiet)
    except LockBusy:
        return {"locked": True}


def start_background_scan(drive_root=None, index_path=None):
    """Run update_index in a daemon thread (startup never blocks on a scan)."""
    with _SCAN_LOCK:
        if _SCAN_STATUS["running"]:
            return False
        _SCAN_STATUS.update(running=True, started=time.time(), finished=None, result=None, error=None)

    def worker():
        try:
            result = update_index(drive_root=drive_root, index_path=index_path, timeout=0.0, quiet=True)
            _SCAN_STATUS.update(result=result)
        except Exception as exc:  # keep the server alive
            _SCAN_STATUS.update(error="%s: %s" % (type(exc).__name__, exc))
        finally:
            _SCAN_STATUS.update(running=False, finished=time.time())

    threading.Thread(target=worker, name="docs-index-scan", daemon=True).start()
    return True


# --------------------------------------------------------------------------- #
# Query building and search
# --------------------------------------------------------------------------- #

MAX_QUERY_TERMS = 12
# Hybrid search: Reciprocal Rank Fusion over the keyword list and the vector list.
# k = 60 is the usual smoothing constant; only the top 50 of each list enter the fusion.
RRF_K = 60
HYBRID_CANDIDATES = 50
VECTOR_SNIPPET_CHARS = 160


def query_terms(query):
    raw = re.findall(r"[A-Za-z0-9_]+", (query or "").lower())
    terms = []
    for token in raw:
        if len(token) < 2:
            continue
        if token in STOPWORDS:
            continue
        if token not in terms:
            terms.append(token)
    if not terms:
        # every token was a stopword: fall back to the raw tokens so a nonsense query is still a query
        terms = [token for token in raw if len(token) >= 2][:MAX_QUERY_TERMS]
    return terms[:MAX_QUERY_TERMS]


def build_match(terms, mode="and"):
    joiner = " AND " if mode == "and" else " OR "
    return joiner.join('"{0}"'.format(term.replace('"', '""')) for term in terms)


def escape_fts_query(query):
    """Stopword-stripped AND match string (kept for callers that import it)."""
    terms = query_terms(query)
    return build_match(terms, "and") if terms else ""


def ensure_index(index_path=None, drive_root=None):
    """Build the index if missing or stale (blocking; CLI/one-shot callers only)."""
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    if not index_is_current(path):
        return update_index(drive_root=drive_root, index_path=path, timeout=30.0, quiet=True)
    return None


def _run_search(connection, match, limit):
    return connection.execute(
        "SELECT chunks_fts.rowid, d.rel_path, d.corpus, d.title, d.kind, c.heading, c.page, c.ord, "
        "       snippet(chunks_fts, 1, '[', ']', '...', 12) AS snip, bm25(chunks_fts) AS score "
        "FROM chunks_fts "
        "JOIN chunks c ON c.chunk_id = chunks_fts.rowid "
        "JOIN documents d ON d.doc_id = c.doc_id "
        "WHERE chunks_fts MATCH ? AND d.status = 'ok' "
        "ORDER BY score LIMIT ?",
        (match, int(limit)),
    ).fetchall()


def _lexical_rows(connection, query, limit, mode="auto"):
    """Keyword rows [(row, match_mode)]: auto = AND then OR backfill, else one query."""
    terms = query_terms(query)
    if not terms:
        return []
    limit = max(1, min(50, int(limit)))
    if mode == "auto":
        seen = set()
        rows = []
        for candidate in ("and", "or"):
            hits = _run_search(connection, build_match(terms, candidate), limit)
            for row in hits:
                if row[0] in seen:
                    continue
                seen.add(row[0])
                rows.append((row, candidate))
                if len(rows) >= limit:
                    break
            if len(rows) >= limit:
                break
        return rows
    return [(row, mode) for row in _run_search(connection, build_match(terms, mode), limit)]


def _matches_corpora(corpus, wanted):
    return not wanted or str(corpus).lower() in wanted


def _lexical_result(row, used):
    (_chunk_id, rel_path, corpus, title, kind, heading, page, ord_, snippet, score) = row
    return {
        "corpus": corpus,
        "path": rel_path,
        "title": title,
        "kind": kind,
        "heading": heading or "",
        "page": page,
        "ord": ord_,
        "snippet": snippet or "",
        "score": round(-score, 3),
        "match_mode": used,
    }


def _vector_snippet(body, terms, width=VECTOR_SNIPPET_CHARS):
    text = " ".join((body or "").split())
    if not text:
        return ""
    lower = text.lower()
    position = -1
    for term in terms:
        found = lower.find(term.lower())
        if found >= 0 and (position < 0 or found < position):
            position = found
    if position < 0:
        return text[:width] + ("..." if len(text) > width else "")
    start = max(0, position - width // 3)
    end = min(len(text), start + width)
    return ("..." if start > 0 else "") + text[start:end] + ("..." if end < len(text) else "")


def _chunk_metadata(connection, chunk_ids):
    """chunk_id -> (chunk_id, rel_path, corpus, title, kind, heading, page, ord, body)."""
    if not chunk_ids:
        return {}
    placeholders = ",".join("?" for _ in chunk_ids)
    rows = connection.execute(
        "SELECT c.chunk_id, d.rel_path, d.corpus, d.title, d.kind, c.heading, c.page, c.ord, c.body "
        "FROM chunks c JOIN documents d ON d.doc_id = c.doc_id "
        "WHERE c.chunk_id IN (%s) AND d.status = 'ok'" % placeholders,
        [int(cid) for cid in chunk_ids],
    ).fetchall()
    return {int(row[0]): row for row in rows}


def _vector_result(meta, score, terms, mode):
    (_chunk_id, rel_path, corpus, title, kind, heading, page, ord_, body) = meta
    return {
        "corpus": corpus,
        "path": rel_path,
        "title": title,
        "kind": kind,
        "heading": heading or "",
        "page": page,
        "ord": ord_,
        "snippet": _vector_snippet(body, terms),
        "score": round(float(score), 4),
        "match_mode": mode,
    }


def _fallback_to_lexical(connection, query, limit, corpora, outcome, reason):
    wanted = {c.lower() for c in corpora} if corpora else None
    rows = _lexical_rows(connection, query, limit, "auto")
    rows = [(row, used) for row, used in rows if _matches_corpora(row[3], wanted)]
    outcome["results"] = [_lexical_result(row, used) for row, used in rows]
    outcome["mode_used"] = "lexical"
    outcome["reason"] = reason
    return outcome


def search_ex(query, limit=8, index_path=None, corpora=None, mode="hybrid",
              drive_root=None, embed_fn=None, vectors_path=None):
    """Search and report which mode actually ran.

    Returns {"results": [...], "mode_requested": ..., "mode_used": ..., "reason": ...}.
    Modes: "lexical" (alias of "auto": stopword-stripped porter AND then OR backfill),
    "and"/"or" (one keyword query), "vector" (float16 sidecar cosine only) and
    "hybrid" (RRF over the porter AND matches top-50 and the vector top-50, k = 60).
    The lexical side of hybrid is AND-only on purpose: the OR backfill is low
    precision (a common word matches half the corpus) and, fused with equal weight,
    it pushed the semantic hits down (measured 2026-12-30: paraphrase accepted@5
    5/10 with the backfill vs 8/10 without, lexical set MRR 0.848 vs 0.905).
    When the vector sidecar, numpy, the CPU embedding server or the pinned model is
    not available, "hybrid"/"vector" fall back to "auto" keyword results with a reason.
    """
    requested = mode
    if mode == "lexical":
        mode = "auto"
    outcome = {
        "results": [],
        "mode_requested": requested,
        "mode_used": "lexical" if mode in ("auto", "and", "or") else mode,
        "reason": None,
    }
    if mode not in ("auto", "and", "or", "vector", "hybrid"):
        raise ValueError("unknown search mode: %r" % (mode,))
    terms = query_terms(query)
    if not terms:
        return outcome
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    if not path.exists():
        return outcome
    limit = max(1, min(50, int(limit)))
    connection = None
    try:
        connection = connect(path)
        if mode in ("auto", "and", "or"):
            wanted = {c.lower() for c in corpora} if corpora else None
            rows = _lexical_rows(connection, query, limit, mode)
            rows = [(row, used) for row, used in rows if _matches_corpora(row[3], wanted)]
            outcome["results"] = [_lexical_result(row, used) for row, used in rows]
            outcome["mode_used"] = mode if mode in ("and", "or") else "lexical"
            return outcome

        import vectors as vector_store
        vectors_file = Path(vectors_path) if vectors_path else vector_store.default_vectors_path(path)
        sidecar, reason = vector_store.load_sidecar(
            vectors_path=vectors_file, model_sha256=vector_store.EMBED_MODEL_SHA256)
        if sidecar is None:
            return _fallback_to_lexical(connection, query, limit, corpora, outcome, reason)
        if sidecar.count <= 0:
            return _fallback_to_lexical(connection, query, limit, corpora, outcome,
                                        "vector sidecar is empty (run --embed)")
        try:
            if embed_fn is not None:
                query_vector = embed_fn(vector_store.query_text(query))
            else:
                query_vector = vector_store.embed_query_vector(query, drive_root=drive_root)
        except (vector_store.EmbedUnavailable, vector_store.EmbedError,
                vector_store.EmbedOverflow) as exc:
            return _fallback_to_lexical(connection, query, limit, corpora, outcome, str(exc))

        vector_hits = vector_store.vector_search(query_vector, sidecar,
                                                 limit=HYBRID_CANDIDATES)
        wanted = {c.lower() for c in corpora} if corpora else None
        metadata = _chunk_metadata(connection, [cid for cid, _score in vector_hits])
        vector_ranked = []
        for chunk_id, score in vector_hits:
            meta = metadata.get(int(chunk_id))
            if meta is None or not _matches_corpora(meta[2], wanted):
                continue
            vector_ranked.append((int(chunk_id), float(score), meta))
        if mode == "vector":
            outcome["results"] = [
                _vector_result(meta, score, terms, "vector")
                for _cid, score, meta in vector_ranked[:limit]
            ]
            outcome["mode_used"] = "vector"
            return outcome

        lexical_rows = _lexical_rows(connection, query, HYBRID_CANDIDATES, "and")
        lexical_rows = [(row, used) for row, used in lexical_rows
                        if _matches_corpora(row[3], wanted)]
        # Fusion votes are per document, not per chunk: a book with hundreds of
        # chunks in the top 50 would otherwise collect several 1/(k + rank) terms
        # and outrank a one-chunk guide (measured 2026-12-30 with the 768-d model:
        # chunk-level votes dropped the lexical set from 12/14 to 11/14 hit@1).
        lexical_rank = {}
        lexical_map = {}
        for row, used in lexical_rows:
            doc_key = row[1]
            if doc_key in lexical_map:
                continue
            lexical_rank[doc_key] = len(lexical_rank) + 1
            lexical_map[doc_key] = (row, used)
        vector_rank = {}
        vector_map = {}
        for chunk_id, score, meta in vector_ranked:
            doc_key = meta[1]
            if doc_key in vector_map:
                continue
            vector_rank[doc_key] = len(vector_rank) + 1
            vector_map[doc_key] = (chunk_id, score, meta)
        scores = {}
        for doc_key, position in lexical_rank.items():
            scores[doc_key] = scores.get(doc_key, 0.0) + 1.0 / (RRF_K + position)
        for doc_key, position in vector_rank.items():
            scores[doc_key] = scores.get(doc_key, 0.0) + 1.0 / (RRF_K + position)
        big = 10 ** 9
        ordered = sorted(scores.items(), key=lambda item: (
            -item[1], lexical_rank.get(item[0], big), vector_rank.get(item[0], big), item[0]))
        results = []
        for doc_key, fused in ordered[:limit]:
            if doc_key in lexical_map:
                row, _used = lexical_map[doc_key]
                item = _lexical_result(row, "hybrid")
                item["score"] = round(fused, 4)
            else:
                _chunk_id, _score, meta = vector_map[doc_key]
                item = _vector_result(meta, fused, terms, "hybrid")
            item["lexical_rank"] = lexical_rank.get(doc_key)
            item["vector_rank"] = vector_rank.get(doc_key)
            item["matched_by"] = ("both" if doc_key in lexical_rank and doc_key in vector_rank
                                  else "lexical" if doc_key in lexical_rank else "vector")
            results.append(item)
        outcome["results"] = results
        outcome["mode_used"] = "hybrid"
        outcome["vector_hits"] = len(vector_ranked)
        outcome["lexical_hits"] = len(lexical_rows)
        return outcome
    except sqlite3.DatabaseError:
        outcome["results"] = []
        outcome["reason"] = "index database error"
        return outcome
    finally:
        if connection is not None:
            connection.close()


def search(query, limit=8, index_path=None, corpora=None, mode="hybrid", drive_root=None):
    """Search the docs index; returns the list of result dicts.

    Default mode is "hybrid" (keyword + vector RRF) and silently degrades to keyword
    results when the vectors or the embedding model are not available.  See
    search_ex() for the mode that actually ran and the fallback reason.
    """
    return search_ex(query, limit=limit, index_path=index_path, corpora=corpora,
                     mode=mode, drive_root=drive_root)["results"]


def chunk_by_ord(rel_path, ord_value, index_path=None):
    """Return the full body of one chunk (the citation check quotes against it)."""
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    connection = connect(path)
    try:
        row = connection.execute(
            "SELECT c.body, c.heading, c.page, d.title FROM chunks c "
            "JOIN documents d ON d.doc_id = c.doc_id "
            "WHERE d.rel_path = ? AND c.ord = ?",
            (rel_path, int(ord_value)),
        ).fetchone()
    finally:
        connection.close()
    if not row:
        return None
    return {"body": row[0], "heading": row[1], "page": row[2], "title": row[3]}


# --------------------------------------------------------------------------- #
# read_doc and stats
# --------------------------------------------------------------------------- #


def _normalise_rel(relative_path):
    return str(relative_path or "").replace("\\", "/").lstrip("/")


def resolve_doc_path(relative_path, drive_root=None):
    """Resolve a drive-relative path to a file, refusing anything outside the drive root."""
    root = resolve_drive_root(drive_root)
    cleaned = _normalise_rel(relative_path)
    if not cleaned:
        return None
    try:
        target = (root / cleaned).resolve()
        target.relative_to(root)
    except (OSError, ValueError):
        return None
    return target if target.is_file() else None


def document_text(rel_path, index_path=None):
    """Return the stored text of a document from its chunks (works for binary docs)."""
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    connection = connect(path)
    try:
        row = connection.execute(
            "SELECT doc_id, status FROM documents WHERE rel_path = ?", (rel_path,)
        ).fetchone()
        if not row:
            return None
        body = connection.execute(
            "SELECT body FROM chunks WHERE doc_id = ? ORDER BY ord", (row[0],)
        ).fetchall()
        return "\n\n".join(part[0] for part in body) if body else ""
    finally:
        connection.close()


def read_doc(relative_path, max_chars=MAX_READ_CHARS, offset=0, index_path=None, drive_root=None):
    """Read a document: from the index when indexed, else from the drive (text files only)."""
    cleaned = _normalise_rel(relative_path)
    if not cleaned:
        return None
    text = None
    if index_path is None:
        path = DEFAULT_INDEX_PATH
    else:
        path = Path(index_path)
    if path.exists():
        try:
            text = document_text(cleaned, path)
        except sqlite3.DatabaseError:
            text = None
    if text is None:
        target = resolve_doc_path(cleaned, drive_root)
        if target is None:
            return None
        if target.suffix.lower() not in TEXT_EXTENSIONS:
            return None
        text = target.read_text(encoding="utf-8", errors="replace")
        if target.suffix.lower() in HTML_EXTENSIONS:
            text = html_to_text(text)
    if text is None:
        return None
    start = max(0, int(offset))
    window = text[start:start + int(max_chars)]
    if start + len(window) < len(text):
        window += "\n\n[truncated: {0}-{1} of {2} characters shown]".format(
            start, start + len(window), len(text)
        )
    return window


def vectors_summary(index_path=None, total_chunks=0):
    """Embedding coverage from the sidecar header (no matrix load, no numpy needed)."""
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    try:
        import vectors as vector_store
    except Exception as exc:  # pragma: no cover - vectors.py ships next to this file
        return {"present": False, "reason": str(exc)}
    sidecar_path = vector_store.default_vectors_path(path)
    if not sidecar_path.is_file():
        return {"present": False, "path": sidecar_path.name, "reason": "not built; run --embed"}
    try:
        header = vector_store.sidecar_header(sidecar_path)
    except Exception as exc:
        return {"present": True, "valid": False, "path": sidecar_path.name, "reason": str(exc)}
    coverage = round(100.0 * header["count"] / total_chunks, 1) if total_chunks else 0.0
    return {
        "present": True,
        "valid": True,
        "path": sidecar_path.name,
        "count": header["count"],
        "chunks": int(total_chunks),
        "coverage_pct": coverage,
        "dtype": header["dtype"],
        "bytes": header["bytes"],
        "model_sha256": header["model_sha256"],
    }


def stats(index_path=None):
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    if not path.exists():
        return {"schema_version": None, "documents": 0, "chunks": 0, "errors": 0, "empty": 0,
                "corpora": [], "zims": [], "vectors": vectors_summary(path, 0)}
    connection = connect(path)
    try:
        corpora = connection.execute(
            "SELECT corpus, COUNT(*), SUM(CASE WHEN status = 'ok' THEN 1 ELSE 0 END), "
            "       SUM(CASE WHEN status = 'error' THEN 1 ELSE 0 END), "
            "       SUM(CASE WHEN status = 'empty' THEN 1 ELSE 0 END) "
            "FROM documents GROUP BY corpus ORDER BY corpus"
        ).fetchall()
        chunks = connection.execute(
            "SELECT d.corpus, COUNT(c.chunk_id) FROM chunks c "
            "JOIN documents d ON d.doc_id = c.doc_id GROUP BY d.corpus"
        ).fetchall()
        chunk_map = {corpus: count for corpus, count in chunks}
        documents = sum(row[1] for row in corpora)
        total_chunks = sum(chunk_map.values())
        errors = sum(row[3] or 0 for row in corpora)
        empty = sum(row[4] or 0 for row in corpora)
        zims = connection.execute(
            "SELECT rel_path, title, has_index, articles, status, error FROM zim_sources ORDER BY rel_path"
        ).fetchall()
        return {
            "schema_version": _schema_version(connection),
            "documents": documents,
            "chunks": total_chunks,
            "errors": errors,
            "empty": empty,
            "corpora": [
                {"corpus": corpus, "documents": count, "ok": ok or 0, "errors": err or 0,
                 "empty": emp or 0, "chunks": chunk_map.get(corpus, 0)}
                for corpus, count, ok, err, emp in corpora
            ],
            "zims": [
                {"rel_path": rel, "title": title, "has_index": bool(has_index),
                 "articles": articles, "status": status, "error": error}
                for rel, title, has_index, articles, status, error in zims
            ],
            "vectors": vectors_summary(path, total_chunks),
        }
    finally:
        connection.close()


# --------------------------------------------------------------------------- #
# ZIM query-time access (libzim)
# --------------------------------------------------------------------------- #

_ARCHIVE_LOCK = threading.Lock()
_ARCHIVE_CACHE = {}


def _open_archive(path: Path, use_cache=True):
    libzim = load_libzim()
    if libzim is None:
        return None
    key = str(path.resolve())
    if use_cache:
        try:
            stat = path.stat()
            cached = _ARCHIVE_CACHE.get(key)
            if cached and cached[0] == stat.st_size and cached[1] == stat.st_mtime_ns:
                return cached[2]
            archive = libzim.reader.Archive(str(path))
            _ARCHIVE_CACHE[key] = (stat.st_size, stat.st_mtime_ns, archive)
            return archive
        except Exception:
            return None
    try:
        return libzim.reader.Archive(str(path))
    except Exception:
        return None


def list_zims(drive_root=None, index_path=None):
    """ZIMs from the index table (falls back to a live scan when the index is empty)."""
    path = Path(index_path) if index_path else DEFAULT_INDEX_PATH
    if path.exists():
        try:
            connection = connect(path)
            try:
                rows = connection.execute(
                    "SELECT rel_path, title, has_index, articles, status, error "
                    "FROM zim_sources ORDER BY rel_path"
                ).fetchall()
            finally:
                connection.close()
            return [
                {"rel_path": rel, "title": title, "has_index": bool(has_index),
                 "articles": articles, "status": status, "error": error}
                for rel, title, has_index, articles, status, error in rows
            ]
        except sqlite3.DatabaseError:
            pass
    libzim = load_libzim()
    result = []
    if libzim is None:
        return result
    for rel, full in discover_zims(drive_root):
        try:
            archive = libzim.reader.Archive(str(full))
            result.append({"rel_path": rel, "title": None, "has_index": _usable_zim_index(archive),
                           "articles": archive.article_count, "status": "ok", "error": None})
        except Exception as exc:
            result.append({"rel_path": rel, "title": None, "has_index": False, "articles": None,
                           "status": "error", "error": str(exc)})
    return result


def search_zim(query, zims=None, limit_per_zim=2, max_results=6, drive_root=None):
    """Full-text search inside ZIM archives that carry their own index (query time)."""
    if not (query or "").strip():
        return []
    libzim = load_libzim()
    if libzim is None:
        return []
    from libzim.search import Query, Searcher  # type: ignore

    root = resolve_drive_root(drive_root)
    wanted = None
    if zims:
        wanted = [str(z).lower() for z in zims]
    rows = []
    for info in list_zims(drive_root):
        if not info.get("has_index"):
            continue
        rel = info["rel_path"]
        if wanted and not any(w in rel.lower() for w in wanted):
            continue
        full = root / rel
        if not full.is_file():
            continue
        archive = _open_archive(full)
        if archive is None:
            continue
        try:
            with _ARCHIVE_LOCK:
                searcher = Searcher(archive).search(Query().set_query(query))
                results = list(searcher.get_results(0, int(limit_per_zim)))
        except Exception:
            continue
        for result in results:
            snippet = result.snippet or ""
            snippet = html_to_text(snippet).replace("\n", " ")
            rows.append({
                "zim": rel,
                "title": result.title,
                "path": result.path,
                "snippet": snippet[:400],
            })
            if len(rows) >= int(max_results):
                return rows
    return rows


def read_zim_article(zim_rel, article_path, max_chars=MAX_READ_CHARS, drive_root=None):
    """Read a ZIM article through libzim and convert HTML to plain text."""
    libzim = load_libzim()
    if libzim is None:
        return None
    root = resolve_drive_root(drive_root)
    full = (root / _normalise_rel(zim_rel)).resolve()
    try:
        full.relative_to(root)
    except ValueError:
        return None
    if not full.is_file():
        return None
    archive = _open_archive(full)
    if archive is None:
        return None
    try:
        entry = archive.get_entry_by_path(article_path)
        item = entry.get_item()
        content = bytes(item.content)
        mimetype = item.mimetype
    except Exception:
        return None
    text = content.decode("utf-8", errors="replace")
    if mimetype and "html" in mimetype:
        text = html_to_text(text)
    if len(text) > int(max_chars):
        text = text[:int(max_chars)] + "\n\n[truncated at {0} characters]".format(int(max_chars))
    return text


# --------------------------------------------------------------------------- #
# Small shared utilities
# ---------------------------------------------------------------------------


def normalise_for_match(text):
    """Normalise text for quote matching (whitespace, markup, case, curly quotes, de-hyphenation)."""
    text = text or ""
    text = unicodedata.normalize("NFKC", text)
    text = html.unescape(text)
    text = re.sub(r"(?s)<[^>]+>", " ", text)
    text = text.replace("\u00ad", "")
    for source, target in (
        ("\u2019", "'"), ("\u2018", "'"), ("\u201c", '"'), ("\u201d", '"'),
        ("\u2013", "-"), ("\u2014", "-"), ("\u2212", "-"), ("\u2026", "..."),
        ("\u00a0", " "),
    ):
        text = text.replace(source, target)
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    # join words split across a line break with a hyphen: "chlor-\nine" -> "chlorine"
    text = re.sub(r"-\s*\n\s*", "", text)
    text = re.sub(r"\s+", " ", text).strip().casefold()
    return text


def _windows_hidden_flags():
    if os.name == "nt":
        return getattr(subprocess, "CREATE_NO_WINDOW", 0)
    return 0
