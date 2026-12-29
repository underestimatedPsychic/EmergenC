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

## 6. PR 1 results on the drive (2026-12-29)

Measured on `D:\` using the vendored wheels in `D:\Dev\Reference\rag\vendor` (the drive's
portable Python 3.15.3 was used in Task 0; the same code runs on the host's 3.14 against the
same vendor folder).

### 6.1 Chunk-size audit and hard split cap

Before the fix the index had 94,291 chunks built with an 1,800-character threshold checked
only after appending a line, so a long line or an unclosed block could blow past it:

| Measure | Before (94,291 chunks) | After re-chunk (152,786 chunks) | After Dev refs (189,353 chunks) |
|---|---:|---:|---:|
| min chars | 1 | 1 | 1 |
| p50 chars | 1,850 | 1,139 | 1,105 |
| p90 chars | 2,178 | 1,284 | 1,282 |
| p99 chars | 2,719 | 1,298 | 1,298 |
| max chars | 25,620 (EPUB unbroken block) | 1,300 | 1,300 |
| chunks over 1,300 chars | 73,106 | 0 | 0 |

`docsindex.chunk_document` now flushes before a line would exceed `MAX_CHUNK_CHARS = 1300`,
and `split_oversize` splits any remaining block at a newline in the second half of the
window, else at a space/tab/hyphen boundary in that half, else by a hard cut at the cap.
`EXTRACTOR_VERSION` was bumped 3.0 -> 3.1 so the next `--update-index` re-extracted every
document (the ZIM-PDF virtual docs included); index size grew 305 MB -> 413 MB after the
re-chunk, and is 452.6 MB (474,619,904 bytes) at 189,353 chunks once the Dev references
were extracted and indexed (section 6.3); `--verify` still reports `quick_check ok`.

**bge token overflow after the cap** (165-chunk sample = 150 random + the 15 longest, tokenized
with `Llama-tokenize.exe -m bge-small-en-v1.5-f16.gguf --stdin --ids`):

| Sample | p50 tokens | p90 tokens | p99 tokens | max tokens | over 512 tokens |
|---|---:|---:|---:|---:|---:|
| before cap (1,800-char chunks) | 436 | 673 | 1,896 | 5,453 | 30 / 165 (18.2 %) |
| after cap (1,300-char chunks) | 256 | 307 | 399 | 412 | **0 / 165 (0.0 %)** |

The 512-token overflow measured before the cap is gone in this sample, but the sample
cannot prove every chunk fits: it is 150 random chunks plus the 15 longest by character,
and dense text (tables, RFCs, OBD-II code lists, code snippets) can still tokenize at
~2 characters/token (~650 bge tokens at the 1,300-character cap). PR 2's `--embed` keeps
a defensive split/truncate guard for any body over the token limit and reports an
overflow count; the target is still 0.

### 6.2 Lexical recall benchmark — un-confounded

The earlier 14-query labels were wrong for 5 queries (they named a guide that does not
contain the query's words: `Water-Treatment.html` has no "treating"/"wilderness", the
`Bench` guides have no "brazing"/"aluminum", `Antenna-Calculator.html` has no "ham", the
`Power` guides have no "amperage", and the `sourdough`/`99 percent` guides do not hold all
terms). That benchmark compared a `unicode61` raw-OR path with a `porter` stopword-AND path,
confounding tokenizer + term preparation + builder. The new benchmark is
`content/Dev/Reference/rag/benchmark.py` (fixed 14 queries, multi-document target sets where
every target was verified to contain the query terms somewhere in its text), run on the
re-chunked 152,786-chunk index with all five controlled variants:

| Builder | hit@1 | hit@3 | hit@5 | hit@10 | MRR@5 | gold docs in top-5 |
|---|---:|---:|---:|---:|---:|---:|
| `unicode61` OR, all tokens (old default) | 10/14 | 12/14 | 13/14 | 13/14 | 0.792 | 32 |
| `unicode61` OR, stopwords stripped | 10/14 | 12/14 | 12/14 | 13/14 | 0.774 | 31 |
| `porter` OR, stopwords stripped | 12/14 | 13/14 | 13/14 | 13/14 | 0.893 | 35 |
| `porter` AND only (the regressed auto mode) | 11/14 | 12/14 | 12/14 | 12/14 | 0.821 | 25 |
| **`porter` AND backfilled with OR** (shipped) | **12/14** | **13/14** | **13/14** | **13/14** | **0.893** | **35** |

Decision: **ship `porter` AND backfilled with OR**. `docsindex.search(mode="auto")` runs the
stopword-stripped `porter` AND query, then the same terms as OR, skipping chunk ids already
returned, until `limit` rows are filled (`match_mode` is `and` for the first block, `or` for
the backfill). This is the best or equal-best row on hit@1/3/5/MRR and gold-in-top-5 (35, tied
with porter-OR), and it never lets a single noisy AND hit suppress the higher-scoring partial
matches (`porter` AND-only falls to 11/14 hit@1 and 25 gold-in-top-5 because sourdough and
`99 percent` have no AND chunk). `porter` OR alone ties the headline numbers but has one fewer
gold document in the top-10 (41 vs 42). Query 14 (`99 percent rubbing alcohol disinfect`) has
no target in the top-10 under any builder — recorded for the PR 2 hybrid benchmark. Re-run
after the Dev references were extracted (189,353-chunk index, 2026-12-29): every number in
the table above is unchanged, so the shipped builder is stable across the corpus growth.

**Paraphrase set (PR 2's gate).** A second, separate 10-query set in `benchmark.py` writes
each question in different vocabulary from the answer document. Every target was checked with
`--verify-paraphrase`: shared `porter` terms per target are 0–2 out of 3–6 query terms
(one target shares none; e.g. `swallowed something toxic` → `FirstAidCards.html` 0/3,
`stop a frozen application` → `taskkill.md` 0/3, `watch a log file update live` →
`tldr tail.md` 1/5). Lexical results on the 189,353-chunk index:

| Builder | hit@1 | hit@3 | hit@5 | hit@10 | MRR@5 |
|---|---:|---:|---:|---:|---:|
| all five lexical builders | 0/10 | 0/10 | 0/10 | **0/10** | 0.000 |

With the shipped builder at `limit=50`, only 1 of the 10 targets appears at all (rank 33,
`filtering river sludge through cloth`); the other 9 are outside the top 50. This is the
baseline a hybrid (BM25 + `bge-small-en-v1.5`) search must beat in PR 2; the 14-query lexical
set stays as the exact/lexical regression check (the lexical rows must not fall below
12/14 hit@1, 13/14 hit@5, 0.893 MRR@5).

### 6.3 Index, ZIM and query results

- **Index:** 9,602 documents, 189,353 chunks, 2 errors, 2 empty; `docs-index.sqlite` 452.6 MB
  (474,619,904 bytes); `--verify`: `quick_check ok`.

  | Corpus | Documents | Chunks | Errors | Empty |
  |---|---:|---:|---:|---:|
  | Books | 675 | 137,882 | 2 | 1 |
  | Python-Doc | 557 | 14,805 | 0 | 0 |
  | PowerShell-docs | 483 | 13,831 | 0 | 0 |
  | ZIM-PDF | 44 | 9,392 | 0 | 1 |
  | tldr | 7,787 | 7,931 | 0 | 0 |
  | rfc | 26 | 4,267 | 0 | 0 |
  | FieldOps | 8 | 990 | 0 | 0 |
  | Docs | 5 | 50 | 0 | 0 |
  | Bench / Comms / Mobility / Power / Printing / Recovery | 17 | 205 | 0 | 0 |

  The 2 Book errors are the two damaged MOBI files (one declares `numrec=0`; one decodes to
  under half its declared text length); the 2 empty documents are one EPUB with no text and
  one image-only PDF. Error rows are retried on every scan.
- **ZIM sources:** 14 — 10 indexed (Wikipedia 21,673,012 articles, iFixit 103,480, seven Stack
  Exchange ZIMs, NHS Medicines 1,347) and 4 PDF shelves (`has_index` requires both
  `has_fulltext_index` and `has_title_index`; the four zimgit/usda ZIMs have an empty fulltext
  stub and no title index). Wikipedia `faraday cage` search: 0.6 s; iFixit `battery replacement`: 0.2 s.
- **Second `--update-index`:** 0 added / 0 removed / 9,556 unchanged / 2 retried error rows,
  14 ZIMs unchanged, still 189,353 chunks after the Dev-reference ingest (reported in
  milliseconds; the ZIM-PDF virtual docs are not rewritten by a normal scan). Before the Dev
  references were added, the same no-op check on the 152,786-chunk index returned 0 added /
  0 removed / 729 unchanged / 2 retried error rows, still 152,786 chunks (0.6 s); `subst X: D:\`
  + `--drive X:\` gave the same result (root-rename portability).
- **Live `ask_docs` checks** (2026-12-29, after the cap rebuild):
  - **CUDA + Gemma 4 12B (`--gpu`):** started `D:\AI\llama.cpp\cuda\llama-server.exe` on an
    automatically chosen free loopback port **56544** (port 8080 was held by a non-llama HTTP
    server whose `/v1/models` returned 404, so it was not reused), answered "How much chlorine
    per litre for clear water?" with a quoted `[3]` citation, citation check passed, exit 0.
    Gemma takes ~2 min to load from the USB drive (one run timed out at 120 s; the default
    startup timeout is now 600 s).
  - **CPU Qwen3.5-4B** reusing a live server started manually on port 8097 — every call
    printed `Reusing llama-server on port 8097 (model local-model)` (confirmed through
    `/v1/models`):
    - **EPUB:** "How do I size a solar battery bank for a small cabin?" — sources `[3]`
      (`Living Off the Grid...epub`) and `[7]` (`Solar Electricity Handbook...epub`), answer
      cited both; the citation check flagged `⚠ [3] has no quote` / `⚠ [7] has no quote`
      (the model paraphrased without quoting) and exited 1 — the check works.
    - **PDF:** "What does the CISA EMP guideline say to do with the antenna feed?" — quoted
      `cisa-emp-protection-resilience-guidelines-2019.pdf [p. 68]` as `[4]`; check passed, exit 0.
    - **ZIM:** "What is the history of the Faraday cage?" with `--zims wikipedia` — quoted
      `Kiwix/wikipedia_en_all_maxi_2026-08.zim::Faraday_cage` as `[2]`; check passed, exit 0.
    - **Unanswerable:** "Who won the 2026 FIFA World Cup final?" — replied `NO_SOURCE_FOUND`
      (exit 0, nothing invented); 5 low-relevance sources were still printed for audit.
- **Other fixes (this round):**
  - `mcp-docs-server.py` `list_zims` returned a bare string when the list was empty, which
    would break `text, is_error = call_tool(...)`; it now returns
    `("No ZIM archives registered yet.", False)`. A unit test covers it.
  - `--drive` is wired: `serve(index_path, drive_root)` -> `start_background_scan(drive_root=)`
    and `handle_message(..., drive_root=)` -> `call_tool(..., drive_root=)` -> `search_zim`,
    `read_zim_article`, `list_zims`, `read_doc`. Covered by
    `test_drive_root_reaches_search_zim_and_read_zim_article` and
    `test_handle_message_passes_drive_root`.
  - `Extract-LlamaCpp.cmd` now checks `if errorlevel 1 exit /b 1` after every `call :extract`
    (verified with a bad zip: script prints the failure and exits 1).
  - `ask_docs.py` port policy: `--port` defaults to auto — a `--port`/default port is reused
    only when `GET /v1/models` returns a model list (a real llama-server); a port occupied by
    anything else is refused (explicit `--port`) or avoided (auto picks a free loopback port).
    `--reuse-server` requires a live server. A 1-line quoted-citation example was added to
    the prompt (`Example: Two drops per litre are enough for clear water [2]: "two drops per litre".`).
- **Payload staging/install check (scratch dirs):**
  `scripts\Get-EmergenCPayload.ps1 -ItemId dev-rag-vendor-libzim,dev-rag-vendor-pypdf -Download
  -Destination C:\rag-bench\payload-stage` → both `Downloaded` (15.3 MB and 0.4 MB,
  SHA-256 verified). A 2-item subset of the real manifest installed with
  `Update-EmergenCPortableTools.ps1 -Folder Dev -Apply -Destination C:\rag-bench\scratch-drive\Dev`
  → both `Extracted` into `Reference\rag\vendor` (`libzim.pyd`, ICU DLLs, `libzim\`,
  `pypdf\`); `import libzim, pypdf` succeeded with `EMERGENC_VENDOR_DIR` pointing there.
- **Dev reference (tldr / PowerShell-docs / Python-Doc) — extracted and indexed 2026-12-29:**
  the three archives were on `D:\Dev\Reference` but the Dev tool installer had only been
  applied to a host scratch folder (`C:\ec-dev-test`), never to `D:\Dev`, so the target
  folders `tldr\`, `PowerShell-docs\`, `Python-Doc\` did not exist; `iter_corpus_files`
  skipped those missing roots and the index had 775 documents = Books 675 + ZIM-PDF 44 +
  rfc 26 + FieldOps 8 + Docs 5 + 17 documents in six small corpora. Running
  `Update-EmergenCPortableTools.ps1 -Destination D:\Dev -Folder Dev -Apply` (all archives
  already in the verified `payload\cache`, no downloads) extracted all 19 Dev items
  (`Extracted`, `tools-manifest.json` written; `D:\Dev\Python\python.exe` is 3.15.3 with
  SQLite FTS5; the seeded VS Code `data\` files survive), so `Update-DocsIndex.cmd` and
  `Ask-Docs.cmd` now find portable Python offline without `%EMERGENC_PYTHON%`. The next
  `--update-index` (run with the drive's portable Python) added 8,827 documents:
  9,602 documents / 189,353 chunks = tldr 7,787 docs + Python-Doc 557 + PowerShell-docs 483
  on top of the previous 775. The 60-test suite passes on `D:\Dev\Python\python.exe`.

### 6.4 PR 1 measurement gate (drives PR 2)

- **bge token lengths after the cap** (165-chunk sample, bge's own GGUF tokenizer):
  p50 256, p90 307, p99 399, max 412; **0 of 165 chunks exceed 512 tokens** (was 30/165,
  18.2 %, before the cap). The sample was 150 random chunks plus the 15 longest by
  character on the 152,786-chunk index, so it is not proof that every dense chunk fits;
  PR 2 keeps a defensive split/truncate guard.
- **Lexical benchmark** (final, table in 6.2): the shipped `porter` AND→OR-backfill builder
  leads on hit@1 (12/14 vs 10/14 old) and MRR@5 (0.893 vs 0.792) and matches or beats the old
  builder on every other column except hit@5 (13/14 vs 13/14 tie) and the 14th query; see 6.2.
- **Paraphrase benchmark** (new, table in 6.2): all five lexical builders score 0/10 at
  hit@10 (MRR@5 0.000) on the 10-query set; the shipped builder finds 1 of the 10 targets in
  its top 50. This is the bar hybrid search has to clear.

## 7. PR 2 plan (gated)

1. 100 k-row USB spike: insert 100 k synthetic chunks and embed them on the real exFAT
   drive with `llama-server --embeddings` (loopback only); record scan and embed
   throughput. Size the spike from the 189,353-chunk index (152,786 before the Dev
   references; +36,567 chunks, +24 %). Include the code-heavy corpora when measuring
   the defensive 512-token tokenization behaviour: PowerShell-docs (483 docs / 13,831
   chunks) and Python-Doc (557 docs / 14,805 chunks), alongside RFCs and the OBD-II
   code tables — these tokenize densest and are the reason the split guard stays.
2. Design the vector storage from those numbers (dimension 384, float16/float32, table
   layout, same SQLite file or a sidecar) — not before.
3. Implement: `ai-embed-model` pin (`bge-small-en-v1.5-f16.gguf`, 67 MB, MIT; sha256
   `f0b2fef971e8366438bfd2d9aefea1b0115919389448806d290237f638bae999`), `--embed`
   (keep a defensive split/truncate guard for dense text over the token limit and report
   the overflow count; target 0), `search_docs(mode=hybrid)` with RRF, `--stats` embedding
   coverage, lexical fallback when the model is absent, and the on-request agentic tool
   loop (`ask_docs.py --tools`, `llama-server --jinja`).
4. Check: `benchmark.py` in both sets and both modes — hybrid must beat the lexical
   baseline on the 10-query paraphrase set (all five lexical builders are 0/10 at hit@10)
   while the 14-query lexical set stays at or above 12/14 hit@1, 13/14 hit@5 and 0.893
   MRR@5; every query within a latency ceiling set from the spike, 0 chunks over the
   token limit / 0 embed overflows; lexical still works with the model renamed away.
5. Paraphrase-set grading note (PR 2 eval): the paraphrase targets are currently a single
   authored guide per query (e.g. `FirstAidCards.html`, `Water-Treatment.html`), but
   hybrid search over 189k chunks may legitimately return a medical/water PDF from the
   ZIM-PDF shelves or a prepper book above the HTML card. Inspect the top-5 hits for each
   paraphrase query and record valid alternate sources (or add them as accepted targets);
   do not count a valid alternate source as a miss.

## 8. Verification

Unit suite (in-code fixtures: EPUB zip, PalmDOC MOBI, text PDF, image-only 0-text PDF and
a tiny ZIM written with `libzim.writer`; dependency tests fail rather than skip when a
vendored wheel is missing).  The vendor folder used on the drive is
`D:\Dev\Reference\rag\vendor`:

```powershell
$env:EMERGENC_VENDOR_DIR = 'D:\Dev\Reference\rag\vendor'
C:\Python314\python.exe -m unittest discover -s C:\projects\EmergenC\content\Dev\Reference\rag\tests -v
```

The same suite passed on the drive's portable Python 3.15.3 (60 tests, ~20 s) after the Dev
tools were extracted to `D:\Dev\Python\python.exe` (2026-12-29).

Benchmark (build a scratch FTS pair, then run the lexical and paraphrase sets):

```powershell
$env:EMERGENC_VENDOR_DIR = 'D:\Dev\Reference\rag\vendor'
C:\Python314\python.exe content\Dev\Reference\rag\benchmark.py --index D:\Dev\Reference\rag\docs-index.sqlite --make-bench --bench C:\rag-bench\bench.sqlite
C:\Python314\python.exe content\Dev\Reference\rag\benchmark.py --index C:\rag-bench\bench.sqlite
C:\Python314\python.exe content\Dev\Reference\rag\benchmark.py --index C:\rag-bench\bench.sqlite --set paraphrase --verify-paraphrase
```

`--set lexical|paraphrase|all` selects the query set (default `all`; the marker
`== lexical set (14 queries) ==` / `== paraphrase set (10 queries) ==` heads each table).
Against a real `docs-index.sqlite` the script exits 2 with a message to build the scratch
pair first (the `u61_bench` / `porter_bench` FTS tables are the benchmark's controlled
tokenizer comparison).

Drive smoke:

```powershell
D:\Dev\Start-DevShell.cmd
python D:\Dev\Reference\rag\mcp-docs-server.py --update-index
python D:\Dev\Reference\rag\mcp-docs-server.py --stats
python D:\Dev\Reference\rag\mcp-docs-server.py --verify
python D:\Dev\Reference\rag\ask_docs.py --sources-only "sourdough starter"
```

Negative paths covered by the suite: empty/punctuation query; natural-language query not
flooded by stopwords; `mode=auto` AND-first + OR backfill (and that a single AND hit does
not hide the OR-only partial match); explicit `mode=and`/`mode=or`; path traversal refused;
wrong-format file recorded as `error` and isolated; encrypted MOBI → error; 0-text scanned
PDF → `empty`, no chunks; unchanged rescan is a no-op; changed file replaces chunks;
deleted file leaves `chunks` and `chunks_fts` empty; schema bump rebuilds; corrupt DB moved
to `.corrupt` and rebuilt; a locked DB is never renamed; the writer lock held elsewhere
makes the second writer skip; 0-text document not searchable; embedded ZIM PDF becomes a
virtual document; the hard chunk cap splits word and unbroken blocks (every chunk ≤ 1300
chars); the prompt carries the quoted-citation example; citation check flags unknown `[n]`,
zero-citation answers, missing quotes, fabricated quotes and accepts de-hyphenated and
curly-punctuation quotes; a server that answers `/health` but has no `/v1/models` model
list is never reused; a confirmed llama-server is reused; `find_free_port` returns a
bindable port; `ask_docs` reaps a started child; `mcp-docs-server.list_zims` returns a
`(text, False)` tuple when empty; `--drive` reaches `search_zim` / `read_zim_article` /
`list_zims` through `handle_message` and `serve`.
