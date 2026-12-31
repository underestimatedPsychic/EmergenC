#!/usr/bin/env python3
"""Float16 sidecar vector store for the Survival on a Stick offline docs index (PR 2).

Vectors live in ``docs-vectors.bin`` next to ``docs-index.sqlite`` (never inside the
SQLite file, so the FTS5 index stays quick to check and easy to roll back).  The file
is little-endian throughout::

    HEADER   112 bytes   magic "EMVEC001", format version 1, dim 768, dtype 0
                         (float16), header_bytes 112, count u64, hash_kind 1,
                         model_sha256 (64 ASCII hex chars), two reserved fields
    KEYS     count * 8   chunk_id      u64 LE  (chunks.chunk_id)
    HASHES   count * 8   content_hash  u64 LE  (sha256(embed_text)[:8], little endian)
    MATRIX   count*dim*2 float16 LE, row major; each row is L2-normalized
    FOOTER   12 bytes    crc32 u32 LE over every byte before it, magic "EMVECEND"

A sidecar is written to a temp file and swapped in with ``os.replace()``.  Readers load
it into RAM once (the file handle is closed immediately) and refresh it when the
file's size or mtime changes.

``chunks.chunk_id`` is not a stable identity: the table is ``INTEGER PRIMARY KEY``
without AUTOINCREMENT and an updated document's chunks are deleted and re-inserted,
so an edited document can reuse its old chunk ids.  That is why every row also carries
``content_hash`` of the embedded text and ``--embed`` re-embeds on mismatch.

numpy is optional: on Python 3.15 the vendored cp315 wheel lives in ``vendor/py315``
(cp315 wheels are not abi3); other interpreters use their own numpy.  When numpy is
missing the sidecar is unavailable and callers fall back to lexical search.
"""

from __future__ import annotations

import hashlib
import json
import logging
import math
import os
import socket
import struct
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
import zlib
from dataclasses import dataclass
from pathlib import Path

import docsindex

MAGIC = b"EMVEC001"
END_MAGIC = b"EMVECEND"
FORMAT_VERSION = 1
DTYPE_F16 = 0
HEADER_BYTES = 112
FOOTER_BYTES = 12
HASH_KIND_SHA256_8 = 1
DIM = 768

# The pinned embedding model reads at most 512 tokens per input; /tokenize does not
# count the two special tokens the embeddings endpoint adds, so the client budget is 510.
MAX_TOKENS = 510
# /tokenize is only called on chunks that look risky: near the 1,300-char cap, or with a
# high share of symbols (dot-leader pages, tables, code).  Measured on the 189,353-chunk
# drive index (2026-12-30): 34,075 chunks are >= 1,280 chars and 814 have symbol density
# >= 0.45 (about 18 % pre-checked instead of all 189k).  Anything else that still exceeds
# 512 tokens is rejected by the server with HTTP 400 and is split then (bisect fallback).
GUARD_CHARS = 1280
GUARD_DENSITY = 0.45

CHECKPOINT_EVERY = 5000
PAGE_SIZE = 4000
EMBED_BATCH = 32
_CRC_BLOCK = 8 * 1024 * 1024

SIDECAR_NAME = "docs-vectors.bin"
DEFAULT_EMBED_MODEL = "bge-base-en-v1.5-f16.gguf"
EMBED_MODEL_SHA256 = "88360fdf8521af0ac08d43818bd272da679ab97c685d9b273c48efd01a4187c2"
EMBED_QUERY_PREFIX = "Represent this sentence for searching relevant passages: "

_HEADER_STRUCT = struct.Struct("<8sIIIIQI4x64sQ")
_FOOTER_STRUCT = struct.Struct("<I8s")

log = logging.getLogger("vectors")


class SidecarError(RuntimeError):
    """The vector sidecar is missing, malformed or unreadable."""


class EmbedError(RuntimeError):
    """The embedding server failed or returned an unusable response."""


class EmbedOverflow(RuntimeError):
    """The embedding server rejected an input as too long (HTTP 400/413)."""


class EmbedUnavailable(RuntimeError):
    """Query-time embedding is not available (no server, model or pinned hash)."""


# --------------------------------------------------------------------------- #
# numpy loading (vendored for 3.15 only) and paths
# --------------------------------------------------------------------------- #


def py315_vendor_dir() -> Path:
    """Folder holding the cp315 numpy wheel contents (vendor/py315)."""
    return docsindex.vendor_dir() / "py315"


_NUMPY = None
_NUMPY_TRIED = False


