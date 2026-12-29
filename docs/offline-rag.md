# Offline RAG: making the local model answer from the drive's documents

Status (2026-12-29): **PR 1 implemented** — every document format on the drive is
indexed and searchable offline, `ask_docs.py` answers from retrieved excerpts with a
`Sources` list and a citation check, and `llama.cpp` is extracted in place on the drive.
Hybrid (embedding) retrieval is **PR 2, gated on the measurements below**.

## 1. Problem

The local models (Qwen3.5-4B CPU, Gemma 4 12B GPU) are pure text-in/text-out. The drive
now holds 675 operator EPUB/MOBI books, two EMP PDFs, twelve PDFs inside the
`zimgit-medicine` ZIM and several other PDF shelves, plus 14 Kiwix ZIMs (123 GB, Wikipedia
118.7 GB). Before this work the SQLite index covered only the authored HTML/MD field
guides, the Dev reference and the RFCs (53 documents on the drive); the books, PDFs and
ZIMs were invisible to search, and nothing connected the model to the index at all.

## 2. Methods considered

| Method | What it does | Pros | Cons |
|---|---|---|---|
| **Lexical FTS5 BM25** (kept, PR 1) | stopword-stripped AND (OR fallback) over `porter unicode61` | stdlib-only, exact for names/numbers/cmdlets, incremental is trivial | misses paraphrase ("kill a hung process" vs `Stop-Process`) |
| **ZIM's own Xapian index** (kept, PR 1) | libzim `Searcher` at query time | reaches Wikipedia 118.7 GB and iFixit with **no** index build; snippets and titles | only the 10 indexed ZIMs; no semantic match |
| **Vector RAG** (PR 2) | embed chunks, cosine top-k | paraphrase recall | costs an embedding model, an embed pass, ~120–250 MB of vectors; exact tokens/numbers can be missed |
| **Hybrid RRF** (PR 2) | fuse BM25 and vector ranks | best recall; lexical still answers without a model | most moving parts |
| Cross-encoder rerank | rescore top ~20 | better precision | another model, slow on CPU — **not planned** |
| Agentic tool loop (`llama-server --jinja` tools) | model calls search/read itself | multi-hop | 4B models flub tool JSON; several LLM turns on CPU — **PR 2, on request** |
| Query expansion / HyDE | LLM rewrites the query then lexical search | closes the paraphrase gap with no embed model | an extra model call — **not planned** |
| Context stuffing | paste the whole document | exact | Qwen3.5-4B cannot hold a book; useless across 675 books |
| GraphRAG / fine-tune | — | — | build cost far beyond the hardware / stale on arrival |

**Decisions (operator):** PR 1 = lexical FTS5 (Porter-stemmed, stopword-stripped AND with
OR fallback) + ZIM query-time search; answer path = deterministic retrieve → prompt →
answer wrapper with a citation check. PR 2 = hybrid BM25 + `bge-small-en-v1.5` RRF, plus
an on-request agentic tool loop; **the vector storage design is deliberately not fixed
here** — it waits for the PR 1 measurements and a 100 k-row USB scan/embed spike.

### Citation verification (independent of retrieval)

The wrapper builds the `Sources` block from the retrieved excerpts, never from the model's
text, and checks: an `[n]` outside `1..N` (flagged), an answer with no citation unless it
is exactly `NO_SOURCE_FOUND` (flagged), an `[n]` with no quoted span in its sentence
(flagged), and any quote of 20+ characters not found in the cited chunk after
normalisation (whitespace, markup, case, curly quotes/dashes/ellipsis, de-hyphenated line
breaks) (flagged).

## 3. Schema v3 (`Dev\Reference\rag\docs-index.sqlite`)

- `documents(doc_id, rel_path UNIQUE, corpus, kind, title, size, mtime_ns, extractor,
  status, error, updated_at)` — `rel_path` is **drive-root-relative POSIX**
  (`Docs/Books/...`, `Dev/Reference/tldr/...`), so mounting the stick as another drive
  letter reuses the index with no re-index. `status` is `ok | empty | error`.
- `chunks(chunk_id, doc_id REFERENCES documents ON DELETE CASCADE, ord, heading, page,
  char_start, char_end, body)` — the text lives here, once.
