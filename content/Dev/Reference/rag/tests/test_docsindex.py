#!/usr/bin/env python3
"""Unit tests for the EmergenC offline docs index (docsindex.py) and ask_docs citation check.

Run from the repo root (host Python 3.14) or with the drive's portable 3.15.3:

    python -m unittest discover -s content/Dev/Reference/rag/tests -v

Fixtures are built in code (EPUB zip, PalmDOC MOBI, text PDF, image-only 0-text PDF,
tiny ZIM written with libzim.writer) so the suite needs no drive and no network.
The dependency tests FAIL (never skip) when the vendored libzim / pypdf wheels are
missing; set EMERGENC_VENDOR_DIR to a scratch vendor folder to point them elsewhere.
"""

from __future__ import annotations

import io
import os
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
if "EMERGENC_VENDOR_DIR" not in os.environ:
    os.environ["EMERGENC_VENDOR_DIR"] = str(RAG_DIR / "vendor")

import docsindex  # noqa: E402
import benchmark  # noqa: E402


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


if __name__ == "__main__":
    unittest.main()