def load_numpy():
    """Import numpy; on Python 3.15 use the vendored copy in vendor/py315.

    cp315 wheels are not abi3, so the folder is only added to sys.path when the
    running interpreter is 3.15 (host 3.14 uses its own numpy).
    """
    global _NUMPY, _NUMPY_TRIED
    if _NUMPY_TRIED:
        return _NUMPY
    _NUMPY_TRIED = True
    if sys.version_info[:2] == (3, 15):
        folder = py315_vendor_dir()
        if folder.is_dir():
            text = str(folder)
            if text not in sys.path:
                sys.path.insert(0, text)
    try:
        import numpy  # type: ignore
        _NUMPY = numpy
    except Exception:
        _NUMPY = None
        log.warning("numpy is not available; vector search will fall back to lexical")
    return _NUMPY


def default_vectors_path(index_path=None) -> Path:
    base = Path(index_path) if index_path else docsindex.DEFAULT_INDEX_PATH
    return base.with_name(SIDECAR_NAME)


def find_embed_server(drive_root=None, llama_dir=None, gpu=False):
    """llama-server.exe for embeddings.

    Query-time embedding always asks for the CPU build (gpu=False, the default): it
    starts in ~0.5-1.0 s and never competes with Gemma for GPU memory.  Bulk --embed
    passes gpu=True to prefer AI/llama.cpp/cuda.
    """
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


def find_embed_model(drive_root=None, model=None):
    root = docsindex.resolve_drive_root(drive_root)
    if model:
        candidate = Path(model)
        if candidate.is_file():
            return candidate
        candidate = root / "AI" / "models" / model
        if candidate.is_file():
            return candidate
    candidate = root / "AI" / "models" / DEFAULT_EMBED_MODEL
    return candidate if candidate.is_file() else None


def file_sha256(path) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def normalise_model_sha(value) -> str:
    return str(value or "").strip().lower()


def query_text(query) -> str:
    return EMBED_QUERY_PREFIX + str(query or "").strip()


# --------------------------------------------------------------------------- #
# Text, content hash and the token-overflow guard
# --------------------------------------------------------------------------- #


def embed_text(heading, body) -> str:
    heading = heading or ""
    body = body or ""
    return (heading + "\n" + body) if heading else body


def content_hash(text) -> int:
    digest = hashlib.sha256((text or "").encode("utf-8")).digest()
    return int.from_bytes(digest[:8], "little")


def symbol_density(text) -> float:
    if not text:
        return 0.0
    symbols = sum(1 for ch in text if not ch.isalnum() and not ch.isspace())
    return symbols / len(text)


def needs_token_check(text) -> bool:
    return len(text) >= GUARD_CHARS or symbol_density(text) >= GUARD_DENSITY


def _normalise(vector):
    norm = math.sqrt(sum(x * x for x in vector))
    if norm <= 0.0:
        return [float(x) for x in vector]
    return [x / norm for x in vector]


def mean_pool(vectors):
    if not vectors:
        return None
    dim = len(vectors[0])
    total = [0.0] * dim
    for vector in vectors:
        for i, value in enumerate(vector):
            total[i] += value
    return _normalise([value / len(vectors) for value in total])


def halve_text(text):
    """Split at the middle, preferring a newline then a space/tab boundary."""
    text = (text or "").strip()
    if len(text) < 2:
        return [text] if text else []
    middle = len(text) // 2
    cut = text.rfind("\n", 1, middle + 1)
    if cut <= 0:
        cut = max(text.rfind(" ", 1, middle + 1), text.rfind("\t", 1, middle + 1))
    if cut <= 0:
        cut = middle
    pieces = [text[:cut].strip(), text[cut:].strip()]
    return [piece for piece in pieces if piece]