- `chunks_fts USING fts5(heading, body, content='chunks', content_rowid='chunk_id',
  tokenize='porter unicode61')` — external-content FTS5 (no text duplication), kept in
  sync by insert/delete/update triggers.
- `zim_sources(rel_path, title, uuid, size, mtime_ns, has_index, articles, status, error)`.
- `meta(schema_version, last_scan_started, last_scan_ended)`.
- Index-less ZIM PDFs become virtual documents `<zim rel path>::<entry path>`
  (`kind = zim-pdf`, corpus `ZIM-PDF`, `page` per PDF page).

### Connection, lock, corruption rules

- `_connect()` always runs `PRAGMA foreign_keys = ON` (required for the cascade) and
  `PRAGMA busy_timeout=5000`; `PRAGMA quick_check` runs only in `--verify` and in the
  startup check, never on a read.
- Writers serialise with an **OS byte-range lock** on `docs-index.lock`
  (`msvcrt.locking` `LK_NBLCK`, `LK_UNLCK` on release) — the OS releases it when the
  process dies, so a crashed run or a USB stick moved between machines cannot leave a
  stale lock. Writers use `BEGIN IMMEDIATE`.
- **Corruption recovery** runs only under the writer lock and only for the SQLite
  malformed/corrupt signatures (`malformed`, `not a database`, `database disk image`);
  the database is moved to `docs-index.sqlite.corrupt` and rebuilt. `database is locked`
  is never treated as corruption (tested).
- The MCP server answers `initialize` immediately and runs the incremental scan in a
  daemon thread. Blocking ingest exists only in `--update-index`,
  `--rebuild-index` and `Update-DocsIndex.cmd`.

## 4. Extractors

| Format | Extractor | Dependency |
|---|---|---|
| `.md .rst .txt .html .htm` | built-in (HTML → text, h1–h3 kept as headings) | stdlib |
| `.epub` | stdlib `zipfile` → `container.xml` → OPF spine order → HTML → text | stdlib |
| `.mobi` | stdlib PalmDOC decoder (compression 0/1/2, encryption 0; HUFF/CDIC or DRM → `error` row) | stdlib |
| `.pdf` | `pypdf` per page (page number recorded for citations) | vendored `pypdf` 7.4.2 |
| indexed `.zim` | libzim `Searcher` at query time (no article copy) | vendored `libzim` 4.1.0 |
| index-less `.zim` | walk entries, extract `application/pdf` items, feed the PDF extractor | vendored `libzim` + `pypdf` |

