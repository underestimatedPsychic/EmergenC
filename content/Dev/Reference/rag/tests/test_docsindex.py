#!/usr/bin/env python3
"""Unit tests for the Survival on a Stick offline docs index (docsindex.py) and ask_docs citation check.

Run from the repo root (host Python 3.14) or with the drive's portable 3.15.3:

    python -m unittest discover -s content/Dev/Reference/rag/tests -v

Fixtures are built in code (EPUB zip, PalmDOC MOBI, text PDF, image-only 0-text PDF,
tiny ZIM written with libzim.writer) so the suite needs no drive and no network.
The dependency tests FAIL (never skip) when the vendored libzim / pypdf wheels are
missing; set SURVIVALONASTICK_VENDOR_DIR to a scratch vendor folder to point them elsewhere.
"""

from __future__ import annotations

import hashlib
import io
import math
import os
import random
import shutil
import sqlite3
import struct
import sys
import tempfile
import unittest
import zipfile
from contextlib import redirect_stdout
from pathlib import Path

RAG_DIR = Path(__file__).resolve().parent.parent
if str(RAG_DIR) not in sys.path:
    sys.path.insert(0, str(RAG_DIR))
if "SURVIVALONASTICK_VENDOR_DIR" not in os.environ:
    os.environ["SURVIVALONASTICK_VENDOR_DIR"] = str(RAG_DIR / "vendor")

import docsindex  # noqa: E402
import benchmark  # noqa: E402
import vectors  # noqa: E402


# --------------------------------------------------------------------------- #
# Fixture builders (all in code, no external files)
# --------------------------------------------------------------------------- #


def _pdf_bytes(objects):
    out = bytearray(b"%PDF-1.4\n")
    offsets = []
    for number, body in enumerate(objects, start=1):
        offsets.append(len(out))
        out += ("%d 0 obj\n" % number).encode() + body + b"\nendobj\n"
    xref = len(out)
    out += ("xref\n0 %d\n" % (len(objects) + 1)).encode()
    out += b"0000000000 65535 f \n"
    for offset in offsets:
        out += ("%010d 00000 n \n" % offset).encode()
    out += ("trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n"
            % (len(objects) + 1, xref)).encode()
    return bytes(out)


def text_pdf(text):
    stream = ("BT /F1 14 Tf 72 720 Td (%s) Tj ET" % text).encode()
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] "
        b"/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream",
    ]
    return _pdf_bytes(objects)


def image_only_pdf():
    stream = b"q 1 0 0 1 0 0 cm Q"
    objects = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>",
        b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream",
    ]
    return _pdf_bytes(objects)


def build_epub(path: Path, title, chapters):
    path.parent.mkdir(parents=True, exist_ok=True)
    manifest = []
    spine = []
    for index, _chapter in enumerate(chapters, start=1):
        manifest.append(
            '<item id="chap%d" href="chap%d.xhtml" media-type="application/xhtml+xml"/>'
            % (index, index)
        )
        spine.append('<itemref idref="chap%d"/>' % index)
    opf = (
        '<?xml version="1.0" encoding="utf-8"?>'
        '<package xmlns="http://www.idpf.org/2007/opf" version="2.0">'
        '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
        "<dc:title>%s</dc:title></metadata>"
        "<manifest>%s</manifest><spine>%s</spine></package>"
        % (title, "".join(manifest), "".join(spine))
    )
    container = (
        '<?xml version="1.0"?>'
        '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
        '<rootfiles><rootfile full-path="OEBPS/content.opf" '
        'media-type="application/oebps-package+xml"/></rootfiles></container>'
    )
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("mimetype", "application/epub+zip")
        archive.writestr("META-INF/container.xml", container)
        archive.writestr("OEBPS/content.opf", opf)
        for index, chapter in enumerate(chapters, start=1):
            archive.writestr(
                "OEBPS/chap%d.xhtml" % index,
                "<html><body>%s</body></html>" % chapter,
            )


def build_mobi_bytes(html_text, compression=1, encryption=0, text_len_override=None):
    data = html_text.encode("utf-8")
    record_size = 4096
    text_records = [data[i:i + record_size] for i in range(0, len(data), record_size)] or [b""]
    text_length = len(data) if text_len_override is None else text_len_override
    record0 = struct.pack(
        ">HHIHHHH", compression, 0, text_length, len(text_records), record_size, encryption, 0
    )
    records = [record0] + text_records
    table_end = 78 + 8 * len(records)
    header = bytearray(78)
    header[0:12] = b"Fixture Book"
    header[76:78] = struct.pack(">H", len(records))
    table = b""
    offset = table_end
    for record in records:
        table += struct.pack(">I", offset) + b"\x00\x00\x00\x00"
        offset += len(record)
    return bytes(header) + table + b"".join(records)


def build_zim(path: Path, title, articles, pdfs=None, indexed=True):
    """Write a tiny ZIM with libzim.writer (no network, no external files)."""
    libzim = docsindex.load_libzim()
    if libzim is None:
        raise RuntimeError("libzim is not available in %s" % docsindex.vendor_dir())
    import libzim.writer as writer

    class _Item(writer.Item):
        def __init__(self, item_path, item_title, mimetype, content):
            super().__init__()
            self._path = item_path
            self._title = item_title
            self._mimetype = mimetype
            self._content = content

        def get_path(self):
            return self._path

        def get_title(self):
            return self._title

        def get_mimetype(self):
            return self._mimetype

        def get_contentprovider(self):
            if hasattr(self._content, "get_size"):
                return self._content
            return writer.StringProvider(self._content)

        def get_hints(self):
            return {writer.Hint.FRONT_ARTICLE: self._mimetype == "text/html"}

    path.parent.mkdir(parents=True, exist_ok=True)
    creator = writer.Creator(str(path))
    creator.config_indexing(bool(indexed), "eng").config_compression(writer.Compression.zstd)
    try:
        creator.config_verbose(False)
    except Exception:
        pass
    with redirect_stdout(io.StringIO()):
        with creator:
            creator.set_mainpath("home")
            creator.add_metadata("Title", title)
            creator.add_metadata("Language", "eng")
            creator.add_item(_Item("home", "Home", "text/html",
                                   "<html><body><h1>Home</h1><p>%s</p></body></html>" % title))
            for article_path, article_title in (articles or {}).items():
                creator.add_item(_Item(
                    article_path, article_title, "text/html",
                    "<html><body><h1>%s</h1><p>Solar still water purification guide for the "
                    "field.</p></body></html>" % article_title))
            for pdf_path, payload in (pdfs or {}).items():
                creator.add_item(_Item(pdf_path, pdf_path, "application/pdf",
                                       payload.decode("ascii", "ignore")))
    return path


def fake_vector(text, dim=vectors.DIM):
    """Deterministic unit vector for a text (mock embedding for vector-store tests)."""
    rng = random.Random(hashlib.sha256((text or "").encode("utf-8")).digest())
    values = [rng.uniform(-1.0, 1.0) for _ in range(dim)]
    norm = math.sqrt(sum(v * v for v in values)) or 1.0
    return [v / norm for v in values]


# --------------------------------------------------------------------------- #
# Corpus fixture
# --------------------------------------------------------------------------- #


def make_corpus(root: Path):
    """Build a small drive-root-shaped tree for the index tests."""
    (root / "Docs").mkdir(parents=True, exist_ok=True)
    (root / "Docs" / "Water.html").write_text(
        "<html><body><h1>Water Treatment</h1>"
        "<p>The chlorine dose for clear water is two drops per litre. "
        "Boil cloudy water before adding the chlorinez dosage.</p>"
        "</body></html>",
        encoding="utf-8",
    )
    (root / "Docs" / "notes.md").write_text(
        "# Torque\n\nWheel nut torque spec is 120 newton metres for the trailer wheel.\n",
        encoding="utf-8",
    )
    (root / "Docs" / "orchard.md").write_text(
        "# Orchard\n\nThe orchard is irrigated with river water only.\n",
        encoding="utf-8",
    )
    build_epub(
        root / "Docs" / "Books" / "Prepper collection six" / "Sourdough.epub",
        "Sourdough Guide",
        [
            "<h1>Starter</h1><p>Feed the sourdough starter with rye flour once a day.</p>",
            "<h1>Bake</h1><p>Bake at 230 degrees in a covered dutch oven.</p>",
        ],
    )
    (root / "Docs" / "Books" / "Prepper collection 2").mkdir(parents=True, exist_ok=True)
    mobi_html = (
        "<html><body><p>Field dressing a rabbit: make the first cut along the belly.</p>"
        "</body></html>"
    )
    (root / "Docs" / "Books" / "Prepper collection 2" / "Rabbit.mobi").write_bytes(
        build_mobi_bytes(mobi_html, compression=1)
    )
    (root / "FieldOps" / "EMP").mkdir(parents=True, exist_ok=True)
    (root / "FieldOps" / "EMP" / "guidelines.pdf").write_bytes(
        text_pdf("EMP protection guidelines: unplug the antenna feed before a solar storm.")
    )
    (root / "FieldOps" / "EMP" / "scanned.pdf").write_bytes(image_only_pdf())
    build_zim(
        root / "Kiwix" / "indexed.zim",
        "Indexed ZIM",
        {"solar": "Solar still"},
        indexed=True,
    )
    build_zim(
        root / "FieldOps" / "shelf.zim",
        "Shelf ZIM",
        {},
        pdfs={"files/manual.pdf": text_pdf("Embedded manual: preheat the dutch oven lid.")},
        indexed=False,
    )
    return root


# --------------------------------------------------------------------------- #
# Tests
# --------------------------------------------------------------------------- #


class TestDependencies(unittest.TestCase):
    """Fail (never skip) when the vendored wheels cannot be imported."""

    def test_libzim_imports_from_vendor(self):
        libzim = docsindex.load_libzim()
        self.assertIsNotNone(libzim, "libzim must be importable from %s" % docsindex.vendor_dir())

    def test_pypdf_imports_from_vendor(self):
        pypdf = docsindex.load_pypdf()
        self.assertIsNotNone(pypdf, "pypdf must be importable from %s" % docsindex.vendor_dir())

    def test_numpy_imports(self):
        self.assertIsNotNone(
            vectors.load_numpy(),
            "numpy must be importable (host numpy on 3.14, vendor/py315 on 3.15)")