def split_windows(text, token_count, max_tokens=MAX_TOKENS):
    """Split text into windows that each tokenise to <= max_tokens."""
    remaining = (text or "").strip()
    windows = []
    while remaining:
        if token_count(remaining) <= max_tokens:
            windows.append(remaining)
            break
        low, high, best = 1, len(remaining), 1
        while low <= high:
            middle = (low + high) // 2
            if token_count(remaining[:middle]) <= max_tokens:
                best = middle
                low = middle + 1
            else:
                high = middle - 1
        window = remaining[:best]
        boundary = max(window.rfind("\n"), window.rfind(" "), window.rfind("\t"))
        cut = boundary if boundary >= max(1, best // 2) else best
        piece = remaining[:cut].strip()
        if piece:
            windows.append(piece)
        remaining = remaining[cut:].strip()
    return windows


def _embed_pieces(pieces, embed_fn, depth=0):
    vectors = []
    for piece in pieces:
        try:
            vectors.append(embed_fn([piece])[0])
        except EmbedOverflow:
            if depth >= 12:
                raise
            halves = halve_text(piece)
            if len(halves) < 2:
                raise
            vectors.extend(_embed_pieces(halves, embed_fn, depth + 1))
    return vectors


def _embed_batch(texts, embed_fn):
    """Embed a list of texts; on HTTP-400 overflow bisect down to single inputs.

    A single text that still overflows is split at newline/word boundaries, its
    windows embedded and mean-pooled into one unit vector.
    """
    try:
        vectors = embed_fn(texts)
        if len(vectors) != len(texts):
            raise EmbedError("embedding server returned %d vectors for %d inputs" % (
                len(vectors), len(texts)))
        return vectors
    except EmbedOverflow:
        if len(texts) == 1:
            vector, _windows = embed_with_guard(texts[0], embed_fn, token_count_fn=None)
            return [vector]
        middle = max(1, len(texts) // 2)
        return _embed_batch(texts[:middle], embed_fn) + _embed_batch(texts[middle:], embed_fn)


def embed_with_guard(text, embed_fn, token_count_fn=None, max_tokens=MAX_TOKENS):
    """Embed one text; return (unit_vector, windows).

    ``windows`` is 1 when the text fitted.  When a risky chunk is over the token limit
    (pre-checked through ``token_count_fn``) or the server rejects it with HTTP 400
    (``EmbedOverflow``), the text is split at newline/word boundaries, every window is
    embedded and the vectors are mean-pooled and L2-normalized into one vector.
    """
    text = (text or "").strip()
    if not text:
        return None, 0
    if token_count_fn is not None and needs_token_check(text):
        try:
            over = token_count_fn(text) > max_tokens
        except EmbedOverflow:
            over = False
        if over:
            windows = split_windows(text, token_count_fn, max_tokens)
            try:
                vectors = embed_fn(windows)
                if len(vectors) != len(windows):
                    raise EmbedError("embedding server returned %d vectors for %d windows" % (
                        len(vectors), len(windows)))
            except EmbedOverflow:
                vectors = _embed_pieces(windows, embed_fn)
            return mean_pool(vectors), len(windows)
    try:
        return _normalise(embed_fn([text])[0]), 1
    except EmbedOverflow:
        pass
    pieces = halve_text(text)
    if len(pieces) < 2:
        raise EmbedOverflow("cannot split a single-character input")
    vectors = _embed_pieces(pieces, embed_fn)
    return mean_pool(vectors), len(vectors)


# --------------------------------------------------------------------------- #
# Sidecar header / read / write
# --------------------------------------------------------------------------- #


@dataclass
class SidecarHeader:
    format_version: int
    dim: int
    dtype: int
    count: int
    hash_kind: int
    model_sha256: str


@dataclass
class Sidecar:
    path: Path
    model_sha256: str
    dim: int
    dtype: int
    count: int
    hash_kind: int
    chunk_ids: object        # numpy int64 [count]
    content_hashes: object   # numpy uint64 [count]
    matrix: object           # numpy float16 [count, dim]
    size: int = 0
    mtime_ns: int = 0


def _model_bytes(model_sha256) -> bytes:
    raw = normalise_model_sha(model_sha256).encode("ascii", "ignore")[:64]
    return raw.ljust(64, b"\x00")


def _unpack_header(raw: bytes) -> SidecarHeader:
    if len(raw) != HEADER_BYTES:
        raise SidecarError("short header (%d bytes)" % len(raw))
    magic, version, dim, dtype, header_bytes, count, hash_kind, model_bytes, _reserved = _HEADER_STRUCT.unpack(raw)
    if magic != MAGIC:
        raise SidecarError("bad magic %r" % (magic,))
    if version != FORMAT_VERSION:
        raise SidecarError("unsupported format version %d" % version)
    if dim != DIM:
        raise SidecarError("unsupported dim %d" % dim)
    if dtype != DTYPE_F16:
        raise SidecarError("unsupported dtype %d" % dtype)
    if header_bytes != HEADER_BYTES:
        raise SidecarError("bad header_bytes %d" % header_bytes)
    if hash_kind != HASH_KIND_SHA256_8:
        raise SidecarError("unsupported hash_kind %d" % hash_kind)
    model = model_bytes.split(b"\x00", 1)[0].decode("ascii", "replace")
    return SidecarHeader(version, dim, dtype, int(count), hash_kind, model)


def _expected_size(count, dim=DIM) -> int:
    return HEADER_BYTES + count * 16 + count * dim * 2 + FOOTER_BYTES


def write_sidecar(path, chunk_ids, content_hashes, matrix, model_sha256):
    """Atomically write the sidecar; ``matrix`` is (count, 768) float16 or float32."""
    np = load_numpy()
    if np is None:
        raise SidecarError("numpy is not available")
    path = Path(path)
    matrix = np.ascontiguousarray(matrix, dtype=np.float16)
    if matrix.ndim != 2 or matrix.shape[1] != DIM:
        raise SidecarError("matrix must have shape (count, %d)" % DIM)
    count = int(matrix.shape[0])
    ids = np.ascontiguousarray(chunk_ids, dtype="<i8")
    hashes = np.ascontiguousarray(content_hashes, dtype="<u8")
    if ids.shape != (count,) or hashes.shape != (count,):
        raise SidecarError("key arrays do not match the matrix row count")
    header = _HEADER_STRUCT.pack(MAGIC, FORMAT_VERSION, DIM, DTYPE_F16, HEADER_BYTES, count,
                                 HASH_KIND_SHA256_8, _model_bytes(model_sha256), 0)
    crc = zlib.crc32(header)
    tmp = path.with_name(path.name + ".tmp")
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with open(tmp, "wb") as handle:
            handle.write(header)
            for array in (ids, hashes, matrix):
                if array.nbytes:
                    view = memoryview(array).cast("B")
                    for start in range(0, len(view), _CRC_BLOCK):
                        piece = view[start:start + _CRC_BLOCK]
                        crc = zlib.crc32(piece, crc)
                        handle.write(piece)
            handle.write(_FOOTER_STRUCT.pack(crc & 0xFFFFFFFF, END_MAGIC))
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(tmp, path)
    except Exception:
        try:
            tmp.unlink()
        except OSError:
            pass
        raise
    return path


def read_sidecar(path):
    """Read and validate a sidecar into RAM (handle closed). None when the file is absent."""
    path = Path(path)
    if not path.is_file():
        return None
    np = load_numpy()
    if np is None:
        raise SidecarError("numpy is not available")
    stat = path.stat()
    size = stat.st_size
    if size < HEADER_BYTES + FOOTER_BYTES:
        raise SidecarError("file too small (%d bytes)" % size)
    with open(path, "rb") as handle:
        header_bytes = handle.read(HEADER_BYTES)
        header = _unpack_header(header_bytes)
        expected = _expected_size(header.count, header.dim)
        if size != expected:
            raise SidecarError("size %d does not match header count %d (expected %d)" % (
                size, header.count, expected))
        data = handle.read()
    if len(data) != size - HEADER_BYTES:
        raise SidecarError("short read (%d of %d bytes)" % (len(data), size - HEADER_BYTES))
    _crc, end_magic = _FOOTER_STRUCT.unpack(data[-FOOTER_BYTES:])
    if end_magic != END_MAGIC:
        raise SidecarError("bad end magic")
    stored_crc = struct.unpack("<I", data[-FOOTER_BYTES:-8])[0]
    computed = zlib.crc32(header_bytes)
    computed = zlib.crc32(memoryview(data)[:-FOOTER_BYTES], computed) & 0xFFFFFFFF
    if computed != stored_crc:
        raise SidecarError("crc32 mismatch (stored %08x, computed %08x)" % (stored_crc, computed))
    count = header.count
    if count:
        ids = np.frombuffer(data, dtype="<i8", count=count, offset=0).astype(np.int64)
        hashes = np.frombuffer(data, dtype="<u8", count=count, offset=count * 8).astype(np.uint64)
        matrix = np.frombuffer(data, dtype="<f2", count=count * header.dim,
                               offset=count * 16).reshape(count, header.dim)
    else:
        ids = np.zeros(0, dtype=np.int64)
        hashes = np.zeros(0, dtype=np.uint64)
        matrix = np.zeros((0, header.dim), dtype=np.float16)
    return Sidecar(path=path, model_sha256=header.model_sha256, dim=header.dim,
                   dtype=header.dtype, count=count, hash_kind=header.hash_kind,
                   chunk_ids=ids, content_hashes=hashes, matrix=matrix,
                   size=size, mtime_ns=stat.st_mtime_ns)


def sidecar_header(path):
    """Header summary without loading the matrix (for --stats)."""
    path = Path(path)
    if not path.is_file():
        return None
    with open(path, "rb") as handle:
        raw = handle.read(HEADER_BYTES)
    header = _unpack_header(raw)
    stat = path.stat()
    return {"count": header.count, "dim": header.dim, "dtype": "float16" if header.dtype == DTYPE_F16 else str(header.dtype),
            "format_version": header.format_version, "hash_kind": header.hash_kind,
            "model_sha256": header.model_sha256, "bytes": stat.st_size, "mtime_ns": stat.st_mtime_ns}


# --------------------------------------------------------------------------- #
# Query-time cache (reload when the file changes)
# --------------------------------------------------------------------------- #

_SIDECAR_CACHE = {}
_SIDECAR_CACHE_LOCK = threading.Lock()


def clear_sidecar_cache():
    with _SIDECAR_CACHE_LOCK:
        _SIDECAR_CACHE.clear()


def load_sidecar(vectors_path=None, index_path=None, model_sha256=None):
    """Return (Sidecar or None, reason).  Cached by (size, mtime_ns); file closed."""
    if load_numpy() is None:
        return None, "numpy is not available"
    path = Path(vectors_path) if vectors_path else default_vectors_path(index_path)
    try:
        stat = path.stat()
    except OSError:
        return None, "vector sidecar not found: %s" % path.name
    stamp = (stat.st_size, stat.st_mtime_ns)
    key = str(path)
    with _SIDECAR_CACHE_LOCK:
        cached = _SIDECAR_CACHE.get(key)
    if cached and cached[0] == stamp:
        sidecar = cached[1]
    else:
        try:
            sidecar = read_sidecar(path)
        except SidecarError as exc:
            return None, "vector sidecar unreadable: %s" % exc
        if sidecar is None:
            return None, "vector sidecar not found: %s" % path.name
        with _SIDECAR_CACHE_LOCK:
            _SIDECAR_CACHE[key] = (stamp, sidecar)
    if model_sha256:
        wanted = normalise_model_sha(model_sha256)
        if normalise_model_sha(sidecar.model_sha256) != wanted:
            return None, "vector sidecar was built with model %s (expected %s)" % (
                sidecar.model_sha256[:12] or "-", wanted[:12])
    return sidecar, "ok"


def vector_search(query_vector, sidecar, limit=50):
    """Top-`limit` (chunk_id, cosine_score) pairs by dot product over normalized rows."""
    np = load_numpy()
    if np is None or sidecar is None or sidecar.count <= 0:
        return []
    query = np.asarray(query_vector, dtype=np.float32)
    norm = float(np.linalg.norm(query))
    if norm > 0:
        query = query / norm
    scores = np.empty(sidecar.count, dtype=np.float32)
    block = 20000
    for start in range(0, sidecar.count, block):
        end = min(sidecar.count, start + block)
        scores[start:end] = sidecar.matrix[start:end].astype(np.float32) @ query
    k = max(1, min(int(limit), sidecar.count))
    top = np.argpartition(-scores, k - 1)[:k]
    order = top[np.argsort(-scores[top])]
    return [(int(sidecar.chunk_ids[i]), float(scores[i])) for i in order]


# --------------------------------------------------------------------------- #
# Embedding server client (loopback llama-server.exe --embeddings)
# --------------------------------------------------------------------------- #


def _free_port(host="127.0.0.1"):
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.bind((host, 0))
        return sock.getsockname()[1]


class EmbedServer:
    """A llama-server.exe --embeddings process on a free loopback port."""

    def __init__(self, server_path, model_path, port=0, gpu=False, extra_flags=(),
                 startup_timeout=180.0, alias="bge"):
        self.server_path = Path(server_path) if server_path else None
        self.model_path = Path(model_path) if model_path else None
        self.port = int(port or 0)
        self.gpu = bool(gpu)
        self.extra_flags = [str(flag) for flag in (extra_flags or ())]
        self.startup_timeout = float(startup_timeout)
        self.alias = alias
        self.process = None

    def start(self):
        if self.server_path is None or not self.server_path.is_file():
            raise EmbedError("embedding server not found: %s" % self.server_path)
        if self.model_path is None or not self.model_path.is_file():
            raise EmbedError("embedding model not found: %s" % self.model_path)
        if not self.port:
            self.port = _free_port()
        command = [
            str(self.server_path), "-m", str(self.model_path), "--embeddings",
            "--pooling", "cls", "--embd-normalize", "2",
            "--host", "127.0.0.1", "--port", str(self.port), "--alias", self.alias,
            "-b", "2048", "-ub", "512", "--log-disable",
        ]
        if self.gpu:
            command += ["-ngl", "99"]
        command += self.extra_flags
        self.process = subprocess.Popen(
            command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            creationflags=docsindex._windows_hidden_flags())
        deadline = time.monotonic() + self.startup_timeout
        while time.monotonic() < deadline:
            if self.process.poll() is not None:
                code = self.process.returncode
                self.stop()
                raise EmbedError("embedding server exited early with code %s" % code)
            try:
                with urllib.request.urlopen("http://127.0.0.1:%d/health" % self.port, timeout=1.5) as response:
                    if response.status == 200:
                        return self
            except Exception:
                pass
            time.sleep(0.2)
        self.stop()
        raise EmbedError("embedding server did not become healthy within %d s" % int(self.startup_timeout))

    def stop(self):
        proc = self.process
        self.process = None
        if proc is None:
            return
        try:
            proc.terminate()
            proc.wait(timeout=10)
        except Exception:
            try:
                proc.kill()
            except Exception:
                pass

    def __enter__(self):
        return self.start()

    def __exit__(self, *exc):
        self.stop()
        return False

    def _post(self, path, payload, timeout=300):
        data = json.dumps(payload).encode("utf-8")
        request = urllib.request.Request(
            "http://127.0.0.1:%d%s" % (self.port, path), data=data,
            headers={"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request, timeout=float(timeout)) as response:
                return json.loads(response.read().decode("utf-8", "replace"))
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", "replace")[:300]
            if exc.code in (400, 413):
                raise EmbedOverflow(body) from None
            raise EmbedError("HTTP %d from %s: %s" % (exc.code, path, body)) from None
        except EmbedOverflow:
            raise
        except Exception as exc:
            raise EmbedError("embedding server request failed: %s" % exc) from None

    def embed(self, texts):
        texts = [str(text) for text in texts]
        if not texts:
            return []
        data = self._post("/v1/embeddings", {"input": texts, "model": self.alias})
        rows = sorted(data.get("data") or [], key=lambda row: row.get("index", 0))
        vectors = [row.get("embedding") for row in rows]
        if len(vectors) != len(texts) or any(not vector for vector in vectors):
            raise EmbedError("embedding server returned %d vectors for %d inputs" % (len(vectors), len(texts)))
        return vectors

    def token_count(self, text):
        data = self._post("/tokenize", {"content": str(text)})
        tokens = data.get("tokens")
        if tokens is None:
            raise EmbedError("tokenize response has no tokens")
        return len(tokens)

    def running(self):
        return self.process is not None and self.process.poll() is None


# --------------------------------------------------------------------------- #
# Shared query-time embedding server (CPU build, started lazily, reaped on exit)
# --------------------------------------------------------------------------- #

_MODEL_HASH_CACHE = {}
_SHARED_EMBED = {"server": None, "key": None}
_SHARED_EMBED_LOCK = threading.Lock()
_ATEXIT_REGISTERED = False


def _pinned_model_sha(model_path) -> str:
    key = str(Path(model_path).resolve())
    cached = _MODEL_HASH_CACHE.get(key)
    if cached is None:
        cached = file_sha256(model_path)
        _MODEL_HASH_CACHE[key] = cached
    return cached


def start_shared_embed_server(drive_root=None, server_path=None, model_path=None,
                              startup_timeout=60.0):
    """Return the shared CPU embed server, starting it on first use.

    Query-time embedding always uses the CPU llama-server.exe build.  Raises
    EmbedUnavailable with a short reason when the server/model is missing or the model
    file does not match the pinned bge-base-en-v1.5 hash.
    """
    global _ATEXIT_REGISTERED
    server = Path(server_path) if server_path else find_embed_server(drive_root)
    if server is None or not server.is_file():
        raise EmbedUnavailable("embedding server not found (AI/llama.cpp/cpu/llama-server.exe)")
    model = Path(model_path) if model_path else find_embed_model(drive_root)
    if model is None or not model.is_file():
        raise EmbedUnavailable("embedding model not found (AI/models/%s)" % DEFAULT_EMBED_MODEL)
    try:
        actual = _pinned_model_sha(model)
    except OSError as exc:
        raise EmbedUnavailable("cannot hash embedding model: %s" % exc)
    if actual != EMBED_MODEL_SHA256:
        raise EmbedUnavailable("embedding model sha256 %s does not match the pinned bge-base-en-v1.5"
                               % actual[:12])
    key = (str(server.resolve()), str(model.resolve()))
    with _SHARED_EMBED_LOCK:
        shared = _SHARED_EMBED["server"]
        if shared is not None and _SHARED_EMBED["key"] == key and shared.running():
            return shared
        if shared is not None:
            shared.stop()
            _SHARED_EMBED["server"] = None
            _SHARED_EMBED["key"] = None
        embed_server = EmbedServer(server, model, gpu=False, startup_timeout=startup_timeout)
        embed_server.start()
        _SHARED_EMBED["server"] = embed_server
        _SHARED_EMBED["key"] = key
        if not _ATEXIT_REGISTERED:
            import atexit
            atexit.register(stop_shared_embed_server)
            _ATEXIT_REGISTERED = True
        return embed_server


def stop_shared_embed_server():
    """Stop the shared query-time embed server if this process started one."""
    with _SHARED_EMBED_LOCK:
        shared = _SHARED_EMBED["server"]
        _SHARED_EMBED["server"] = None
        _SHARED_EMBED["key"] = None
    if shared is not None:
        shared.stop()


def embed_prefixed_vector(text, drive_root=None, server_path=None, model_path=None):
    """Embed one already-prefixed query text with the shared CPU server."""
    server = start_shared_embed_server(drive_root=drive_root, server_path=server_path,
                                       model_path=model_path)
    vector = server.embed([str(text)])[0]
    return _normalise(vector)


def embed_query_vector(query, drive_root=None, server_path=None, model_path=None):
    """Embed one query with the BGE query prefix and return a unit vector."""
    return embed_prefixed_vector(query_text(query), drive_root=drive_root,
                                 server_path=server_path, model_path=model_path)


# --------------------------------------------------------------------------- #
# Incremental embed / prune
# --------------------------------------------------------------------------- #


def embed_index(index_path=None, vectors_path=None, embed_fn=None, token_count_fn=None,
                model_sha256=EMBED_MODEL_SHA256, checkpoint_every=CHECKPOINT_EVERY,
                limit=None, progress=None):
    """Bring the sidecar in line with the chunk table.

    Reuses rows whose (chunk_id, content_hash) still match, embeds missing or changed
    chunks, drops rows whose chunk is gone, and rewrites the sidecar atomically every
    ``checkpoint_every`` newly embedded chunks so an interrupted run resumes.
    """
    np = load_numpy()
    if np is None:
        raise SidecarError("numpy is not available")
    if embed_fn is None:
        raise ValueError("embed_fn is required")
    index_path = Path(index_path) if index_path else docsindex.DEFAULT_INDEX_PATH
    vectors_path = Path(vectors_path) if vectors_path else default_vectors_path(index_path)
    model_sha = normalise_model_sha(model_sha256)
    started = time.monotonic()
    stats = {
        "total_chunks": 0, "embedded": 0, "reembedded": 0, "reused": 0, "pruned": 0,
        "failed_chunks": 0, "split_chunks": 0, "windows": 0, "checkpoints": 0,
        "vectors": 0, "model_sha256": model_sha, "seconds": 0.0,
    }

    existing = None
    if vectors_path.is_file():
        try:
            existing = read_sidecar(vectors_path)
        except SidecarError:
            existing = None
        if existing is not None and normalise_model_sha(existing.model_sha256) != model_sha:
            existing = None
    if existing is not None and existing.count:
        old_ids = existing.chunk_ids
        old_hashes = existing.content_hashes
        old_matrix = existing.matrix
    else:
        old_ids = np.zeros(0, dtype=np.int64)
        old_hashes = np.zeros(0, dtype=np.uint64)
        old_matrix = np.zeros((0, DIM), dtype=np.float16)
    old_count = int(len(old_ids))
    old_index = {int(chunk_id): i for i, chunk_id in enumerate(old_ids)}
    reused_mask = np.zeros(old_count, dtype=bool)
    seen_mask = np.zeros(old_count, dtype=bool)
    replaced_old = 0

    new_ids = []
    new_hashes = []
    new_vectors = []
    last_checkpoint = 0

    def record(chunk_id, digest, vector, existed):
        nonlocal replaced_old
        new_ids.append(int(chunk_id))
        new_hashes.append(int(digest))
        new_vectors.append(np.asarray(vector, dtype=np.float16))
        if existed:
            stats["reembedded"] += 1
            replaced_old += 1
        else:
            stats["embedded"] += 1

    def build_arrays(keep_all_unseen=False):
        keep = reused_mask | ~seen_mask if keep_all_unseen else reused_mask
        kept_ids = old_ids[keep]
        kept_hashes = old_hashes[keep]
        kept_matrix = old_matrix[keep]
        if new_ids:
            ids = np.concatenate([kept_ids, np.asarray(new_ids, dtype=np.int64)])
            hashes = np.concatenate([kept_hashes, np.asarray(new_hashes, dtype=np.uint64)])
            matrix = np.concatenate([kept_matrix, np.asarray(new_vectors, dtype=np.float16)], axis=0)
        else:
            ids, hashes, matrix = kept_ids, kept_hashes, kept_matrix
        if len(ids) > 1:
            order = np.argsort(ids, kind="stable")
            if not np.array_equal(order, np.arange(len(ids))):
                ids = ids[order]
                hashes = hashes[order]
                matrix = matrix[order]
        return ids, hashes, matrix

    def checkpoint(keep_all_unseen=True):
        nonlocal last_checkpoint
        ids, hashes, matrix = build_arrays(keep_all_unseen=keep_all_unseen)
        write_sidecar(vectors_path, ids, hashes, matrix, model_sha)
        stats["checkpoints"] += 1
        stats["vectors"] = int(len(ids))
        last_checkpoint = len(new_ids)
        if progress:
            progress("checkpoint: %d vectors written to %s" % (len(ids), vectors_path.name))

    def embed_pending(batch):
        # Pre-check only risky chunks with /tokenize; the rest go straight into the
        # batched request (an unexpected over-limit input is rejected with HTTP 400
        # and _embed_batch bisects the batch, splits the offending text).
        plans = []
        for chunk_id, digest, text, existed in batch:
            texts = None
            if token_count_fn is not None and needs_token_check(text):
                try:
                    tokens = token_count_fn(text)
                except (EmbedOverflow, EmbedError):
                    tokens = None
                if tokens is not None and tokens > MAX_TOKENS:
                    try:
                        windows = split_windows(text, token_count_fn, MAX_TOKENS)
                    except (EmbedOverflow, EmbedError):
                        windows = None
                    if windows:
                        stats["split_chunks"] += 1
                        stats["windows"] += len(windows)
                        texts = windows
            if texts is None:
                texts = [text]
            plans.append((chunk_id, digest, existed, texts))

        flat = []
        for plan_index, (_chunk_id, _digest, _existed, texts) in enumerate(plans):
            for text in texts:
                flat.append((plan_index, text))
        vectors_by_plan = {}
        failed_plans = set()
        for start in range(0, len(flat), EMBED_BATCH):
            piece = flat[start:start + EMBED_BATCH]
            try:
                embedded = _embed_batch([text for _plan, text in piece], embed_fn)
            except (EmbedOverflow, EmbedError) as exc:
                for plan_index, _text in piece:
                    failed_plans.add(plan_index)
                if progress:
                    progress("batch failed: %s" % exc)
                continue
            for (plan_index, _text), vector in zip(piece, embedded):
                if plan_index in failed_plans:
                    continue
                vectors_by_plan.setdefault(plan_index, []).append(vector)

        for plan_index, (chunk_id, digest, existed, texts) in enumerate(plans):
            vectors = vectors_by_plan.get(plan_index) or []
            if plan_index in failed_plans or len(vectors) != len(texts):
                stats["failed_chunks"] += 1
                if progress:
                    progress("chunk %d failed (%d of %d windows embedded)" % (
                        chunk_id, len(vectors), len(texts)))
                continue
            vector = _normalise(vectors[0]) if len(vectors) == 1 else mean_pool(vectors)
            record(chunk_id, digest, vector, existed)

    connection = docsindex.connect(index_path)
    try:
        last_id = -1
        pending = []
        stop = False
        while not stop:
            page = connection.execute(
                "SELECT c.chunk_id, c.heading, c.body FROM chunks c "
                "JOIN documents d ON d.doc_id = c.doc_id "
                "WHERE d.status = 'ok' AND c.chunk_id > ? ORDER BY c.chunk_id LIMIT ?",
                (last_id, PAGE_SIZE),
            ).fetchall()
            if not page:
                break
            for chunk_id, heading, body in page:
                last_id = int(chunk_id)
                stats["total_chunks"] += 1
                text = embed_text(heading, body)
                digest = content_hash(text)
                position = old_index.get(last_id)
                if position is not None:
                    seen_mask[position] = True
                    if int(old_hashes[position]) == digest:
                        reused_mask[position] = True
                        stats["reused"] += 1
                        continue
                pending.append((last_id, digest, text, position is not None))
                if len(pending) >= EMBED_BATCH:
                    embed_pending(pending)
                    pending = []
                    if limit and (stats["embedded"] + stats["reembedded"]) >= int(limit):
                        stop = True
                        break
                    if checkpoint_every and (len(new_ids) - last_checkpoint) >= int(checkpoint_every):
                        checkpoint()
            if pending and not stop:
                embed_pending(pending)
                pending = []
            if not stop and checkpoint_every and (len(new_ids) - last_checkpoint) >= int(checkpoint_every):
                checkpoint()
        if pending:
            embed_pending(pending)
    finally:
        connection.close()

    completed = not stop
    if not completed:
        # partial run (--limit): keep every unseen old row so a resume does not lose work
        if bool(new_ids) or existing is None or not vectors_path.is_file():
            checkpoint(keep_all_unseen=True)
        else:
            stats["vectors"] = old_count
        stats["pruned"] = 0
    else:
        stale = old_count - int(reused_mask.sum()) - replaced_old
        if bool(new_ids) or existing is None or not vectors_path.is_file() or stale > 0:
            checkpoint(keep_all_unseen=False)
        else:
            stats["vectors"] = old_count
        stats["pruned"] = max(0, stale)
    stats["seconds"] = round(time.monotonic() - started, 2)
    return stats


def embed_with_server(index_path=None, vectors_path=None, server_path=None, model_path=None,
                      model_sha256=EMBED_MODEL_SHA256, gpu=False, extra_flags=(),
                      checkpoint_every=CHECKPOINT_EVERY, limit=None, progress=None,
                      drive_root=None):
    """Start a llama-server --embeddings, embed the index incrementally, and stop it.

    Bulk embedding may use the CUDA build (gpu=True); query-time embedding always uses
    the CPU build (embed_query_vector).  The model file is hashed once and checked
    against the pinned bge-base-en-v1.5 hash before anything is written.
    """
    server_path = Path(server_path) if server_path else find_embed_server(drive_root, gpu=gpu)
    model_path = Path(model_path) if model_path else find_embed_model(drive_root)
    if model_path is None or not Path(model_path).is_file():
        raise EmbedError("embedding model not found (AI/models/%s)" % DEFAULT_EMBED_MODEL)
    actual = _pinned_model_sha(model_path)
    if actual != normalise_model_sha(model_sha256):
        raise EmbedError("embedding model sha256 %s does not match %s" % (actual[:12], model_sha256[:12]))
    with EmbedServer(server_path, model_path, gpu=gpu, extra_flags=extra_flags) as server:
        return embed_index(index_path=index_path, vectors_path=vectors_path,
                           embed_fn=server.embed, token_count_fn=server.token_count,
                           model_sha256=model_sha256, checkpoint_every=checkpoint_every,
                           limit=limit, progress=progress)