Vendored wheels live in `Dev\Reference\rag\vendor\` (`EMERGENC_VENDOR_DIR` overrides);
`docsindex.py` adds that folder to `sys.path` (and the DLL search path). The manifest
items `dev-rag-vendor-libzim` and `dev-rag-vendor-pypdf` are hash-pinned
`installType: zip` + `targetFolder: Reference/rag/vendor` + `sharedTarget: true`.

## 5. Task 0 spike (2026-12-29)

- `libzim` 4.1.0 `cp311-abi3` wheel and `pypdf` 7.4.2 import on the drive's **portable
  Python 3.15.3** (extracted from `python-3.15.3-amd64.zip`); no `add_dll_directory` was
  needed but the module calls it when the API exists.
- `libzim` `Searcher` on `FieldOps\nhs.uk_en_medicines_2026-09b.zim`: 69 matches for
  `aspirin`; result fields are title, path and an HTML snippet (no score).
- `pypdf` on the two EMP PDFs: 133 pages / 320,443 characters (no empty page) and 208
  pages / 653,531 characters (9 empty pages) in 7.2 s and 2.0 s.
- MIME census of the four index-less ZIMs: `zimgit-medicine` 12, `zimgit-water` 7,
  `zimgit-food-preparation` 17, `usda-2015` 8 `application/pdf` entries — the "PDF shelf"
  premise holds.
- Wheel unpacking: `Expand-Archive` refuses `.whl`, so the installer treats the wheels as
  `zip` (7z/`Expand-Archive` work on the zip container); a wheel has no single top-level
  root, so `stripRoot` is a no-op and `sharedTarget: true` merges both wheels into
  `vendor/`. Verified with `Update-EmergenCPortableTools.ps1` against a scratch
  destination: `vendor\libzim.pyd`, the ICU DLLs, `vendor\libzim\`, `vendor\pypdf\` land
  correctly and import on 3.15.3.
- MOBI census: of the 315 books on the drive, 312 are PalmDOC (compression 2), 2
  uncompressed (1), 1 declares `numrec=0` (all-zero header) and 1 decodes to less than
  half its declared text length; extra-record-data flags are 0 on all 314 readable books.

## 6. PR 1 results on the drive (Task 7, 2026-12-29)

Measured with `mcp-docs-server.py --update-index` / `--stats` / `--verify` on `D:\`, using
the drive's portable Python 3.15.3 and the vendored wheels in `D:\Dev\Reference\rag\vendor`.

- **Index:** 775 documents, 94,291 chunks, 2 errors, 2 empty; `docs-index.sqlite` is
  305 MB. `--verify`: `quick_check ok`.
- **Per corpus (documents / chunks / errors / empty):**

  | Corpus | Documents | Chunks | Errors | Empty |
  |---|---:|---:|---:|---:|
  | Books | 675 | 83,121 | 2 | 1 |
  | ZIM-PDF | 44 | 7,196 | 0 | 1 |
  | rfc | 26 | 2,969 | 0 | 0 |
  | FieldOps | 8 | 767 | 0 | 0 |
  | Docs | 5 | 49 | 0 | 0 |
  | Bench / Comms / Mobility / Power / Printing / Recovery | 16 | 239 | 0 | 0 |

  The 2 Book errors are the two damaged MOBI files found in Task 0 (one declares
  `numrec=0`; one decodes to under half its declared text length); the 2 empty documents
  are one EPUB with no extractable text and one image-only PDF. Error rows are retried on
  every scan, so a scan reports them (and only them) as `updated`.
- **ZIM sources:** 14 registered — 10 indexed (Wikipedia 21,673,012 articles, iFixit
  103,480, the seven Stack Exchange ZIMs, NHS Medicines 1,347) and the 4 PDF shelves
  classified as `no index` (they declare a full-text index that is an empty stub and have
  no title index, so `has_index` requires **both** `has_fulltext_index` and
  `has_title_index`). `search_zim "faraday cage"` on the Wikipedia ZIM returns the
  `Faraday_cage` article in 0.6 s; iFixit `battery replacement` in 0.2 s.
- **Second `--update-index`:** 0 added, 0 removed, 729 unchanged, 2 updated (the two
  error rows), 14 ZIMs unchanged — 0.6 s.
- **Root-rename check:** `subst X: D:\` then `--update-index --drive X:\` → 0 added,
  0 removed, 729 unchanged (the drive-root-relative paths are reused as-is).
- **Query samples:** `--search "water treatment chlorine dose"` → `FieldOps/Water-Treatment.html`
  first; `"sourdough starter rye flour"` → an EPUB book first; `"rabbit field dressing"` →
  an EPUB first; `"boiling water canner canning"` → `FieldOps/usda-2015...zim::files/GUIDE01_HomeCan_rev0715.pdf [p. 17]`.
- **End-to-end ask (`ask_docs.py`, CPU Qwen3.5-4B, `--port 8091`, `--ctx 4096`):** for
  "How much chlorine per litre for clear water?" the wrapper retrieved 6 sources
  (ZIM-PDF shelf, outdoors Stack Exchange, two EPUB books, Wikipedia), started and then
  stopped `D:\AI\llama.cpp\cpu\llama-server.exe`, and printed the model's answer with
  citation `[3]`; the citation check **flagged `⚠ [3] has no quote`** because the small
  model did not quote the source — the check works as intended.
  One runtime finding: Qwen3.5 spends its whole answer budget inside `<think>` and returns
  empty `content` unless `chat_template_kwargs: {"enable_thinking": false}` is sent; the
  wrapper sends that flag.

### PR 1 measurement gate (drives PR 2)

- **bge token lengths** over a 165-chunk sample (150 random + the 15 longest chunks),
  measured with `llama-tokenize.exe -m bge-small-en-v1.5-f16.gguf --stdin --ids`:
  min 3, **p50 436, p90 673, p99 1,896, max 5,453**; **30 of 165 chunks (18.2 %) exceed
  bge's 512-token limit**. The 1,800-character chunk size therefore does **not** fit
  bge-small-en-v1.5; PR 2 must split chunks over 512 bge tokens (or drop the chunk size)
  before embedding.
- **Porter-stemmed stopword-stripped AND-with-OR-fallback vs the old `unicode61` OR**
  on a fixed 14-query set (expected source per query, both paths evaluated on the same
  94,291 chunks):

  | Metric | old `unicode61` OR | new `porter` AND→OR |
  |---|---:|---:|
  | hit@1 | 4 / 14 | 3 / 14 |
  | hit@3 | 7 / 14 | 5 / 14 |

  The new query builder did **not** beat the old one on this set. The failures are
  instructive: with 675 books in the corpus, a query whose terms are split across a guide
  and a book (`"how to disinfect water with chlorine"`, `"first aid burn treatment"`)
  matches books first under both paths, and the AND requirement drops a valid guide hit
  whenever one query term is absent from the guide's text (`obd-ii diagnostic code`,
  `rabbit field dressing belly`, `ham antenna length calculator`, `solar panel battery
  sizing` — all hit@3 under the old OR path, not under AND). The one clear new win is
  `canning low acid food pressure canner` (hit@3). This is a retrieval-quality question
  for PR 2: the hybrid RRF benchmark below will evaluate lexical (OR-primary vs AND→OR)
  against the same 14 queries before any mode becomes the default.

## 7. PR 2 plan (gated)

1. 100 k-row USB spike: insert 100 k synthetic chunks and embed them on the real exFAT
   drive with `llama-server --embeddings` (loopback only); record scan and embed
   throughput. (The Task 7 numbers above are the input to this spike: 18.2 % of chunks
   exceed bge's 512-token limit, so plan for splitting before embedding.)
2. Design the vector storage from those numbers (dimension 384, float16/float32, table
   layout, same SQLite file or a sidecar) — not before.
3. Implement: `ai-embed-model` pin (`bge-small-en-v1.5-f16.gguf`, 67 MB, MIT; sha256
   `f0b2fef971e8366438bfd2d9aefea1b0115919389448806d290237f638bae999`), `--embed`
   (chunks over 512 bge tokens split; **0 token-overflow failures**),
   `search_docs(mode=hybrid)` with RRF, `--stats` embedding coverage, lexical fallback
   when the model is absent, and the on-request agentic tool loop (`ask_docs.py --tools`,
   `llama-server --jinja`).
4. Check: the same fixed 14-query benchmark run in lexical (OR-primary and AND→OR) and
   hybrid modes — hybrid must beat lexical on the paraphrase subset, every query within a
   latency ceiling set from the spike, and 0 chunks over the token limit; lexical still
   works with the model renamed away.

## 8. Verification

Unit suite (in-code fixtures: EPUB zip, PalmDOC MOBI, text PDF, image-only 0-text PDF and
a tiny ZIM written with `libzim.writer`; dependency tests fail rather than skip when a
vendored wheel is missing):

```powershell
C:\Python314\python.exe -m unittest discover -s C:\projects\EmergenC\content\Dev\Reference\rag\tests -v
$env:EMERGENC_VENDOR_DIR = 'C:\rag-spike\vendor'
C:\rag-spike\python\python.exe -m unittest discover -s C:\projects\EmergenC\content\Dev\Reference\rag\tests -v
```

Drive smoke:

```powershell
D:\Dev\Start-DevShell.cmd
python D:\Dev\Reference\rag\mcp-docs-server.py --update-index
python D:\Dev\Reference\rag\mcp-docs-server.py --stats
python D:\Dev\Reference\rag\mcp-docs-server.py --verify
python D:\Dev\Reference\rag\ask_docs.py --sources-only "sourdough starter"
```

Negative paths covered by the suite: empty/punctuation query; natural-language query not
flooded by stopwords and AND→OR fallback; path traversal refused; wrong-format file
recorded as `error` and isolated; encrypted MOBI → error; 0-text scanned PDF → `empty`,
no chunks; unchanged rescan is a no-op; changed file replaces chunks; deleted file leaves
`chunks` and `chunks_fts` empty; schema bump rebuilds; corrupt DB moved to `.corrupt` and
rebuilt; a locked DB is never renamed; the writer lock held elsewhere makes the second
writer skip; 0-text document not searchable; embedded ZIM PDF becomes a virtual document;
citation check flags unknown `[n]`, zero-citation answers, missing quotes, fabricated
quotes, and accepts de-hyphenated and curly-punctuation quotes; `ask_docs` reuses a
healthy server and reaps a started child.