class BaseIndexCase(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.mkdtemp(prefix="docsindex-test-")
        self.root = Path(self.temp) / "drive"
        self.index = Path(self.temp) / "test-index.sqlite"
        make_corpus(self.root)

    def tearDown(self):
        shutil.rmtree(self.temp, ignore_errors=True)

    def update(self, **kwargs):
        kwargs.setdefault("drive_root", self.root)
        kwargs.setdefault("index_path", self.index)
        kwargs.setdefault("timeout", 0.0)
        return docsindex.update_index(**kwargs)


class TestExtractors(unittest.TestCase):
    def test_palmdoc_literals_and_backreference(self):
        self.assertEqual(docsindex.palmdoc_decompress(b"abc"), b"abc")
        self.assertEqual(docsindex.palmdoc_decompress(b"\x02xy"), b"xy")
        self.assertEqual(docsindex.palmdoc_decompress(b"abc\x80\x18"), b"abcabc")
        self.assertEqual(docsindex.palmdoc_decompress(b"\x00\x41"), b"A")
        self.assertEqual(docsindex.palmdoc_decompress(b"\xc1"), b" A")

    def test_mobi_fixture_decodes(self):
        temp = tempfile.mkdtemp(prefix="mobi-")
        try:
            path = Path(temp) / "x.mobi"
            path.write_bytes(build_mobi_bytes("<p>hello world this is a mobi book text.</p>", compression=1))
            result = docsindex.extract_mobi(path)
            self.assertEqual(result.status, "ok")
            self.assertIn("hello world", result.chunks[0][4])
        finally:
            shutil.rmtree(temp, ignore_errors=True)

class TestChunkCap(unittest.TestCase):
    def test_split_oversize_caps_word_and_unbroken_blocks(self):
        cap = docsindex.MAX_CHUNK_CHARS
        spaced = "word " * 2000
        pieces = docsindex.split_oversize(spaced)
        self.assertGreater(len(pieces), 3)
        self.assertTrue(all(len(p) <= cap for p in pieces), [len(p) for p in pieces])
        unbroken = "x" * (cap * 3 + 17)
        pieces = docsindex.split_oversize(unbroken)
        self.assertEqual("".join(pieces), unbroken)
        self.assertTrue(all(len(p) <= cap for p in pieces), [len(p) for p in pieces])

    def test_chunk_document_never_exceeds_cap(self):
        cap = docsindex.MAX_CHUNK_CHARS
        text = ("## Heading\n\n" + ("alpha beta gamma " * 800) + "\n\n"
                + ("noSpace" * 4000) + "\n\n" + "tail line")
        chunks = docsindex.chunk_document(text)
        self.assertTrue(chunks)
        self.assertTrue(all(len(body) <= cap for _heading, body in chunks),
                        [len(body) for _h, body in chunks if len(body) > cap])
        # the unbroken block still produced text rather than being dropped
        joined = " ".join(body for _h, body in chunks)
        self.assertIn("noSpace", joined)

    def test_long_single_line_from_html_is_split(self):
        markup = "<html><body><p>" + ("lorem ipsum dolor sit amet " * 400) + "</p></body></html>"
        text = docsindex.html_to_text(markup)
        chunks = docsindex.chunk_document(text)
        self.assertGreater(len(chunks), 1)
        self.assertTrue(all(len(body) <= docsindex.MAX_CHUNK_CHARS for _h, body in chunks))


class TestExtractorMisc(unittest.TestCase):
    def test_mobi_encrypted_is_an_error(self):
        temp = tempfile.mkdtemp(prefix="mobi-")
        try:
            path = Path(temp) / "encrypted.mobi"
            path.write_bytes(build_mobi_bytes("<p>secret</p>", encryption=1))
            with self.assertRaises(ValueError):
                docsindex.extract_mobi(path)
        finally:
            shutil.rmtree(temp, ignore_errors=True)

    def test_pdf_text_and_empty(self):
        pypdf = docsindex.load_pypdf()
        self.assertIsNotNone(pypdf)
        temp = tempfile.mkdtemp(prefix="pdf-")
        try:
            good = Path(temp) / "good.pdf"
            good.write_bytes(text_pdf("chlorine two drops per litre"))
            result = docsindex.extract_pdf(good)
            self.assertEqual(result.status, "ok")
            self.assertIn("chlorine", result.chunks[0][4])
            self.assertEqual(result.chunks[0][1], 1)  # page number recorded

            empty = Path(temp) / "scan.pdf"
            empty.write_bytes(image_only_pdf())
            result = docsindex.extract_pdf(empty)
            self.assertEqual(result.status, "empty")
            self.assertEqual(result.chunks, [])
        finally:
            shutil.rmtree(temp, ignore_errors=True)


class TestIndexAndSearch(BaseIndexCase):
    def test_first_build_indexes_every_format(self):
        result = self.update()
        self.assertTrue(result.get("rebuilt"))
        connection = docsindex.connect(self.index)
        try:
            kinds = {row[0] for row in connection.execute("SELECT DISTINCT kind FROM documents")}
        finally:
            connection.close()
        self.assertTrue({"html", "md", "epub", "mobi", "pdf", "zim-pdf"} <= kinds, kinds)
        self.assertGreaterEqual(docsindex.stats(self.index)["documents"], 7)

    def test_search_hits_each_source_type(self):
        self.update()
        hits = docsindex.search("chlorine dose clear water", index_path=self.index)
        self.assertTrue(hits)
        self.assertTrue(any(h["path"].endswith("Water.html") for h in hits), hits[:3])
        hits = docsindex.search("sourdough starter rye flour", index_path=self.index)
        self.assertTrue(any(h["kind"] == "epub" for h in hits), hits[:3])
        hits = docsindex.search("rabbit field dressing belly", index_path=self.index)
        self.assertTrue(any(h["kind"] == "mobi" for h in hits), hits[:3])
        hits = docsindex.search("antenna feed solar storm", index_path=self.index)
        self.assertTrue(any(h["kind"] == "pdf" for h in hits), hits[:3])
        hits = docsindex.search("dutch oven lid preheat", index_path=self.index)
        self.assertTrue(any(h["kind"] == "zim-pdf" for h in hits), hits[:3])

    def test_empty_pdf_is_recorded_as_empty_not_error(self):
        self.update()
        connection = docsindex.connect(self.index)
        try:
            row = connection.execute(
                "SELECT status, error FROM documents WHERE rel_path = ?",
                ("FieldOps/EMP/scanned.pdf",),
            ).fetchone()
        finally:
            connection.close()
        self.assertIsNotNone(row)
        self.assertEqual(row[0], "empty")
        self.assertGreaterEqual(docsindex.stats(self.index)["empty"], 1)

    def test_second_run_is_a_noop(self):
        self.update()
        connection = docsindex.connect(self.index)
        try:
            before = connection.execute("SELECT COUNT(*), SUM(length(body)) FROM chunks").fetchone()
        finally:
            connection.close()
        result = self.update()
        self.assertEqual(result["added"], 0)
        self.assertEqual(result["updated"], 0)
        self.assertEqual(result["removed"], 0)
        self.assertGreater(result["unchanged"], 0)
        connection = docsindex.connect(self.index)
        try:
            after = connection.execute("SELECT COUNT(*), SUM(length(body)) FROM chunks").fetchone()
        finally:
            connection.close()
        self.assertEqual(before, after)

    def test_changed_file_replaces_chunks(self):
        self.update()
        path = self.root / "Docs" / "notes.md"
        path.write_text("# Torque\n\nReplacement torque spec is now 90 newton metres.\n", encoding="utf-8")
        stat = path.stat()
        os.utime(path, ns=(stat.st_atime_ns, stat.st_mtime_ns + 2_000_000_000))
        result = self.update()
        self.assertEqual(result["updated"], 1)
        self.assertFalse(docsindex.search("120 newton", index_path=self.index, mode="and"))
        self.assertTrue(docsindex.search("90 newton", index_path=self.index, mode="and"))

    def test_deleted_file_empties_chunks_and_fts(self):
        self.update()
        target = self.root / "Docs" / "notes.md"
        connection = docsindex.connect(self.index)
        try:
            doc_id = connection.execute(
                "SELECT doc_id FROM documents WHERE rel_path = ?", ("Docs/notes.md",)
            ).fetchone()[0]
        finally:
            connection.close()
        self.assertTrue(docsindex.search("trailer wheel torque", index_path=self.index))
        target.unlink()
        result = self.update()
        self.assertGreaterEqual(result["removed"], 1)
        connection = docsindex.connect(self.index)
        try:
            chunks = connection.execute(
                "SELECT COUNT(*) FROM chunks WHERE doc_id = ?", (doc_id,)
            ).fetchone()[0]
            documents = connection.execute(
                "SELECT COUNT(*) FROM documents WHERE doc_id = ?", (doc_id,)
            ).fetchone()[0]
            fts = connection.execute(
                "SELECT COUNT(*) FROM chunks_fts WHERE chunks_fts MATCH '\"torque\"'"
            ).fetchone()[0]
        finally:
            connection.close()
        self.assertEqual(chunks, 0)
        self.assertEqual(documents, 0)
        self.assertEqual(fts, 0)
        self.assertFalse(docsindex.search("trailer wheel torque", index_path=self.index))

    def test_error_file_is_isolated(self):
        bogus = self.root / "Docs" / "broken.epub"
        bogus.write_text("this is not an epub", encoding="utf-8")
        result = self.update()
        self.assertGreaterEqual(result["errors"], 1)
        connection = docsindex.connect(self.index)
        try:
            row = connection.execute(
                "SELECT status, error FROM documents WHERE rel_path = ?", ("Docs/broken.epub",)
            ).fetchone()
        finally:
            connection.close()
        self.assertEqual(row[0], "error")
        self.assertIsNotNone(row[1])
        self.assertTrue(docsindex.search("chlorine dose", index_path=self.index))

    def test_error_rows_are_retried_on_the_next_scan(self):
        bogus = self.root / "Docs" / "broken.epub"
        bogus.write_text("this is not an epub", encoding="utf-8")
        self.update()
        second = self.update()
        # the error row is not treated as unchanged: it is retried every scan
        self.assertGreaterEqual(second["errors"], 1)
        self.assertGreaterEqual(second["updated"], 1)
        self.assertEqual(second["added"], 0)
        self.assertGreater(second["unchanged"], 0)

    def test_root_rename_portability(self):
        self.update()
        moved = Path(self.temp) / "drive-other-letter"
        shutil.copytree(self.root, moved)
        result = self.update(drive_root=moved)
        self.assertEqual(result["added"], 0)
        self.assertEqual(result["updated"], 0)
        self.assertEqual(result["removed"], 0)
        connection = docsindex.connect(self.index)
        try:
            paths = [row[0] for row in connection.execute("SELECT rel_path FROM documents")]
        finally:
            connection.close()
        self.assertIn("Docs/Water.html", paths)
        self.assertTrue(all(not p.startswith(":") and "/" in p for p in paths))
        self.assertTrue(docsindex.search("chlorine dose", index_path=self.index))

    def test_schema_version_mismatch_triggers_rebuild(self):
        self.update()
        connection = docsindex.connect(self.index)
        try:
            connection.execute("UPDATE meta SET value = '2' WHERE key = 'schema_version'")
        finally:
            connection.close()
        result = self.update()
        self.assertTrue(result.get("rebuilt"))
        self.assertGreater(result["added"], 0)
        self.assertEqual(docsindex.stats(self.index)["schema_version"], docsindex.SCHEMA_VERSION)

    def test_corrupt_index_is_moved_aside_and_rebuilt(self):
        self.update()
        with open(self.index, "r+b") as handle:
            handle.write(b"NOT A SQLITE DATABASE" * 4)
        result = self.update()
        self.assertIsNotNone(result.get("recovered"))
        self.assertTrue(Path(str(self.index) + ".corrupt").exists())
        self.assertTrue(result.get("rebuilt"))
        self.assertTrue(docsindex.search("chlorine dose", index_path=self.index))

    def test_locked_database_does_not_rename_to_corrupt(self):
        self.update()
        blocker = sqlite3.connect(str(self.index))
        blocker.isolation_level = None
        blocker.execute("BEGIN EXCLUSIVE")
        try:
            result = self.update(busy_timeout_ms=50)
        finally:
            try:
                blocker.execute("ROLLBACK")
            finally:
                blocker.close()
        self.assertTrue(result.get("locked"), result)
        self.assertFalse(Path(str(self.index) + ".corrupt").exists())
        self.assertTrue(docsindex.search("chlorine dose", index_path=self.index))

    def test_writer_lock_held_by_another_handle_is_busy(self):
        self.update()
        lock_path = Path(str(self.index) + ".lock")
        with docsindex.writer_lock(lock_path, timeout=0.0):
            result = self.update()
        self.assertEqual(result, {"locked": True})

    def test_zero_text_document_not_searchable(self):
        self.update()
        connection = docsindex.connect(self.index)
        try:
            count = connection.execute(
                "SELECT COUNT(*) FROM chunks c JOIN documents d ON d.doc_id = c.doc_id "
                "WHERE d.rel_path = ?", ("FieldOps/EMP/scanned.pdf",)
            ).fetchone()[0]
        finally:
            connection.close()
        self.assertEqual(count, 0)
        self.assertTrue(docsindex.search("dutch oven", index_path=self.index))


class TestQueryBuilding(BaseIndexCase):
    def test_stopwords_are_stripped_and_terms_anded(self):
        self.update()
        match = docsindex.escape_fts_query("How do I treat water in an emergency?")
        self.assertNotIn('"the"', match)
        self.assertNotIn('"how"', match)
        self.assertIn(" AND ", match)

    def test_natural_language_question_returns_targeted_hits(self):
        self.update()
        hits = docsindex.search("how do I treat water in an emergency", index_path=self.index)
        self.assertTrue(hits)
        self.assertEqual(hits[0]["path"], "Docs/Water.html")

    def test_and_with_or_fallback(self):
        self.update()
        hits = docsindex.search("torque zebra", index_path=self.index)
        self.assertTrue(hits)
        self.assertTrue(any("notes.md" in h["path"] for h in hits))
        self.assertTrue(any(h["match_mode"] == "or" for h in hits))

    def test_empty_or_punctuation_query(self):
        self.update()
        self.assertEqual(docsindex.search("", index_path=self.index), [])
        self.assertEqual(docsindex.search("   ...  ", index_path=self.index), [])

    def test_auto_mode_backfills_or_after_and(self):
        self.update()
        # "chlorine water" has an AND hit (Water.html) and an OR-only hit (orchard.md);
        # the AND hit comes first and the partial match still fills the list.
        hits = docsindex.search("chlorine water", index_path=self.index, limit=8)
        and_hits = [h for h in hits if h["match_mode"] == "and"]
        or_hits = [h for h in hits if h["match_mode"] == "or"]
        self.assertTrue(and_hits)
        self.assertTrue(any(h["path"] == "Docs/orchard.md" for h in or_hits),
                        [(h["path"], h["match_mode"]) for h in hits])
        self.assertTrue(all(h["path"] != "Docs/orchard.md" for h in and_hits))
        self.assertEqual(hits[0]["match_mode"], "and")

    def test_single_mode_and_and_or(self):
        self.update()
        only_and = docsindex.search("chlorine water", index_path=self.index, mode="and")
        only_or = docsindex.search("chlorine water", index_path=self.index, mode="or")
        self.assertTrue(only_and)
        self.assertTrue(all(h["match_mode"] == "and" for h in only_and))
        self.assertTrue(only_or)
        self.assertTrue(all(h["match_mode"] == "or" for h in only_or))
        self.assertGreater(len(only_or), len(only_and))


class TestBenchmark(unittest.TestCase):
    def test_query_sets_and_paraphrase_targets(self):
        self.assertEqual(len(benchmark.QUERY_SETS["lexical"]), 14)
        self.assertEqual(len(benchmark.QUERY_SETS["paraphrase"]), 10)
        for item in benchmark.PARAPHRASE_QUERIES:
            self.assertTrue(item["q"])
            self.assertTrue(item["targets"])
            self.assertTrue(item.get("alternates"), "pre-declared accepted alternates missing: %s" % item["q"])
            self.assertFalse(set(item["targets"]) & set(item["alternates"]))

    def test_paraphrase_overlap_and_custom_query_set(self):
        tmp = tempfile.mkdtemp()
        try:
            source = os.path.join(tmp, "index.sqlite")
            connection = sqlite3.connect(source)
            connection.execute("CREATE TABLE documents (doc_id INTEGER PRIMARY KEY, rel_path TEXT, status TEXT)")
            connection.execute("CREATE TABLE chunks (chunk_id INTEGER PRIMARY KEY, doc_id INTEGER, body TEXT)")
            connection.execute("INSERT INTO documents VALUES (1, 'Docs/A.html', 'ok')")
            connection.execute("INSERT INTO chunks VALUES (1, 1, 'scalded hands should be cooled with water')")
            connection.commit()
            connection.close()
            bench_path = os.path.join(tmp, "bench.sqlite")
            benchmark.make_bench_db(source, bench_path)
            connection = sqlite3.connect(bench_path)
            try:
                self.assertTrue(benchmark.has_bench_tables(connection))
                custom = [{"q": "burned fingers first aid", "targets": ["Docs/A.html"]}]
                rows = benchmark.paraphrase_overlap(connection, custom)
                self.assertEqual(len(rows), 1)
                query, target, total, present = rows[0]
                self.assertEqual(query, "burned fingers first aid")
                self.assertEqual(target, "Docs/A.html")
                self.assertEqual(total, 4)
                self.assertEqual(present, [])
                result = benchmark.run(connection, selected=["porter_and_fill_or"], queries=custom)
                self.assertEqual(result["porter_and_fill_or"]["n"], 1)
                self.assertEqual(result["porter_and_fill_or"]["hit10"], 0)
                self.assertEqual(result["porter_and_fill_or"]["acc_hit10"], 0)
                # alternates are accepted only for the accepted columns, never the strict ones
                alt = [{"q": "water cooled hands", "targets": ["Docs/Missing.html"],
                        "alternates": ["Docs/A.html"]}]
                alt_result = benchmark.run(connection, selected=["porter_and_fill_or"], queries=alt)
                row = alt_result["porter_and_fill_or"]
                self.assertEqual(row["hit10"], 0)
                self.assertEqual(row["acc_hit10"], 1)
                self.assertEqual(row["acc_hit1"], 1)
                self.assertAlmostEqual(row["acc_mrr5"], 1.0)
                self.assertIsNone(row["per_query"][0][1])
                self.assertEqual(row["per_query"][0][2], 1)
            finally:
                connection.close()
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_main_refuses_index_without_bench_tables(self):
        tmp = tempfile.mkdtemp()
        try:
            path = os.path.join(tmp, "plain.sqlite")
            connection = sqlite3.connect(path)
            connection.execute("CREATE TABLE t (x)")
            connection.commit()
            connection.close()
            buf = io.StringIO()
            with redirect_stdout(buf):
                self.assertEqual(benchmark.main(["--index", path]), 2)
            self.assertIn("--make-bench", buf.getvalue())
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_make_bench_db_keeps_chunk_ids_as_rowids(self):
        tmp = tempfile.mkdtemp()
        try:
            source = os.path.join(tmp, "index.sqlite")
            connection = sqlite3.connect(source)
            connection.execute("CREATE TABLE documents (doc_id INTEGER PRIMARY KEY, rel_path TEXT, status TEXT)")
            connection.execute("CREATE TABLE chunks (chunk_id INTEGER PRIMARY KEY, doc_id INTEGER, body TEXT)")
            connection.execute("INSERT INTO documents VALUES (1, 'Docs/A.html', 'ok')")
            connection.execute("INSERT INTO chunks VALUES (10, 1, 'alpha beta')")
            connection.execute("INSERT INTO chunks VALUES (25, 1, 'gamma delta')")
            connection.commit()
            connection.close()
            bench_path = os.path.join(tmp, "bench.sqlite")
            benchmark.make_bench_db(source, bench_path)
            connection = sqlite3.connect(bench_path)
            try:
                ids = [row[0] for row in connection.execute(
                    "SELECT rowid FROM porter_bench ORDER BY rowid")]
                self.assertEqual(ids, [10, 25])
            finally:
                connection.close()
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_vector_rankings_and_hybrid_rrf_rows(self):
        np = vectors.load_numpy()
        tmp = tempfile.mkdtemp()
        try:
            source = os.path.join(tmp, "index.sqlite")
            connection = sqlite3.connect(source)
            connection.execute("CREATE TABLE documents (doc_id INTEGER PRIMARY KEY, rel_path TEXT, status TEXT)")
            connection.execute("CREATE TABLE chunks (chunk_id INTEGER PRIMARY KEY, doc_id INTEGER, body TEXT)")
            connection.execute("INSERT INTO documents VALUES (1, 'Docs/A.html', 'ok')")
            connection.execute("INSERT INTO documents VALUES (2, 'Docs/B.html', 'ok')")
            connection.execute("INSERT INTO chunks VALUES (10, 1, 'chlorine dose for clear water')")
            connection.execute("INSERT INTO chunks VALUES (25, 2, 'muddy river sludge settles')")
            connection.commit()
            connection.close()
            bench_path = os.path.join(tmp, "bench.sqlite")
            benchmark.make_bench_db(source, bench_path)
            connection = sqlite3.connect(bench_path)
            try:
                matrix = np.zeros((2, vectors.DIM), dtype=np.float16)
                matrix[0, 0] = 0.5   # chunk 10: cosine 0.5 with the query vector
                matrix[1, 0] = 1.0   # chunk 25: cosine 1.0
                sidecar = vectors.Sidecar(
                    path=Path(tmp) / "v.bin", model_sha256=vectors.EMBED_MODEL_SHA256,
                    dim=vectors.DIM, dtype=vectors.DTYPE_F16, count=2,
                    hash_kind=vectors.HASH_KIND_SHA256_8,
                    chunk_ids=np.asarray([10, 25], dtype=np.int64),
                    content_hashes=np.zeros(2, dtype=np.uint64),
                    matrix=matrix)
                query_vector = [1.0] + [0.0] * (vectors.DIM - 1)
                embed_fn = lambda _text: query_vector

                vector_rows, hybrid_rows = benchmark.vector_rankings(
                    connection, sidecar, embed_fn, "chlorine")
                self.assertEqual([cid for cid, _rel in vector_rows], [25, 10])
                self.assertEqual(vector_rows[0][1], "Docs/B.html")
                # Docs/A.html: lexical rank 1 + vector rank 2 = 1/61 + 1/62
                # Docs/B.html: vector rank 1 = 1/61 -> Docs/A.html wins
                self.assertEqual([cid for cid, _rel in hybrid_rows], [10, 25])
                self.assertEqual([rel for _cid, rel in hybrid_rows], ["Docs/A.html", "Docs/B.html"])

                _v, hybrid_only = benchmark.vector_rankings(
                    connection, sidecar, embed_fn, "zzz")
                self.assertEqual([cid for cid, _rel in hybrid_only], [25, 10])

                engine = benchmark.make_vector_engine(sidecar, embed_fn, connection)
                custom = [{"q": "zzz", "targets": ["Docs/A.html"]},
                          {"q": "chlorine", "targets": ["Docs/A.html"]}]
                results = benchmark.run(connection, queries=custom, vector_engine=engine)
                self.assertIn("vector_only", results)
                self.assertIn("hybrid_rrf", results)
                self.assertEqual(results["vector_only"]["hit5"], 2)
                self.assertEqual(results["hybrid_rrf"]["hit5"], 2)
                self.assertEqual(set(benchmark.builders(connection)),
                                 {"u61_or_all", "u61_or_stop", "porter_or_stop",
                                  "porter_and_only", "porter_and_fill_or"})
            finally:
                connection.close()
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


    def test_vector_rankings_uses_one_vector_vote_per_document(self):
        np = vectors.load_numpy()
        tmp = tempfile.mkdtemp()
        try:
            source = os.path.join(tmp, "index.sqlite")
            connection = sqlite3.connect(source)
            connection.execute("CREATE TABLE documents (doc_id INTEGER PRIMARY KEY, rel_path TEXT, status TEXT)")
            connection.execute("CREATE TABLE chunks (chunk_id INTEGER PRIMARY KEY, doc_id INTEGER, body TEXT)")
            connection.execute("INSERT INTO documents VALUES (1, 'Docs/A.html', 'ok')")
            connection.execute("INSERT INTO documents VALUES (2, 'Docs/B.html', 'ok')")
            connection.execute("INSERT INTO chunks VALUES (10, 1, 'chlorine dose for clear water')")
            connection.execute("INSERT INTO chunks VALUES (11, 1, 'chlorine again in a second chunk')")
            connection.execute("INSERT INTO chunks VALUES (25, 2, 'muddy river sludge settles')")
            connection.commit()
            connection.close()
            bench_path = os.path.join(tmp, "bench.sqlite")
            benchmark.make_bench_db(source, bench_path)
            connection = sqlite3.connect(bench_path)
            try:
                matrix = np.zeros((3, vectors.DIM), dtype=np.float16)
                matrix[0, 0] = 1.0   # chunk 10
                matrix[1, 0] = 0.9   # chunk 11: same document, second chunk
                matrix[2, 0] = 0.5   # chunk 25
                sidecar = vectors.Sidecar(
                    path=Path(tmp) / "v.bin", model_sha256=vectors.EMBED_MODEL_SHA256,
                    dim=vectors.DIM, dtype=vectors.DTYPE_F16, count=3,
                    hash_kind=vectors.HASH_KIND_SHA256_8,
                    chunk_ids=np.asarray([10, 11, 25], dtype=np.int64),
                    content_hashes=np.zeros(3, dtype=np.uint64),
                    matrix=matrix)
                query_vector = [1.0] + [0.0] * (vectors.DIM - 1)
                embed_fn = lambda _text: query_vector
                _vector_rows, hybrid_rows = benchmark.vector_rankings(
                    connection, sidecar, embed_fn, "chlorine")
                rels = [rel for _cid, rel in hybrid_rows]
                self.assertEqual(rels, ["Docs/A.html", "Docs/B.html"])
            finally:
                connection.close()
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


class TestVectors(BaseIndexCase):
    SHA = "ab" * 32

    def _embed(self, embed_fn=None, model_sha256=None, **kwargs):
        vectors_path = self.index.with_name(vectors.SIDECAR_NAME)
        fn = embed_fn or (lambda texts: [fake_vector(text) for text in texts])
        token_count_fn = kwargs.pop("token_count_fn", None)
        stats = vectors.embed_index(index_path=self.index, vectors_path=vectors_path,
                                    embed_fn=fn, token_count_fn=token_count_fn,
                                    model_sha256=model_sha256 or self.SHA, **kwargs)
        return stats, vectors_path

    def _chunk_rows(self):
        connection = docsindex.connect(self.index)
        try:
            return connection.execute(
                "SELECT c.chunk_id, c.heading, c.body FROM chunks c "
                "JOIN documents d ON d.doc_id = c.doc_id ORDER BY c.chunk_id").fetchall()
        finally:
            connection.close()

    def test_sidecar_round_trip_and_validation(self):
        np = vectors.load_numpy()
        self.assertIsNotNone(np)
        temp = tempfile.mkdtemp()
        try:
            path = Path(temp) / "docs-vectors.bin"
            texts = ["alpha", "beta", "gamma"]
            matrix = np.asarray([fake_vector(text) for text in texts], dtype=np.float16)
            ids = np.asarray([5, 9, 12], dtype=np.int64)
            hashes = np.asarray([vectors.content_hash(text) for text in texts], dtype=np.uint64)
            self.assertIsNone(vectors.read_sidecar(path))
            vectors.write_sidecar(path, ids, hashes, matrix, self.SHA.upper())
            loaded = vectors.read_sidecar(path)
            self.assertEqual(loaded.count, 3)
            self.assertEqual(loaded.dim, vectors.DIM)
            self.assertEqual(loaded.dtype, vectors.DTYPE_F16)
            self.assertEqual(loaded.model_sha256, self.SHA)
            self.assertEqual([int(x) for x in loaded.chunk_ids], [5, 9, 12])
            self.assertEqual([int(x) for x in loaded.content_hashes], [int(x) for x in hashes])
            self.assertTrue(np.allclose(loaded.matrix, matrix))
            header = vectors.sidecar_header(path)
            self.assertEqual(header["count"], 3)
            self.assertEqual(header["dtype"], "float16")
            self.assertEqual(header["model_sha256"], self.SHA)
            # empty sidecar is valid too
            empty = Path(temp) / "empty.bin"
            vectors.write_sidecar(empty, [], [], np.zeros((0, vectors.DIM), dtype=np.float16), self.SHA)
            self.assertEqual(vectors.read_sidecar(empty).count, 0)
            # a flipped byte fails the crc32; a short file fails the size/header check
            raw = bytearray(path.read_bytes())
            raw[200] ^= 0xFF
            path.write_bytes(raw)
            with self.assertRaises(vectors.SidecarError):
                vectors.read_sidecar(path)
            path.write_bytes(bytes(raw[:len(raw) - 40]))
            with self.assertRaises(vectors.SidecarError):
                vectors.read_sidecar(path)
            path.write_bytes(b"not a vector file at all" * 8)
            with self.assertRaises(vectors.SidecarError):
                vectors.read_sidecar(path)
        finally:
            shutil.rmtree(temp, ignore_errors=True)

    def test_embed_index_is_incremental_and_prunes(self):
        self.update()
        rows = self._chunk_rows()
        stats, vpath = self._embed()
        self.assertEqual(stats["total_chunks"], len(rows))
        self.assertEqual(stats["embedded"], len(rows))
        self.assertEqual(stats["reused"], 0)
        self.assertEqual(stats["vectors"], len(rows))
        self.assertEqual(stats["failed_chunks"], 0)
        sidecar = vectors.read_sidecar(vpath)
        expected = {int(cid): vectors.content_hash(vectors.embed_text(heading, body))
                    for cid, heading, body in rows}
        self.assertEqual({int(cid): int(digest) for cid, digest in
                          zip(sidecar.chunk_ids, sidecar.content_hashes)}, expected)
        self.assertEqual([int(x) for x in sidecar.chunk_ids], sorted(int(x) for x in sidecar.chunk_ids))
        # a second run embeds nothing and does not rewrite the file
        mtime = vpath.stat().st_mtime_ns
        stats2, _ = self._embed()
        self.assertEqual(stats2["embedded"], 0)
        self.assertEqual(stats2["reembedded"], 0)
        self.assertEqual(stats2["reused"], len(rows))
        self.assertEqual(stats2["checkpoints"], 0)
        self.assertEqual(vpath.stat().st_mtime_ns, mtime)
        # a new document adds only its own rows
        extra = self.root / "Docs" / "extra.md"
        extra.write_text("# Extra\n\nThe extra guide covers water storage.\n", encoding="utf-8")
        self.update()
        stats3, _ = self._embed()
        self.assertGreaterEqual(stats3["embedded"], 1)
        self.assertEqual(stats3["reused"], len(rows))
        self.assertEqual(stats3["vectors"], len(rows) + stats3["embedded"])
        # deleting it prunes its rows from the sidecar
        extra.unlink()
        self.update()
        stats4, _ = self._embed()
        self.assertEqual(stats4["embedded"], 0)
        self.assertEqual(stats4["pruned"], stats3["embedded"])
        self.assertEqual(stats4["vectors"], len(rows))
        self.assertEqual(len(vectors.read_sidecar(vpath).chunk_ids), len(rows))

    def test_embed_index_batches_and_bisects_overflow(self):
        self.update()
        rows = self._chunk_rows()
        calls = []

        def embed_fn(texts):
            calls.append(len(texts))
            if any(len(text) > 60 for text in texts):
                raise vectors.EmbedOverflow("input is too large to process")
            return [fake_vector(text) for text in texts]

        stats, vpath = self._embed(embed_fn=embed_fn)
        self.assertEqual(stats["total_chunks"], len(rows))
        self.assertEqual(stats["failed_chunks"], 0)
        self.assertEqual(stats["vectors"], len(rows))
        self.assertTrue(calls)
        self.assertGreater(max(calls), 1, calls)  # a multi-chunk request was attempted
        sidecar = vectors.read_sidecar(vpath)
        self.assertEqual(sidecar.count, len(rows))
        self.assertEqual([int(x) for x in sidecar.chunk_ids],
                         sorted(int(x) for x in sidecar.chunk_ids))

    def test_embed_index_precheck_splits_over_limit_chunks(self):
        big = self.root / "Docs" / "big.md"
        big.write_text("# Big\n\n" + " ".join("token%03d" % i for i in range(240)) + "\n",
                       encoding="utf-8")
        self.update()
        rows = self._chunk_rows()
        token_count_fn = lambda text: max(1, len(text) // 2)
        calls = []

        def embed_fn(texts):
            calls.append(len(texts))
            return [fake_vector(text) for text in texts]

        stats, vpath = self._embed(embed_fn=embed_fn, token_count_fn=token_count_fn)
        self.assertEqual(stats["total_chunks"], len(rows))
        self.assertEqual(stats["failed_chunks"], 0)
        self.assertGreaterEqual(stats["split_chunks"], 1)
        self.assertGreater(stats["windows"], stats["split_chunks"])
        self.assertEqual(stats["vectors"], len(rows))
        self.assertGreater(sum(calls), len(rows))  # windows were embedded, then mean-pooled
        self.assertEqual(vectors.read_sidecar(vpath).count, len(rows))

    def test_edited_document_reusing_chunk_ids_is_reembedded(self):
        temp = tempfile.mkdtemp()
        try:
            root = Path(temp) / "drive"
            (root / "Docs").mkdir(parents=True)
            doc = root / "Docs" / "note.md"
            doc.write_text("# Note\n\nFirst version of the chlorine text.\n", encoding="utf-8")
            index = Path(temp) / "index.sqlite"
            vpath = index.with_name(vectors.SIDECAR_NAME)
            docsindex.update_index(drive_root=root, index_path=index, timeout=0.0)
            embed_fn = lambda texts: [fake_vector(text) for text in texts]
            first = vectors.embed_index(index_path=index, vectors_path=vpath, embed_fn=embed_fn,
                                        token_count_fn=None, model_sha256=self.SHA)
            self.assertGreaterEqual(first["embedded"], 1)
            before = vectors.read_sidecar(vpath)
            old_ids = [int(x) for x in before.chunk_ids]
            old_hashes = [int(x) for x in before.content_hashes]
            doc.write_text("# Note\n\nSecond version of the chlorine text.\n", encoding="utf-8")
            docsindex.update_index(drive_root=root, index_path=index, timeout=0.0)
            connection = docsindex.connect(index)
            after_rows = connection.execute(
                "SELECT chunk_id, heading, body FROM chunks ORDER BY chunk_id").fetchall()
            connection.close()
            self.assertEqual([int(row[0]) for row in after_rows], old_ids,
                             "the edited document is expected to reuse its chunk ids")
            second = vectors.embed_index(index_path=index, vectors_path=vpath, embed_fn=embed_fn,
                                         token_count_fn=None, model_sha256=self.SHA)
            self.assertEqual(second["reused"], 0)
            self.assertEqual(second["embedded"], 0)
            self.assertEqual(second["reembedded"], len(after_rows))
            after = vectors.read_sidecar(vpath)
            self.assertEqual([int(x) for x in after.chunk_ids], old_ids)
            self.assertNotEqual([int(x) for x in after.content_hashes], old_hashes)
            self.assertEqual(
                [int(x) for x in after.content_hashes],
                [vectors.content_hash(vectors.embed_text(heading, body))
                 for _cid, heading, body in after_rows])
        finally:
            shutil.rmtree(temp, ignore_errors=True)

    def test_split_guard_and_overflow_fallback(self):
        np = vectors.load_numpy()
        calls = []

        def embed_fn(texts):
            calls.append(list(texts))
            return [fake_vector(text) for text in texts]

        self.assertTrue(vectors.needs_token_check("dense " + ("x." * 500)))
        self.assertTrue(vectors.needs_token_check(" ".join("w%03d" % i for i in range(260))))
        self.assertFalse(vectors.needs_token_check(" ".join("w%03d" % i for i in range(200))))
        self.assertFalse(vectors.needs_token_check("short ordinary sentence about water."))
        text = " ".join("w%03d" % i for i in range(260))
        token_count = lambda value: len(value.split())
        vector, windows = vectors.embed_with_guard(text, embed_fn, token_count_fn=token_count, max_tokens=10)
        self.assertGreater(windows, 1)
        self.assertEqual(len(calls), 1)
        self.assertEqual(len(calls[0]), windows)
        self.assertTrue(all(len(window.split()) <= 10 for window in calls[0]),
                        [len(window.split()) for window in calls[0]])
        self.assertAlmostEqual(sum(x * x for x in vector), 1.0, places=5)
        expected = np.mean([np.asarray(fake_vector(window), dtype=np.float32) for window in calls[0]], axis=0)
        expected = expected / np.linalg.norm(expected)
        self.assertTrue(np.allclose(np.asarray(vector, dtype=np.float32), expected, atol=1e-5))

        # a server that rejects long inputs with HTTP 400 is handled by splitting on words
        long_text = " ".join("word%02d" % i for i in range(30))

        def tiny_embed(texts):
            out = []
            for item in texts:
                if len(item) > 40:
                    raise vectors.EmbedOverflow("input is too large to process")
                out.append(fake_vector(item))
            return out

        vector2, windows2 = vectors.embed_with_guard(long_text, tiny_embed, token_count_fn=None)
        self.assertGreaterEqual(windows2, 2)
        self.assertAlmostEqual(sum(x * x for x in vector2), 1.0, places=5)

        calls.clear()
        vector3, windows3 = vectors.embed_with_guard("water chlorine dose", embed_fn,
                                                     token_count_fn=token_count)
        self.assertEqual(windows3, 1)
        self.assertEqual(calls, [["water chlorine dose"]])
        pieces = vectors.halve_text("alpha beta gamma delta epsilon")
        self.assertEqual(len(pieces), 2)
        self.assertTrue(all(piece == piece.strip() for piece in pieces))

    def test_corrupt_sidecar_falls_back_and_rebuilds(self):
        self.update()
        rows = self._chunk_rows()
        stats, vpath = self._embed()
        sidecar, reason = vectors.load_sidecar(vectors_path=vpath, model_sha256=self.SHA)
        self.assertEqual(reason, "ok")
        self.assertEqual(sidecar.count, len(rows))
        raw = bytearray(vpath.read_bytes())
        raw[len(raw) // 2] ^= 0xFF
        vpath.write_bytes(raw)
        vectors.clear_sidecar_cache()
        sidecar, reason = vectors.load_sidecar(vectors_path=vpath, model_sha256=self.SHA)
        self.assertIsNone(sidecar)
        self.assertIn("unreadable", reason)
        rebuilt, _ = self._embed()
        self.assertEqual(rebuilt["reused"], 0)
        self.assertEqual(rebuilt["embedded"], len(rows))
        sidecar, reason = vectors.load_sidecar(vectors_path=vpath, model_sha256=self.SHA)
        self.assertEqual(reason, "ok")
        self.assertEqual(sidecar.count, len(rows))
        # a model mismatch is treated as missing and --embed rebuilds for the new model
        vectors.clear_sidecar_cache()
        sidecar, reason = vectors.load_sidecar(vectors_path=vpath, model_sha256="cd" * 32)
        self.assertIsNone(sidecar)
        self.assertIn("built with model", reason)
        rebuilt2, _ = self._embed(model_sha256="cd" * 32)
        self.assertEqual(rebuilt2["reused"], 0)
        self.assertEqual(rebuilt2["embedded"], len(rows))
        self.assertEqual(vectors.read_sidecar(vpath).model_sha256, "cd" * 32)
        vectors.clear_sidecar_cache()
        sidecar, reason = vectors.load_sidecar(vectors_path=vpath, model_sha256="cd" * 32)
        self.assertEqual(reason, "ok")

    def test_missing_sidecar_and_vector_search_order(self):
        self.update()
        vpath = self.index.with_name(vectors.SIDECAR_NAME)
        sidecar, reason = vectors.load_sidecar(vectors_path=vpath, model_sha256=self.SHA)
        self.assertIsNone(sidecar)
        self.assertIn("not found", reason)
        np = vectors.load_numpy()
        matrix = np.zeros((3, vectors.DIM), dtype=np.float16)
        matrix[0, 0] = 1.0
        matrix[1, 1] = 1.0
        matrix[2, 0] = 0.8
        matrix[2, 1] = 0.6
        ids = np.asarray([30, 10, 20], dtype=np.int64)
        hashes = np.asarray([1, 2, 3], dtype=np.uint64)
        vectors.write_sidecar(vpath, ids, hashes, matrix, self.SHA)
        sidecar, reason = vectors.load_sidecar(vectors_path=vpath, model_sha256=self.SHA)
        self.assertEqual(reason, "ok")
        query = [0.0] * vectors.DIM
        query[0] = 1.0
        hits = vectors.vector_search(query, sidecar, limit=2)
        self.assertEqual([cid for cid, _score in hits], [30, 20])
        self.assertAlmostEqual(hits[0][1], 1.0, places=3)
        self.assertAlmostEqual(hits[1][1], 0.8, places=3)
        empty = np.zeros((0, vectors.DIM), dtype=np.float16)
        vectors.write_sidecar(vpath, [], [], empty, self.SHA)
        vectors.clear_sidecar_cache()
        empty_sidecar = vectors.read_sidecar(vpath)
        self.assertEqual(empty_sidecar.count, 0)
        self.assertEqual(vectors.vector_search(query, empty_sidecar, limit=5), [])

    def test_embed_server_protocol_and_overflow(self):
        import json
        import threading
        from http.server import BaseHTTPRequestHandler, HTTPServer

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def _send(self, code, payload):
                body = json.dumps(payload).encode("utf-8")
                self.send_response(code)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def do_POST(self):
                length = int(self.headers.get("Content-Length", "0"))
                payload = json.loads(self.rfile.read(length).decode("utf-8"))
                if self.path == "/tokenize":
                    self._send(200, {"tokens": [0] * len(payload.get("content", "").split())})
                elif self.path == "/v1/embeddings":
                    texts = payload.get("input") or []
                    if any(len(text) > 40 for text in texts):
                        self._send(400, {"error": {"message": "input is too large to process"}})
                        return
                    data = [{"index": i, "embedding": fake_vector(text)} for i, text in enumerate(texts)]
                    self._send(200, {"data": data})
                else:
                    self._send(404, {"error": "not found"})

        server = HTTPServer(("127.0.0.1", 0), Handler)
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            client = vectors.EmbedServer(Path("missing.exe"), Path("missing.gguf"), port=port)
            self.assertEqual(client.token_count("one two three"), 3)
            embedded = client.embed(["short text", "another"])
            self.assertEqual(len(embedded), 2)
            self.assertEqual(len(embedded[0]), vectors.DIM)
            with self.assertRaises(vectors.EmbedOverflow):
                client.embed(["x" * 100])
            client.stop()  # no child process: no-op
        finally:
            server.shutdown()
            server.server_close()

    def test_numpy_loader_respects_python_version(self):
        np = vectors.load_numpy()
        self.assertIsNotNone(np)
        py315 = str(vectors.py315_vendor_dir())
        if sys.version_info[:2] == (3, 15):
            if vectors.py315_vendor_dir().is_dir():
                self.assertIn(py315, sys.path)
                self.assertTrue(str(np.__file__).lower().startswith(py315.lower()), np.__file__)
        else:
            self.assertNotIn(py315, sys.path)
            self.assertFalse(str(np.__file__).lower().startswith(py315.lower()))

    def test_find_embed_server_prefers_cpu_and_gpu_flag_prefers_cuda(self):
        temp = tempfile.mkdtemp()
        saved = os.environ.pop("SURVIVALONASTICK_LLAMA", None)
        try:
            drive = Path(temp)
            cpu = drive / "AI" / "llama.cpp" / "cpu"
            cuda = drive / "AI" / "llama.cpp" / "cuda"
            cpu.mkdir(parents=True)
            cuda.mkdir(parents=True)
            (cpu / "llama-server.exe").write_bytes(b"cpu")
            (cuda / "llama-server.exe").write_bytes(b"cuda")
            self.assertEqual(vectors.find_embed_server(drive_root=drive),
                             cpu / "llama-server.exe")
            self.assertEqual(vectors.find_embed_server(drive_root=drive, gpu=True),
                             cuda / "llama-server.exe")
            (cpu / "llama-server.exe").unlink()
            self.assertEqual(vectors.find_embed_server(drive_root=drive),
                             cuda / "llama-server.exe")
        finally:
            if saved is not None:
                os.environ["SURVIVALONASTICK_LLAMA"] = saved
            shutil.rmtree(temp, ignore_errors=True)

    def test_shared_embed_server_unavailable_and_stop(self):
        temp = tempfile.mkdtemp()
        saved = os.environ.pop("SURVIVALONASTICK_LLAMA", None)
        try:
            with self.assertRaises(vectors.EmbedUnavailable) as ctx:
                vectors.start_shared_embed_server(drive_root=Path(temp))
            self.assertIn("embedding server not found", str(ctx.exception))
        finally:
            if saved is not None:
                os.environ["SURVIVALONASTICK_LLAMA"] = saved
            shutil.rmtree(temp, ignore_errors=True)
        vectors.stop_shared_embed_server()  # no-op when nothing is running

    def test_embed_with_server_rejects_wrong_model_sha(self):
        temp = tempfile.mkdtemp()
        try:
            exe = Path(temp) / "llama-server.exe"
            exe.write_bytes(b"x")
            model = Path(temp) / "bge.gguf"
            model.write_bytes(b"not the real model")
            with self.assertRaises(vectors.EmbedError) as ctx:
                vectors.embed_with_server(index_path=Path(temp) / "i.sqlite",
                                          server_path=exe, model_path=model,
                                          model_sha256=vectors.EMBED_MODEL_SHA256)
            self.assertIn("does not match", str(ctx.exception))
        finally:
            shutil.rmtree(temp, ignore_errors=True)


class TestHybridSearch(BaseIndexCase):
    SHA = vectors.EMBED_MODEL_SHA256

    @staticmethod
    def _vec(position, value=1.0):
        out = [0.0] * vectors.DIM
        out[position] = value
        return out

    def _query_vector(self, _text=None):
        return self._vec(0)

    def _write_subset_sidecar(self, rows, model_sha=None):
        """rows [(rel_path, vector)] -> sidecar with one row per first chunk of that doc."""
        np = vectors.load_numpy()
        connection = docsindex.connect(self.index)
        chunk_rows = connection.execute(
            "SELECT c.chunk_id, d.rel_path FROM chunks c JOIN documents d ON d.doc_id = c.doc_id "
            "ORDER BY c.chunk_id").fetchall()
        connection.close()
        ids, matrix, chosen = [], [], {}
        for rel_path, vector in rows:
            chunk_id = next((int(row[0]) for row in chunk_rows if row[1] == rel_path), None)
            self.assertIsNotNone(chunk_id, rel_path)
            chosen[rel_path] = chunk_id
            ids.append(chunk_id)
            matrix.append(vector)
        vpath = self.index.with_name(vectors.SIDECAR_NAME)
        vectors.write_sidecar(vpath, np.asarray(ids, dtype=np.int64),
                              np.zeros(len(ids), dtype=np.uint64),
                              np.asarray(matrix, dtype=np.float16),
                              model_sha or self.SHA)
        vectors.clear_sidecar_cache()
        return vpath, chosen

    def test_hybrid_fuses_keyword_and_vector(self):
        self.update()
        water = [0.0] * vectors.DIM
        water[0] = 0.5
        water[1] = 0.5
        self._write_subset_sidecar([
            ("Docs/orchard.md", self._vec(0)),
            ("Docs/Water.html", water),
        ])
        outcome = docsindex.search_ex("chlorine", index_path=self.index, mode="hybrid",
                                      embed_fn=self._query_vector)
        self.assertEqual(outcome["mode_used"], "hybrid")
        self.assertIsNone(outcome["reason"])
        results = outcome["results"]
        self.assertGreaterEqual(len(results), 2)
        self.assertEqual(results[0]["path"], "Docs/Water.html")
        self.assertEqual(results[0]["matched_by"], "both")
        self.assertEqual(results[0]["lexical_rank"], 1)
        self.assertEqual(results[0]["vector_rank"], 2)
        self.assertEqual(results[0]["match_mode"], "hybrid")
        expected = 1.0 / (docsindex.RRF_K + 1) + 1.0 / (docsindex.RRF_K + 2)
        self.assertAlmostEqual(results[0]["score"], round(expected, 4), places=4)
        orchard = next(r for r in results if r["path"] == "Docs/orchard.md")
        self.assertEqual(orchard["matched_by"], "vector")
        self.assertIsNone(orchard["lexical_rank"])
        self.assertEqual(orchard["vector_rank"], 1)
        self.assertEqual(orchard["match_mode"], "hybrid")
        self.assertAlmostEqual(orchard["score"], round(1.0 / (docsindex.RRF_K + 1), 4), places=4)
        self.assertTrue(orchard["snippet"])
        self.assertEqual(orchard["corpus"], "Docs")

        vector_only = docsindex.search_ex("chlorine", index_path=self.index, mode="vector",
                                          embed_fn=self._query_vector)
        self.assertEqual(vector_only["mode_used"], "vector")
        self.assertEqual([r["path"] for r in vector_only["results"][:2]],
                         ["Docs/orchard.md", "Docs/Water.html"])
        self.assertEqual(vector_only["results"][0]["match_mode"], "vector")
        self.assertAlmostEqual(vector_only["results"][0]["score"], 1.0, places=3)
        self.assertAlmostEqual(vector_only["results"][1]["score"], 0.5, places=3)

        lexical = docsindex.search_ex("chlorine", index_path=self.index, mode="lexical")
        self.assertEqual(lexical["mode_used"], "lexical")
        self.assertEqual(lexical["results"][0]["path"], "Docs/Water.html")

    def test_hybrid_lexical_side_is_and_only(self):
        # A query term no document contains leaves the AND list empty; the OR backfill
        # would still match Water.html on "chlorine" alone and (fused at equal weight)
        # outrank the vector-only match Docs/orchard.md (measured regression 2026-12-30).
        self.update()
        water = [0.0] * vectors.DIM
        water[0] = 0.5
        water[1] = 0.5
        self._write_subset_sidecar([
            ("Docs/orchard.md", self._vec(0)),
            ("Docs/Water.html", water),
        ])
        outcome = docsindex.search_ex("chlorine bicycle", index_path=self.index,
                                      mode="hybrid", embed_fn=self._query_vector)
        self.assertEqual(outcome["mode_used"], "hybrid")
        results = outcome["results"]
        self.assertEqual([r["path"] for r in results[:2]],
                         ["Docs/orchard.md", "Docs/Water.html"])
        self.assertEqual(results[0]["matched_by"], "vector")
        self.assertIsNone(results[0]["lexical_rank"])
        self.assertEqual(results[1]["matched_by"], "vector")
        self.assertIsNone(results[1]["lexical_rank"])
        lexical_auto = docsindex.search_ex("chlorine bicycle", index_path=self.index,
                                           mode="lexical")
        self.assertEqual(lexical_auto["results"][0]["path"], "Docs/Water.html")

    def test_hybrid_counts_one_vote_per_document(self):
        # A document with two chunks in the vector top-N gets one vector vote; if each
        # chunk voted, its 1/(k + 2) term would lift it above the keyword rank-1
        # document (measured 2026-12-30: chunk-level votes cut lexical hit@1 to 11/14).
        (self.root / "Docs" / "alpha.md").write_text(
            "# Alpha\n\nchlorine bicycle chlorine bicycle\n", encoding="utf-8")
        (self.root / "Docs" / "beta.md").write_text(
            "# Beta\n\nchlorine bicycle " + ("filler text " * 200), encoding="utf-8")
        self.update()
        np = vectors.load_numpy()
        connection = docsindex.connect(self.index)
        try:
            rows = connection.execute(
                "SELECT c.chunk_id, d.rel_path FROM chunks c JOIN documents d ON d.doc_id = c.doc_id "
                "WHERE d.rel_path IN ('Docs/alpha.md', 'Docs/beta.md') ORDER BY c.chunk_id").fetchall()
        finally:
            connection.close()
        alpha_ids = [int(row[0]) for row in rows if row[1] == "Docs/alpha.md"]
        beta_ids = [int(row[0]) for row in rows if row[1] == "Docs/beta.md"]
        self.assertEqual(len(alpha_ids), 1)
        self.assertGreaterEqual(len(beta_ids), 2)
        ids = beta_ids[:2] + alpha_ids
        matrix = np.zeros((3, vectors.DIM), dtype=np.float16)
        matrix[0, 0] = 1.0   # beta.md chunk 1: cosine 1.0
        matrix[1, 0] = 0.9   # beta.md chunk 2: cosine 0.9
        matrix[2, 0] = 0.5
        matrix[2, 1] = 0.5   # alpha.md: cosine 0.5
        vpath = self.index.with_name(vectors.SIDECAR_NAME)
        vectors.write_sidecar(vpath, np.asarray(ids, dtype=np.int64),
                              np.zeros(len(ids), dtype=np.uint64), matrix, self.SHA)
        vectors.clear_sidecar_cache()
        outcome = docsindex.search_ex("chlorine bicycle", index_path=self.index,
                                      mode="hybrid", embed_fn=self._query_vector)
        self.assertEqual(outcome["mode_used"], "hybrid")
        results = outcome["results"]
        self.assertEqual([r["path"] for r in results[:2]],
                         ["Docs/alpha.md", "Docs/beta.md"])
        self.assertEqual(results[0]["lexical_rank"], 1)
        self.assertEqual(results[0]["vector_rank"], 2)
        self.assertEqual(results[0]["matched_by"], "both")
        self.assertEqual(results[1]["lexical_rank"], 2)
        # vector rank 1, not 3: beta.md's second chunk adds no vote
        self.assertEqual(results[1]["vector_rank"], 1)
        expected = 1.0 / (docsindex.RRF_K + 1) + 1.0 / (docsindex.RRF_K + 2)
        self.assertAlmostEqual(results[0]["score"], round(expected, 4), places=4)
        self.assertAlmostEqual(results[1]["score"], round(expected, 4), places=4)

    def test_hybrid_falls_back_without_sidecar(self):
        self.update()
        outcome = docsindex.search_ex("chlorine", index_path=self.index, mode="hybrid",
                                      embed_fn=self._query_vector)
        self.assertEqual(outcome["mode_used"], "lexical")
        self.assertIn("not found", outcome["reason"])
        lexical = docsindex.search_ex("chlorine", index_path=self.index, mode="lexical")
        self.assertEqual(outcome["results"], lexical["results"])
        # the default search() falls back identically when no sidecar exists
        self.assertEqual(docsindex.search("chlorine", index_path=self.index),
                         lexical["results"])

    def test_model_mismatch_and_corrupt_sidecar_fall_back(self):
        self.update()
        vpath, _chosen = self._write_subset_sidecar(
            [("Docs/orchard.md", self._vec(0))], model_sha="cd" * 32)
        outcome = docsindex.search_ex("chlorine", index_path=self.index, mode="hybrid",
                                      embed_fn=self._query_vector)
        self.assertEqual(outcome["mode_used"], "lexical")
        self.assertIn("built with model", outcome["reason"])
        self._write_subset_sidecar([("Docs/orchard.md", self._vec(0))])
        outcome = docsindex.search_ex("chlorine", index_path=self.index, mode="hybrid",
                                      embed_fn=self._query_vector)
        self.assertEqual(outcome["mode_used"], "hybrid")
        raw = bytearray(vpath.read_bytes())
        raw[len(raw) // 2] ^= 0xFF
        vpath.write_bytes(raw)
        vectors.clear_sidecar_cache()
        outcome = docsindex.search_ex("chlorine", index_path=self.index, mode="hybrid",
                                      embed_fn=self._query_vector)
        self.assertEqual(outcome["mode_used"], "lexical")
        self.assertIn("unreadable", outcome["reason"])

    def test_embedding_unavailable_falls_back_to_lexical(self):
        self.update()
        self._write_subset_sidecar([("Docs/orchard.md", self._vec(0))])
        temp = tempfile.mkdtemp()
        saved = os.environ.pop("SURVIVALONASTICK_LLAMA", None)
        try:
            outcome = docsindex.search_ex("chlorine", index_path=self.index, mode="hybrid",
                                          drive_root=Path(temp))
        finally:
            if saved is not None:
                os.environ["SURVIVALONASTICK_LLAMA"] = saved
            shutil.rmtree(temp, ignore_errors=True)
        self.assertEqual(outcome["mode_used"], "lexical")
        self.assertIn("embedding server not found", outcome["reason"])

    def test_hybrid_corpora_filter_and_unknown_mode(self):
        self.update()
        self._write_subset_sidecar([
            ("Docs/orchard.md", self._vec(0)),
            ("FieldOps/EMP/guidelines.pdf", self._vec(0, 0.9)),
        ])
        outcome = docsindex.search_ex("chlorine", index_path=self.index, mode="hybrid",
                                      corpora=["FieldOps"], embed_fn=self._query_vector)
        self.assertEqual(outcome["mode_used"], "hybrid")
        self.assertTrue(outcome["results"])
        self.assertTrue(all(r["corpus"].lower() == "fieldops" for r in outcome["results"]))
        self.assertEqual(outcome["results"][0]["path"], "FieldOps/EMP/guidelines.pdf")
        with self.assertRaises(ValueError):
            docsindex.search_ex("chlorine", index_path=self.index, mode="bogus")

    def test_stats_reports_vector_coverage(self):
        self.update()
        stats = docsindex.stats(self.index)
        self.assertFalse(stats["vectors"]["present"])
        self.assertIn("not built", stats["vectors"]["reason"])
        self._write_subset_sidecar([("Docs/orchard.md", self._vec(0))])
        stats = docsindex.stats(self.index)
        info = stats["vectors"]
        self.assertTrue(info["present"])
        self.assertTrue(info["valid"])
        self.assertEqual(info["count"], 1)
        self.assertEqual(info["chunks"], stats["chunks"])
        self.assertEqual(info["dtype"], "float16")
        self.assertEqual(info["coverage_pct"], round(100.0 / stats["chunks"], 1))
        self.assertEqual(info["model_sha256"], self.SHA)
        vpath = self.index.with_name(vectors.SIDECAR_NAME)
        vpath.write_bytes(b"garbage" * 20)
        stats = docsindex.stats(self.index)
        self.assertTrue(stats["vectors"]["present"])
        self.assertFalse(stats["vectors"]["valid"])


class TestReadDocAndPaths(BaseIndexCase):
    def test_read_doc_indexed_and_windowed(self):
        self.update()
        text = docsindex.read_doc("Docs/Water.html", max_chars=40, index_path=self.index,
                                  drive_root=self.root)
        self.assertIsNotNone(text)
        self.assertIn("truncated", text)
        full = docsindex.read_doc("Docs/Water.html", index_path=self.index, drive_root=self.root)
        self.assertIn("chlorine", full)

    def test_read_doc_binary_from_index(self):
        self.update()
        text = docsindex.read_doc("Docs/Books/Prepper collection six/Sourdough.epub",
                                  index_path=self.index, drive_root=self.root)
        self.assertIsNotNone(text)
        self.assertIn("sourdough", text.lower())

    def test_path_traversal_is_refused(self):
        self.update()
        self.assertIsNone(docsindex.resolve_doc_path("../../Windows/win.ini", self.root))
        self.assertIsNone(docsindex.read_doc("../outside.txt", index_path=self.index,
                                              drive_root=self.root))
        self.assertIsNone(docsindex.read_doc("..\\..\\Windows\\win.ini", index_path=self.index,
                                              drive_root=self.root))

    def test_read_doc_missing(self):
        self.update()
        self.assertIsNone(docsindex.read_doc("Docs/nope.md", index_path=self.index,
                                              drive_root=self.root))


class TestZim(BaseIndexCase):
    def test_indexed_zim_registered_and_searchable(self):
        self.update()
        zims = docsindex.list_zims(index_path=self.index)
        indexed = [z for z in zims if z["rel_path"] == "Kiwix/indexed.zim"]
        self.assertEqual(len(indexed), 1)
        self.assertTrue(indexed[0]["has_index"])
        hits = docsindex.search_zim("solar", drive_root=self.root)
        self.assertTrue(hits)
        self.assertEqual(hits[0]["zim"], "Kiwix/indexed.zim")
        self.assertEqual(hits[0]["path"], "solar")

    def test_indexless_zim_pdf_shelf_becomes_virtual_documents(self):
        self.update()
        zims = {z["rel_path"]: z for z in docsindex.list_zims(index_path=self.index)}
        self.assertFalse(zims["FieldOps/shelf.zim"]["has_index"])
        hits = docsindex.search("preheat dutch oven lid", index_path=self.index)
        self.assertTrue(any(h["path"] == "FieldOps/shelf.zim::files/manual.pdf" for h in hits), hits)
        self.assertEqual(hits[0]["corpus"], docsindex.ZIM_PDF_CORPUS)

    def test_read_zim_article(self):
        self.update()
        text = docsindex.read_zim_article("Kiwix/indexed.zim", "solar", drive_root=self.root)
        self.assertIsNotNone(text)
        self.assertIn("Solar still", text)


class TestAskDocsMechanics(BaseIndexCase):
    @classmethod
    def setUpClass(cls):
        import ask_docs

        cls.ask = ask_docs

    def test_retrieve_interleaves_sqlite_and_zim_by_rank(self):
        self.update()
        sources = self.ask.retrieve("solar still water purification", drive_root=self.root,
                                    index_path=self.index)
        self.assertGreaterEqual(len(sources), 2)
        self.assertEqual([s["n"] for s in sources[:2]], [1, 2])
        retrievers = {s["retriever"] for s in sources[:2]}
        self.assertEqual(retrievers, {"sqlite", "zim"})
        # every source carries text to quote against
        self.assertTrue(all(s["text"] for s in sources[:2]))

    def test_retrieve_respects_per_doc_budget(self):
        self.update()
        sources = self.ask.retrieve("water", drive_root=self.root, index_path=self.index,
                                    sql_docs=1, per_doc=1, use_zim=False)
        self.assertLessEqual(len(sources), 1)

    def test_prompt_budget_drops_lowest_ranked_excerpts(self):
        sources = [
            {"n": 1, "path": "a", "title": "", "heading": "", "page": None, "text": "alpha " * 50},
            {"n": 2, "path": "b", "title": "", "heading": "", "page": None, "text": "beta " * 2000},
        ]
        prompt, kept = self.ask.build_prompt("what?", sources, ctx=1100, answer_tokens=100,
                                             overhead_tokens=100)
        self.assertIsNotNone(prompt)
        self.assertEqual([s["path"] for s in kept], ["a"])
        self.assertIn("alpha", prompt)
        self.assertNotIn("beta", prompt)

    def test_prompt_truncates_when_even_first_excerpt_exceeds_budget(self):
        sources = [{"n": 1, "path": "a", "title": "", "heading": "", "page": None,
                    "text": "alpha " * 5000}]
        prompt, kept = self.ask.build_prompt("what?", sources, ctx=600, answer_tokens=100,
                                             overhead_tokens=100)
        self.assertIsNotNone(prompt)
        self.assertEqual(len(kept), 1)
        self.assertLess(len(prompt), 600 * 4)

    def test_prompt_has_quoted_citation_example(self):
        self.assertIn("Example:", self.ask.SYSTEM_RULES)
        self.assertIn('"two drops per litre"', self.ask.SYSTEM_RULES)
        sources = [{"n": 1, "path": "a", "title": "", "heading": "", "page": None, "text": "x"}]
        prompt, _kept = self.ask.build_prompt("q?", sources)
        self.assertIn('Example:', prompt)

    def test_reuses_confirmed_llama_server_and_parses_answer(self):
        import json
        import threading
        from http.server import BaseHTTPRequestHandler, HTTPServer

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                if self.path == "/v1/models":
                    body = json.dumps({"object": "list",
                                       "data": [{"id": "local-model", "object": "model"}]}).encode()
                    self.send_response(200)
                    self.send_header("Content-Type", "application/json")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                elif self.path == "/health":
                    body = b'{"status":"ok"}'
                    self.send_response(200)
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                else:
                    self.send_response(404)
                    self.end_headers()

            def do_POST(self):
                length = int(self.headers.get("Content-Length", "0"))
                self.rfile.read(length)
                payload = {"choices": [{"message": {"content": "answer text"}}]}
                body = json.dumps(payload).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        server = HTTPServer(("127.0.0.1", 0), Handler)
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            self.assertTrue(self.ask.is_live_llama_server(port))
            self.assertEqual(self.ask.resolve_port(port), (port, "reused"))
            state = self.ask.ensure_server(port, Path("missing-server.exe"), Path("missing.gguf"),
                                           ctx=2048)
            self.assertEqual(state, "reused")
            self.assertEqual(self.ask.chat_completion(port, "hello", max_tokens=16), "answer text")
            self.assertIsNone(self.ask._ACTIVE_CHILD)
        finally:
            server.shutdown()
            server.server_close()

    def test_health_only_server_is_not_reused(self):
        import json
        import threading
        from http.server import BaseHTTPRequestHandler, HTTPServer

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                if self.path == "/health":
                    self.send_response(200)
                    self.send_header("Content-Length", "2")
                    self.end_headers()
                    self.wfile.write(b"{}")
                else:
                    self.send_response(404)
                    self.end_headers()

        server = HTTPServer(("127.0.0.1", 0), Handler)
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            self.assertEqual(self.ask.llama_server_models(port), [])
            self.assertFalse(self.ask.is_live_llama_server(port))
            # an explicit port held by a non-llama server is refused, never reused
            with self.assertRaises(RuntimeError):
                self.ask.resolve_port(port)
            with self.assertRaises(RuntimeError):
                self.ask.resolve_port(port, reuse_server=True)
        finally:
            server.shutdown()
            server.server_close()

    def test_find_free_port_is_bindable(self):
        port = self.ask.find_free_port()
        self.assertGreater(port, 0)
        self.assertTrue(self.ask.port_is_free(port))

    def test_stop_active_child_reaps_process(self):
        import subprocess
        import time
        time_sleeper = [sys.executable, "-c", "import time; time.sleep(60)"]
        child = subprocess.Popen(time_sleeper, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.ask._ACTIVE_CHILD = child
        self.ask.stop_active_child()
        self.assertIsNone(self.ask._ACTIVE_CHILD)
        self.assertIsNotNone(child.poll(), "child process must be terminated")

    def test_strip_reasoning(self):
        self.assertEqual(self.ask.strip_reasoning("<think>hmm</think>The answer [1]."),
                         "The answer [1].")

    # -- --tools agentic loop ------------------------------------------------

    def _tool_server(self, replies):
        """Scripted llama-server stand-in; replies[0] answers the first POST, etc."""
        import json
        import threading
        from http.server import BaseHTTPRequestHandler, HTTPServer

        state = {"calls": [], "post": 0}

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                if self.path == "/v1/models":
                    body = json.dumps({"object": "list",
                                       "data": [{"id": "local-model", "object": "model"}]}).encode()
                    self.send_response(200)
                elif self.path == "/health":
                    body = b'{"status":"ok"}'
                    self.send_response(200)
                else:
                    self.send_response(404)
                    self.end_headers()
                    return
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def do_POST(self):
                length = int(self.headers.get("Content-Length", "0"))
                raw = self.rfile.read(length)
                try:
                    payload = json.loads(raw.decode("utf-8"))
                except ValueError:
                    payload = {}
                state["calls"].append(payload)
                index = min(state["post"], len(replies) - 1)
                state["post"] += 1
                reply = replies[index]
                status = 200
                if isinstance(reply, dict) and "__status__" in reply:
                    status = int(reply["__status__"])
                    body = str(reply.get("__body__") or "{}").encode()
                else:
                    body = json.dumps({"choices": [{"message": reply}]}).encode()
                self.send_response(status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

        server = HTTPServer(("127.0.0.1", 0), Handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        return server.server_address[1], state

    @staticmethod
    def _tool_call(call_id, name, arguments):
        return {"role": "assistant", "content": "", "tool_calls": [
            {"id": call_id, "type": "function",
             "function": {"name": name, "arguments": arguments}}]}

    def test_tool_session_tools_validate_and_accumulate_sources(self):
        self.update()
        session = self.ask.ToolSession(index_path=self.index, drive_root=self.root)
        first = session.search_docs("chlorine dose", limit=3)
        self.assertIn("[1]", first)
        # the preview is plain text: FTS5's [highlight] brackets must not reach the model
        self.assertNotIn("[", first.split("::", 1)[1])
        count = len(session.sources)
        self.assertGreaterEqual(count, 1)
        self.assertTrue(session.sources[0]["text"])
        # the same chunk is numbered once, not appended again
        session.search_docs("chlorine dose", limit=3)
        self.assertEqual(len(session.sources), count)
        text = session.read_doc("Docs/Water.html")
        self.assertIn("chlorine", text.lower())
        self.assertEqual(len(session.sources), count + 1)
        refused = session.read_doc("../outside.txt")
        self.assertTrue(refused.startswith("No indexed document"), refused)
        self.assertEqual(len(session.sources), count + 1)

        missing, failed = session.run("search_docs", '{"limit": 2}')
        self.assertTrue(failed)
        self.assertIn("missing", missing)
        bad_json, failed = session.run("search_docs", "{not json")
        self.assertTrue(failed)
        self.assertIn("malformed JSON", bad_json)
        unknown, failed = session.run("delete_index", "{}")
        self.assertTrue(failed)
        self.assertIn("unknown tool", unknown)
        clamped, failed = session.run("search_docs", '{"query": "chlorine", "limit": 999}')
        self.assertFalse(failed)
        self.assertTrue(clamped.startswith("["), clamped)

    def test_server_command_adds_jinja_only_for_tools(self):
        plain = self.ask.server_command(8123, "s.exe", "m.gguf", 8192)
        self.assertNotIn("--jinja", plain)
        tools = self.ask.server_command(8123, "s.exe", "m.gguf", 8192, gpu=True, tools=True)
        self.assertEqual(tools[-1], "--jinja")
        self.assertIn("-ngl", tools)

    def test_answer_with_tools_runs_loop_and_citation_check(self):
        self.update()
        hit = docsindex.search("chlorine", index_path=self.index, mode="lexical")[0]
        body = docsindex.chunk_by_ord(hit["path"], hit.get("ord", 0),
                                      index_path=self.index)["body"]
        quote = " ".join(body.split()[:10])
        self.assertGreaterEqual(len(quote), 20)
        final = 'Two drops per litre [1]: "%s".' % quote
        port, state = self._tool_server([
            self._tool_call("call_1", "search_docs", '{"query": "chlorine"}'),
            self._tool_call("call_2", "read_doc", '{"path": "%s"}' % hit["path"]),
            {"role": "assistant", "content": final},
        ])
        session = self.ask.ToolSession(index_path=self.index, drive_root=self.root, mode="lexical")
        answer, turns, notes = self.ask.answer_with_tools(port, "how much chlorine?", session,
                                                          max_turns=4)
        self.assertEqual(turns, 3)
        self.assertEqual(notes, [])
        self.assertEqual(answer, final)
        self.assertEqual(self.ask.check_answer(answer, session.sources), [])
        self.assertEqual(len(session.sources), 2)
        self.assertEqual([s["n"] for s in session.sources], [1, 2])
        self.assertEqual(len(state["calls"]), 3)
        tools = [tool["function"]["name"] for tool in state["calls"][0]["tools"]]
        self.assertEqual(tools, ["search_docs", "read_doc", "search_zim", "read_zim_article"])
        second = state["calls"][1]["messages"]
        self.assertEqual(second[0]["role"], "system")
        self.assertEqual(second[-1]["role"], "tool")
        self.assertIn("[1]", second[-1]["content"])

    def test_tool_loop_stops_at_max_turns_and_reports_bad_arguments(self):
        port, state = self._tool_server([
            self._tool_call("call_bad", "search_docs", "{not json"),
        ])
        self.update()
        session = self.ask.ToolSession(index_path=self.index, drive_root=self.root)
        answer, turns, notes = self.ask.answer_with_tools(port, "anything", session, max_turns=2)
        self.assertEqual(turns, 2)
        self.assertEqual(answer, "")
        self.assertTrue(any("malformed JSON" in note for note in notes), notes)
        self.assertTrue(any("max-turns 2" in note for note in notes), notes)
        self.assertTrue(any("tools disabled" in note for note in notes), notes)
        self.assertTrue(any("no final answer" in note for note in notes), notes)
        # two tool rounds + one forced answer request that is not offered the tools
        self.assertEqual(len(state["calls"]), 3)
        self.assertIn("tools", state["calls"][0])
        self.assertNotIn("tools", state["calls"][2])
        self.assertEqual(len(session.sources), 0)

    def test_tool_loop_handles_server_http_error_and_keeps_sources(self):
        self.update()
        port, state = self._tool_server([
            self._tool_call("call_1", "search_docs", '{"query": "chlorine"}'),
            {"__status__": 400, "__body__": '{"error": "context exceeded"}'},
        ])
        session = self.ask.ToolSession(index_path=self.index, drive_root=self.root, mode="lexical")
        answer, turns, notes = self.ask.answer_with_tools(port, "chlorine?", session, max_turns=4)
        self.assertEqual(turns, 2)
        self.assertEqual(answer, "")
        self.assertTrue(any("HTTP 400" in note for note in notes), notes)
        self.assertTrue(any("no final answer" in note for note in notes), notes)
        self.assertGreaterEqual(len(session.sources), 1)
        self.assertEqual(len(state["calls"]), 3)

    def test_main_tools_mode_prints_sources_and_citation_check(self):
        import json
        import tempfile
        self.update()
        hit = docsindex.search("chlorine", index_path=self.index, mode="lexical")[0]
        body = docsindex.chunk_by_ord(hit["path"], hit.get("ord", 0),
                                      index_path=self.index)["body"]
        quote = " ".join(body.split()[:10])
        final = 'Two drops per litre [1]: "%s".' % quote
        port, state = self._tool_server([
            self._tool_call("call_1", "search_docs", '{"query": "chlorine"}'),
            {"role": "assistant", "content": final},
        ])
        temp = tempfile.mkdtemp()
        try:
            model = Path(temp) / "fake.gguf"
            model.write_bytes(b"x")
            (Path(temp) / "llama-server.exe").write_bytes(b"x")
            buf = io.StringIO()
            with redirect_stdout(buf):
                code = self.ask.main(["--tools", "--reuse-server", "--port", str(port),
                                      "--model", str(model), "--llama-dir", temp,
                                      "--index", str(self.index), "--drive", str(self.root),
                                      "how much chlorine?"])
            output = buf.getvalue()
        finally:
            shutil.rmtree(temp, ignore_errors=True)
        self.assertEqual(code, 0, output)
        self.assertIn("Two drops per litre", output)
        self.assertIn("Sources", output)
        self.assertIn("Citation check: every citation quotes its source.", output)
        self.assertEqual(len(state["calls"]), 2)
        self.assertIsNone(self.ask._ACTIVE_CHILD)


class TestCitationCheck(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        import ask_docs  # imported lazily so a missing wrapper cannot hide docsindex failures

        cls.ask = ask_docs

    def test_valid_citation_with_quote(self):
        sources = [{"n": 1, "text": "The chlorine dose for clear water is two drops per litre."}]
        answer = 'Two drops per litre are needed [1]: "two drops per litre".'
        issues = self.ask.check_answer(answer, sources)
        self.assertEqual(issues, [])

    def test_unknown_citation_number(self):
        sources = [{"n": 1, "text": "Water needs chlorine."}]
        answer = 'Water needs chlorine [1] "needs chlorine" and more [9] "more".'
        issues = self.ask.check_answer(answer, sources)
        self.assertTrue(any("[9]" in issue for issue in issues), issues)

    def test_zero_citation_answer_flagged(self):
        sources = [{"n": 1, "text": "Water needs chlorine."}]
        issues = self.ask.check_answer("Water needs chlorine.", sources)
        self.assertTrue(any("cites no source" in issue for issue in issues), issues)

    def test_no_source_found_sentinel_is_not_flagged(self):
        sources = [{"n": 1, "text": "Water needs chlorine."}]
        self.assertEqual(self.ask.check_answer("NO_SOURCE_FOUND", sources), [])

    def test_citation_without_quote_flagged(self):
        sources = [{"n": 1, "text": "Water needs chlorine."}]
        issues = self.ask.check_answer("Water needs chlorine [1].", sources)
        self.assertTrue(any("has no quote" in issue for issue in issues), issues)

    def test_fabricated_quote_flagged(self):
        sources = [{"n": 1, "text": "Water needs chlorine."}]
        answer = 'Water needs chlorine [1]: "water is perfectly safe to drink untreated".'
        issues = self.ask.check_answer(answer, sources)
        self.assertTrue(any("not found" in issue for issue in issues), issues)

    def test_hyphenated_line_break_quote_matches(self):
        sources = [{"n": 1, "text": "Use sodium hypochlorite for disin-\nfection of water."}]
        answer = 'Use hypochlorite [1]: "for disinfection of water".'
        issues = self.ask.check_answer(answer, sources)
        self.assertEqual(issues, [])

    def test_punctuation_normalisation(self):
        sources = [{"n": 1,
                    "text": "Boil cloudy water for at least one minute \u2026 then cool it "
                            "\u2014 before drinking."}]
        answer = 'Boil first [1]: "for at least one minute ... then cool it - before drinking".'
        issues = self.ask.check_answer(answer, sources)
        self.assertEqual(issues, [])


class TestMcpServerTools(BaseIndexCase):
    @classmethod
    def setUpClass(cls):
        import importlib.util

        path = RAG_DIR / "mcp-docs-server.py"
        spec = importlib.util.spec_from_file_location("mcp_docs_server_under_test", path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        cls.mod = module

    def test_list_zims_empty_returns_text_tuple(self):
        empty_root = Path(self.temp) / "empty-drive"
        empty_root.mkdir()
        text, is_error = self.mod.call_tool(
            "list_zims", {}, index_path=Path(self.temp) / "missing.sqlite", drive_root=empty_root)
        self.assertEqual(text, "No ZIM archives registered yet.")
        self.assertIs(is_error, False)

    def test_drive_root_reaches_search_zim_and_read_zim_article(self):
        self.update()
        text, is_error = self.mod.call_tool(
            "search_zim", {"query": "solar"}, index_path=self.index, drive_root=self.root)
        self.assertFalse(is_error)
        self.assertIn("Kiwix/indexed.zim", text)
        text, is_error = self.mod.call_tool(
            "read_zim_article", {"zim": "Kiwix/indexed.zim", "path": "solar"},
            index_path=self.index, drive_root=self.root)
        self.assertFalse(is_error)
        self.assertIn("Solar still", text)

    def test_handle_message_passes_drive_root(self):
        self.update()
        response = self.mod.handle_message(
            {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
             "params": {"name": "list_zims", "arguments": {}}},
            index_path=self.index, drive_root=self.root)
        payload = response["result"]["content"][0]["text"]
        self.assertIn("Kiwix/indexed.zim", payload)

    def test_search_docs_mode_and_fallback_note(self):
        self.update()
        tools = {tool["name"]: tool for tool in self.mod.TOOLS}
        properties = tools["search_docs"]["inputSchema"]["properties"]
        self.assertIn("mode", properties)
        self.assertEqual(properties["mode"]["enum"], ["hybrid", "lexical", "vector"])
        text, is_error = self.mod.call_tool(
            "search_docs", {"query": "chlorine dose", "mode": "hybrid"},
            index_path=self.index, drive_root=self.root)
        self.assertFalse(is_error)
        self.assertIn("Docs/Water.html", text)
        self.assertIn("fell back to keyword results", text)
        text, is_error = self.mod.call_tool(
            "search_docs", {"query": "chlorine dose", "mode": "lexical"},
            index_path=self.index, drive_root=self.root)
        self.assertFalse(is_error)
        self.assertIn("Docs/Water.html", text)
        self.assertNotIn("fell back", text)

    def test_stats_format_includes_vector_line(self):
        self.update()
        formatted = self.mod.format_sources_list(docsindex.stats(self.index))
        self.assertIn("Vectors: none", formatted)
        line = self.mod.format_vectors_line({
            "present": True, "valid": True, "count": 5, "chunks": 10,
            "coverage_pct": 50.0, "dtype": "float16", "bytes": 1048576,
            "model_sha256": "f0b2fef9" + "0" * 56})
        self.assertIn("5 / 10 chunks", line)
        self.assertIn("50.0 %", line)
        self.assertIn("1.0 MB", line)
        self.assertIn("f0b2fef9", line)

    def test_cli_stats_prints_vectors_line(self):
        self.update()
        buf = io.StringIO()
        with redirect_stdout(buf):
            code = self.mod.main(["--stats", "--index", str(self.index)])
        self.assertEqual(code, 0)
        self.assertIn("Vectors:", buf.getvalue())


if __name__ == "__main__":
    unittest.main()
