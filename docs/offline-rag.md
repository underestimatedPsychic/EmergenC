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

Vendored wheels live in `Dev\Reference\rag\vendor\` (`SURVIVALONASTICK_VENDOR_DIR` overrides);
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
  `vendor/`. Verified with `Update-SurvivalOnAStickPortableTools.ps1` against a scratch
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
`filtering river sludge through cloth`); the other 9 are outside the top 50. Each paraphrase
query also declares `alternates` (other guides, ZIM-PDF volumes or books accepted as valid
sources; listed in `benchmark.py` before any hybrid evaluation). Against those accepted
targets the lexical builders reach 3/10 acc@5 and 4–5/10 acc@10 (accepted MRR@5 0.100–0.200)
— still weak, and both the strict and accepted columns are printed side by side by
`benchmark.py --set paraphrase`. This is the baseline a hybrid (BM25 + `bge-small-en-v1.5`)
search must beat in PR 2; the 14-query lexical set stays as the exact/lexical regression
check (the lexical rows must not fall below 12/14 hit@1, 13/14 hit@5, 0.893 MRR@5).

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
  `scripts\Get-SurvivalOnAStickPayload.ps1 -ItemId dev-rag-vendor-libzim,dev-rag-vendor-pypdf -Download
  -Destination C:\rag-bench\payload-stage` → both `Downloaded` (15.3 MB and 0.4 MB,
  SHA-256 verified). A 2-item subset of the real manifest installed with
  `Update-SurvivalOnAStickPortableTools.ps1 -Folder Dev -Apply -Destination C:\rag-bench\scratch-drive\Dev`
  → both `Extracted` into `Reference\rag\vendor` (`libzim.pyd`, ICU DLLs, `libzim\`,
  `pypdf\`); `import libzim, pypdf` succeeded with `SURVIVALONASTICK_VENDOR_DIR` pointing there.
- **Dev reference (tldr / PowerShell-docs / Python-Doc) — extracted and indexed 2026-12-29:**
  the three archives were on `D:\Dev\Reference` but the Dev tool installer had only been
  applied to a host scratch folder (`C:\ec-dev-test`), never to `D:\Dev`, so the target
  folders `tldr\`, `PowerShell-docs\`, `Python-Doc\` did not exist; `iter_corpus_files`
  skipped those missing roots and the index had 775 documents = Books 675 + ZIM-PDF 44 +
  rfc 26 + FieldOps 8 + Docs 5 + 17 documents in six small corpora. Running
  `Update-SurvivalOnAStickPortableTools.ps1 -Destination D:\Dev -Folder Dev -Apply` (all archives
  already in the verified `payload\cache`, no downloads) extracted all 19 Dev items
  (`Extracted`, `tools-manifest.json` written; `D:\Dev\Python\python.exe` is 3.15.3 with
  SQLite FTS5; the seeded VS Code `data\` files survive), so `Update-DocsIndex.cmd` and
  `Ask-Docs.cmd` now find portable Python offline without `%SURVIVALONASTICK_PYTHON%`. The next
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

## 7. PR 2 plan and Task 0 spike (2026-12-29)

**Locked corrections (accepted 2026-12-29).** (1) b13691 has no `llama-embedding.exe`;
use `llama-server --embeddings --pooling cls --embd-normalize 2`. (2) `chunk_id` is not
stable (`INTEGER PRIMARY KEY` without AUTOINCREMENT; `_write_document` deletes and
re-inserts chunks), so the sidecar stores a content fingerprint per vector and `--embed`
re-embeds on mismatch. (3) Candidate A (stdlib `sumprod`) is ruled out by measurement;
candidate B is numpy `f16`/`int8` vendored under `vendor\py315\` (cp315 is not abi3 and
must not be loaded by host 3.14); candidate C is `sqlite-vec` (`py3-none-win_amd64`,
`enable_load_extension` works on 3.15.3). (4) The GGUF source is
`CompendiumLabs/bge-small-en-v1.5-gguf` `bge-small-en-v1.5-f16.gguf`, 67,308,128 bytes,
LFS oid `f0b2fef9…d988e` (matches the pin). (5) The >510-token guard is client-side via
`POST /tokenize` on the running server (the server rejects over-limit input, see 7.2).
(6) No long-lived mmap of the sidecar; load to RAM at first use and refresh on mtime so
`--embed` can write-temp + `os.replace`. (7) Paraphrase `alternates` are pre-declared in
`benchmark.py` and both strict and accepted columns are reported. (8) `mode` keeps
`auto`/`and`/`or` (PR 1 lexical; `lexical` is an alias for `auto`), and adds `vector` /
`hybrid` (default `hybrid` only when vectors + model are present). Also: explicit
`--embd-normalize 2` (returned norms 1.00000); BGE query prefix query-side only; sidecar
header carries model sha/dim/dtype/hash/revision; `ask_docs.py` keeps its spawned embed
server alive for the run and reaps it on exit.

### 7.1 Binary and flag verification (b13691, bge-small-en-v1.5-f16)

- `llama-server.exe --embeddings --pooling cls --embd-normalize 2` returns 384-d vectors,
  L2 norm **1.00000** on both `cpu\` and `cuda\`; `--embd-normalize` default is 2. There is
  no `llama-embedding.exe` in either build.
- Startup to healthy: CPU **0.52–1.04 s** (warm), first embedding request **42.6 ms**;
  CUDA **0.64–2.99 s** warm, **34.7 s** first cold start (cublas/cudart DLL load +
  CUDA init), first embed 1.58 s.
- `POST /tokenize` works (content → token ids; no special tokens in its count). The
  embeddings endpoint adds 2 special tokens: a 706-token `/tokenize` text is reported as
  708 tokens, so the client guard is **`/tokenize` count ≤ 510** (leaves room for
  `[CLS]`/`[SEP]` under the 512 context).
- Long input is **rejected, not silently truncated**: with default `-ub 512` a 708-token
  input returns HTTP 400 `invalid_request_error` (“input (708 tokens) is too large to
  process. increase the physical batch size (current batch size: 512)”); with
  `-b 2048 -ub 1024` it returns HTTP 400 `exceed_context_size_error` (“input (708 tokens)
  is larger than the max context size (512 tokens). skipping”).
- A typical 1,297-char indexed chunk is only **353** bge tokens.
- `--jinja` tool calling works on both chat models: Qwen3.5-4B (CPU, `enable_thinking:
  false`) returned `tool_calls` `search_docs {"query":"chlorine dosage clear water"}` in
  4.5 s; Gemma 4 12B (CUDA `-ngl 99`) returned `search_docs {"query":"chlorine dosage per
  litre of clear water"}` in 16.6 s. Cold model load from USB: Qwen 46.3 s, Gemma 211.3 s.

### 7.2 BGE token overflow (300-chunk stress sample + 2,000 random)

Sample = 100 top non-alphanumeric-density chunks + 100 longest chunks across
PowerShell-docs, Python-Doc, rfc, Books and ZIM-PDF + 100 random (seed 20261229), tokens
counted with `/tokenize` + 2 special tokens:

| Sample | p50 | p90 | p99 | max | over 512 |
|---|---:|---:|---:|---:|---:|
| 300 stress chunks (all) | 293 | 522 | 1,259 | 1,259 | **30 / 300 (10.0 %)** |
| — density 100 | 72 | — | — | 1,259 | 27 / 100 |
| — length 100 | 364 | — | — | 555 | 3 / 100 |
| — random 100 | 254 | — | — | 491 | 0 / 100 |
| 2,000 random chunks | 250 | 334 | 456 | 1,072 | **11 / 2,000 (0.55 %)** |

By corpus in the 300 sample (n / max tokens / over 510): PowerShell-docs 29 / 555 / 1;
Python-Doc 126 / 522 / 1; rfc 1 / 377 / 0; Books 135 / 1,259 / 27; ZIM-PDF 9 / 1,084 / 1.
The worst chunks are dense dot-leader/index pages in Books (`The Survival Group Handbook`
1,259 tokens in 1,311 chars; `MAGS` 1,255; `I Plan to Survive` 1,199) and
`zimgit-water_en_2024-08.zim::files/Water (7).pdf` 1,084. This confirms the earlier
165-chunk sample (0/165 over 512) was not representative: the defensive split guard is
required and the client-side `/tokenize` > 510 check is the gate.

### 7.3 Embedding throughput (2,000 real chunks, 1,989 ≤ 512 tokens)

| Device / batch | 16 | 32 | 64 | 128 | 256 |
|---|---:|---:|---:|---:|---:|
| CPU (`cpu\`, chunks/s) | 43.4 | 40.4 | 40.9 | — | — |
| CUDA (`cuda\ -ngl 99`, chunks/s) | 35.5 | 34.6 | 98.0 (outlier); 39.6, 39.6 repeats | 39.8 | 40.8 |

Steady-state is ~40 chunks/s on both devices, i.e. **~79 min** for all 189,353 chunks
(CUDA's one 98 chunks/s run would be 32 min but did not reproduce); a 100-chunk offline
incremental update is ~2.5 s plus server startup. Batch size does not materially change
throughput (b13691 processes the input list sequentially per request).

### 7.4 190k-row vector storage and scan (portable Python 3.15.3)

190,000 × 384 synthetic normalized vectors written to `D:\rag-spike\`; cold read measured
with `CreateFileW(FILE_FLAG_NO_BUFFERING)` (sector-aligned `VirtualAlloc` buffer), warm
scans are numpy 2.6.0 (cp315 wheel, scratch `--target`) on the same Python 3.15.3.

| Sidecar | Bytes | Cold NO_BUFFERING read | Cold numpy scan | Warm top-50 (median) |
|---|---:|---:|---:|---:|
| `f16` | 145,920,000 (139.2 MiB) | 3.404 s @ 40.9 MiB/s | 5.047 s | **0.202 s** |
| `int8` + scales | 72,962,048 + 761,856 | 1.700 s + 0.029 s @ 40.9 MiB/s | 2.574 s | **0.097 s** |

- Candidate A (pure Python `math.sumprod`, f16 memoryview): **7.24 s** for 190k rows —
  fails the 500 ms warm gate before any I/O.
- Candidate C (`sqlite-vec` 0.1.9, `vec0` float32): 190k-row insert **36.5 s**, DB
  **283.5 MB**, warm top-50 query **0.279 s**; cold ≈ 283.5 MB / 40.9 MB/s ≈ 6.9 s +
  query. An `int8[384]` `vec0` column rejected raw int8 bytes in 0.1.9 (not tuned).
- USB uncached sequential read on `D:` is **40.9 MiB/s** (3.4 s for 139.2 MiB, 1.70 s
  for 69.6 MiB); a cold ≤1.5 s scan is already exceeded by the raw 69.6 MiB read alone
  (1.70 s). The measured best cold first scan is int8 numpy **2.57 s**; f16 is **5.05 s**.
- Recall delta (24 queries × 1,989 real chunk vectors, reference f32): **f16** mean
  overlap@50 0.9992 (min 0.98), overlap@10 1.000, top-1 same 24/24; **int8** mean
  overlap@50 0.9867 (min 0.94), overlap@10 0.9917, top-1 same 22/24. int8 is not
  loss-free, so the rule “prefer float16 unless int8 recall delta is zero” points to
  **float16**.

**Task 0 reading.** Candidate B (flat sidecar + vendored numpy, `vendor\py315\`) is the
simplest that meets **warm ≤ 500 ms** (f16 0.202 s, int8 0.097 s) and the f16 recall is
effectively lossless; SQLite-vec is 2× the disk, 2.4× the insert time and slower warm.
The **1.5 s cold** target is not met by any candidate on this 41 MB/s USB (best 2.57 s
int8, 5.05 s f16). Recommended ceiling: warm ≤ 500 ms; cold first load ≤ 5.1 s (f16) paid
once per MCP session (vectors held in RAM, refreshed on sidecar mtime) and once per
`ask_docs.py` run (where the chat-model load from USB is 46 s Qwen / 211 s Gemma, so 5 s
is a small share); int8 is the fallback if cold latency dominates (2.57 s, at a 1.3 %
mean top-50 overlap cost). Vector schema/layout design is next (after this gate).

### 7.5 Storage choice locked and Task 1 implementation (2026-12-29)

**Approved:** Candidate B — a flat `float16` sidecar (`Dev\Reference\rag\docs-vectors.bin`)
with `numpy` 2.6.0 vendored under `vendor\py315\` and loaded only when
`sys.version_info[:2] == (3, 15)` (cp315 wheels are not abi3; host Python 3.14 uses its own
numpy). Latency gate redefined to **warm ≤ 0.5 s / cold first scan ≤ 6.0 s** (measured f16
0.202 s warm, 5.05 s cold). PR 2 paraphrase gate: **≥ 5/10 strict hit@5 and ≥ 7/10 acc@5**
(lexical baseline 0/10 strict, 3/10 acc@5) with no regression on the 14-query lexical set.

**Query-time embedding is always the CPU `llama-server.exe` build** (`AI\llama.cpp\cpu`,
0.5–1.0 s start, ~43 ms per query, no GPU VRAM contention with Gemma). Bulk `--embed` may
use CUDA.

**Quick CUDA flag check before the full embed** (598 real chunks ≤ 510 tokens, 600-chunk
sample; `/tokenize` filtered):

| Server flags | batch 32 | batch 64 | extrapolated 189,353 chunks |
|---|---:|---:|---:|
| CUDA `-ngl 99` (default batch) | 74.1 chunks/s | 68.7 chunks/s | 43–46 min |
| CUDA `-ngl 99 -b 4096 -ub 4096 -np 4` | 67.6 chunks/s | 73.2 chunks/s | 43–47 min |
| CPU (default) | 39.5 chunks/s | 39.8 chunks/s | ~79 min |

Higher `-b`/`-ub`/`-np` does not lift CUDA above the defaults (it was not capped at the
CPU rate); CUDA was ~1.8× faster than CPU in this sample. An earlier 2,000-chunk run
measured ~40 chunks/s on both devices, so the device is at most a ~2× factor.

**`content/Dev/Reference/rag/vectors.py`** (Task 1):

- **Sidecar layout:** 112-byte header (`EMVEC001`, version 1, dim 384, dtype 0 = float16,
  header_bytes 112, count u64, hash_kind 1, 64-char `model_sha256`), then `chunk_ids`
  u64[count], `content_hash` u64[count] (first 8 bytes of sha256 of the embedded text,
  LE), the row-major float16 matrix (rows L2-normalized), and a 12-byte footer
  (`crc32` u32 + `EMVECEND`). File size = `112 + 16*count + count*384*2 + 12`; at 190k
  rows ≈ 149 MB. Written to a `.tmp` and swapped with `os.replace`; read once into RAM
  with the handle closed and re-read when `(size, mtime_ns)` changes (no long-lived
  mmap, so `--embed` can replace the file on Windows).
- **Identity:** `chunk_id` is not stable (SQLite reuses ids of a deleted-and-reinserted
  document), so each row also stores `content_hash` and `--embed` re-embeds on mismatch.
- **Incremental `--embed`:** `embed_index()` streams the chunk table in pages, keeps rows
  whose `(chunk_id, content_hash)` match, embeds only missing/changed chunks, prunes rows
  whose chunk is gone, and rewrites the sidecar atomically every 5,000 newly embedded
  chunks (≈ 1.5 % extra writes over the full run) so an interrupted run resumes.
- **Token guard:** `/tokenize` is called only when a chunk is ≥ 900 chars or has symbol
  density ≥ 0.55 (covers the 10 % stress / 0.55 % random overflow rate without tokenizing
  all 189k chunks). Any chunk over 510 tokens — or rejected by the server with HTTP
  400 — is split at newline/word boundaries, each window embedded, and the vectors
  mean-pooled and L2-normalized into one 384-d vector (`failed_chunks` stays 0).
- **Query cache:** `load_sidecar()` returns `(Sidecar | None, reason)`; corrupt crc/size,
  missing file, missing numpy or a `model_sha256` mismatch all return `None` with a
  reason so search falls back to lexical.

**Verification (Task 1):**

- 69 unit tests pass on host Python 3.14 and on the drive's portable Python 3.15.3
  (`TestVectors`: sidecar round trip + crc/size rejection, incremental add/prune, edited
  document reusing chunk ids re-embeds by content hash, split/mean-pool guard for both
  `/tokenize` and HTTP 400 paths, corrupt sidecar fallback and rebuild, model mismatch,
  vector-search ordering, embed-server protocol, numpy loader 3.15-only rule).
- Live CPU `llama-server --embeddings` run on a copy of the drive index: 32 chunks
  embedded in 0.57 s (sidecar 25,212 bytes, `load_sidecar` → `ok`); a second run reused
  all 32 and embedded the next 32; a real 1,253-token dense chunk (1,279 chars, density
  0.98) split into 3 windows and returned a unit vector (norm 1.00000).
- `vendor\py315\` now holds the numpy 2.6.0 cp315 wheel contents on `D:\`; manifest item
  `dev-rag-vendor-numpy` (sha256 `002ad076…1a7f`, 13.6 MB, BSD-3-Clause, `installType:
  zip`, `targetFolder: Reference/rag/vendor/py315`, `sharedTarget: true`) was verified
  with `Update-SurvivalOnAStickPortableTools.ps1` into a scratch destination; `dev-rag-vectors`
  added as a repo manifest item.

### 7.6 Task 2 — hybrid RRF search, MCP/CLI wiring and benchmark rows (2026-12-30)

**`docsindex.search` modes.** `search_ex(query, limit, index_path, corpora, mode,
drive_root, embed_fn, vectors_path)` returns `{results, mode_requested, mode_used,
reason}`; `search()` returns the results list (default mode `hybrid`). Modes: `auto`
(and `lexical`, its alias: stopword-stripped `porter` AND then OR backfill), `and`/`or`,
`vector` (float16 sidecar cosine only) and `hybrid`. Hybrid ranking is **Reciprocal
Rank Fusion**: the keyword top-50 and the vector top-50 are ranked separately, fused by
`rrf = 1/(60 + keyword_rank) + 1/(60 + vector_rank)` (ties broken by the keyword rank,
then the vector rank), and returned with `match_mode="hybrid"` plus
`matched_by` (`both`/`lexical`/`vector`) and `lexical_rank` / `vector_rank`. `vector`
rows carry cosine scores; hybrid rows carry the RRF score. Any missing piece — sidecar
absent, unreadable crc/size, empty sidecar, `model_sha256` mismatch, numpy missing, no
CPU embedding server or a model hash mismatch — makes `hybrid`/`vector` return keyword
results with `mode_used="lexical"` and a short `reason` (never an error).

**Query-time embedding is always the CPU build.** `vectors.start_shared_embed_server()`
starts `AI\llama.cpp\cpu\llama-server.exe --embeddings --pooling cls --embd-normalize 2`
on a free loopback port the first time a query needs it, hashes the model file once
against the pinned bge sha256, reuses the process for the session and reaps it through
`stop_shared_embed_server()` (atexit plus explicit stops). Bulk `--embed` may use CUDA
with `--gpu`.

**MCP / CLI (`mcp-docs-server.py`).**
- `search_docs` tool gains `mode` (`hybrid` default / `lexical` / `vector`); the reply
  appends `(mode: lexical; hybrid fell back to keyword results: …)` when a fallback
  happened. `list_sources` and `--stats` now print a `Vectors:` line: coverage
  (`N / M chunks (P %)`), sidecar size, dtype and model prefix (`docsindex.stats()`
  gained a `vectors` dict from the sidecar header — no matrix load, no numpy needed).
- `--mode hybrid|lexical|vector` for `--search`; `--embed` builds/extends
  `docs-vectors.bin` through `vectors.embed_with_server` (prints the JSON stats; exit 1
  if any chunk failed), `--gpu` selects the CUDA build for that bulk pass,
  `--embed-model` / `--vectors` override the paths.
- `ask_docs.py`: `retrieve(..., mode="hybrid")` and `--mode`; the embed server is stopped
  right after retrieval (unless `--keep-server`) so it does not sit beside Qwen/Gemma.

**`benchmark.py` rows.** `make_bench_db` now sets each bench row's rowid to the real
`chunks.chunk_id`, so vector sidecar ids line up. With `--vectors <docs-vectors.bin>`
(or `--source-index <docs-index.sqlite>`, with `--drive` / `--embed-model` for the CPU
embedding server) the tables gain `vector_only` and `hybrid_rrf` rows
(`benchmark.vector_rankings` / `make_vector_engine`); without a sidecar the five
keyword rows are unchanged.

**Live Task 2 check (scratch subset, real bge-small-en-v1.5-f16, CPU server):** a
subset index of 11 authored guides (160 chunks) was embedded via
`mcp-docs-server.py --embed` in 3.38 s (160 vectors, 0 failed, sidecar 125,564 bytes,
model sha `f0b2fef9…`); `--stats` then printed
`Vectors: 160 / 160 chunks (100.0 %), 0.1 MB float16, model f0b2fef971e8...`.
`--search "swallowed something toxic" --mode hybrid` returned
`FieldOps/EMP/EMP-Protection.html` then `Docs/FirstAidCards.html` (heading
`11. Poisoning`) — the vector-only path ranked FirstAidCards #1 while the keyword path
had matched EMP-Protection on the common word "something". Cold hybrid query (embed
server starting + query embed): 531 ms; warm hybrid query: 29 ms; a third query
("what to do when a car engine light flashes") returned `Mobility/OBD-II-Codes.html`
#1 in hybrid (lexical rank 1, vector rank 1). No embed-server process remained after
exit. This is a functional check only; the full 189,353-chunk embed and the paraphrase
gate (≥ 5/10 strict hit@5, ≥ 7/10 acc@5, lexical set no regression) are Task 3.

**Tests (Task 2):** 83 unit tests pass on host Python 3.14 and the drive's portable
Python 3.15.3 — new `TestHybridSearch` (RRF fusion order and exact scores, `vector`
cosine order, lexical mode unchanged, fallback without sidecar / on model mismatch /
on corrupt crc / when the embedding server is unavailable, `corpora` filter, unknown
mode, `stats()` vector coverage), `TestVectors` additions (CPU-preferred
`find_embed_server`, `gpu=True` → cuda, shared server unavailable, `embed_with_server`
model hash check), `TestBenchmark` additions (rowid = chunk_id, `vector_rankings` /
`hybrid_rrf` rows, `builders()` without vectors unchanged), and `TestMcpServerTools`
additions (`mode` schema + fallback note, `Vectors:` formatting, `--stats` CLI line).

### 7.7 Task 3 — model pin, full 189,353-chunk embed and the benchmark gate (2026-12-30)

**Embedding model pinned.** `bge-small-en-v1.5-f16.gguf`, 67,308,128 bytes, sha256
`f0b2fef971e8366438bfd2d9aefea1b0115919389448806d290237f638bae999`, installed at
`D:\AI\models\`. Added as payload-manifest item `ai-embed-model` (MIT, pinned) with a
`THIRD_PARTY.md` row; `content\AI\README.html` now says ten GGUF files and lists
`ai-embed-model` among the restage items.

**Full drive embed.** `D:\Dev\Python\python.exe D:\Dev\Reference\rag\mcp-docs-server.py
--embed --gpu` embedded every chunk on the CUDA build in about 24.8 min (server started
11:53:29, sidecar complete 12:18:18 — ~127 chunks/s at batch 32 with 5,000-chunk
checkpoints). `D:\Dev\Reference\rag\docs-vectors.bin`: 189,353 rows × 384 float16,
148,452,876 bytes (141.6 MB), valid CRC, every row unit norm; ids run 94,292…283,644
(the `chunks.chunk_id` sequence). A second `--embed --gpu` run was a no-op: `total_chunks
189353, embedded 0, reused 189353, checkpoints 0, failed_chunks 0, seconds 1.13` — so
0 chunks failed and 0 chunks are missing a vector. `--stats` prints
`Vectors: 189353 / 189353 chunks (100.0 %), 141.6 MB float16, model f0b2fef971e8...`.
The embed process's JSON stats line was **not** captured (`Tee-Object` could not write
to `C:\rag-embed.log` from here), so `split_chunks` is unrecorded; the 0-failed and
100 %-coverage facts come from the sidecar header/CRC, `--stats` and the no-op re-run.

**Threshold fix during Task 3.** `GUARD_CHARS = 900` would have sent 130,275 of the
189,353 chunks (69 %) through the `/tokenize` pre-check and embedded the rest one at a
time (too slow). `GUARD_CHARS` is now 1,280 and `GUARD_DENSITY` 0.45 (about 18 % of
chunks pre-checked); `embed_pending` sends every chunk through `_embed_batch` (HTTP
batch of 32) and bisects a batch that gets HTTP 400 on context overflow, splitting a
chunk that overflows alone at newline/word boundaries and mean-pooling the sub-window
vectors back into one unit vector.

**Latency on the full 189,353-row index** (portable Python 3.15.3, CPU embed server,
2026-12-30; gates were ≤ 6.0 s cold / ≤ 0.5 s warm):

| Measurement | Value |
| --- | --- |
| `FILE_FLAG_NO_BUFFERING` read of the 148,453,376-byte sidecar | 3.45 s (41.0 MiB/s) |
| Cold first hybrid query, fresh process: sidecar load + CPU embed server start and model hash + vector scan + lexical | 3.63 s + 0.62 s + 0.20 s + 0.09 s = **4.53 s** |
| First hybrid call, sidecar cache cleared, embed server already up | 3.74 s |
| Warm hybrid calls (same process, 3 runs) | 0.227 / 0.201 / 0.205 s |

Cold cost is the USB read of the sidecar; once it is in RAM, embed + scan + FTS5 is
under 0.25 s.

**Full benchmark** (`bench.sqlite` built with `--make-bench` from the drive's
`docs-index.sqlite`, the 148 MB sidecar, `--drive D:/ --set all`):

```
D:\Dev\Python\python.exe content\Dev\Reference\rag\benchmark.py --index D:\Dev\Reference\rag\docs-index.sqlite --make-bench --bench C:\rag-spike\bench.sqlite
D:\Dev\Python\python.exe content\Dev\Reference\rag\benchmark.py --index C:\rag-spike\bench.sqlite --vectors D:\Dev\Reference\rag\docs-vectors.bin --drive D:/ --set all
```

Lexical set (14 queries):

| Builder | hit@1 | hit@3 | hit@5 | hit@10 | MRR@5 |
| --- | --- | --- | --- | --- | --- |
| `porter_and_fill_or` (shipped PR 1) | 12/14 | 13/14 | 13/14 | 13/14 | 0.893 |
| `vector_only` | 7/14 | 12/14 | 14/14 | 14/14 | 0.671 |
| `hybrid_rrf` | 12/14 | 14/14 | 14/14 | 14/14 | 0.905 |

Paraphrase set (10 queries; `hit@N` = the strict authored target only, `acc@N` = strict
target or one of the pre-declared alternates):

| Builder | hit@1 | hit@5 | hit@10 | MRR@5 | acc@5 | acc@10 | accMRR@5 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `porter_and_fill_or` (PR 1 lexical) | 0/10 | 0/10 | 0/10 | 0.000 | 3/10 | 5/10 | 0.145 |
| `vector_only` | 1/10 | 2/10 | 2/10 | 0.133 | 8/10 | 8/10 | 0.483 |
| `hybrid_rrf` | 1/10 | 2/10 | 2/10 | 0.125 | 8/10 | 8/10 | 0.533 |

**Hybrid fusion corrected to AND-only keywords.** At Task 2 the keyword side of RRF was
the AND→OR backfill list. On the full index that list drags the semantic hits down: a
common OR word matches thousands of chunks, so it enters the fused top-5 at keyword rank
1–50 and pushes vector rank 1–5 hits out. Measured on the same sidecar:

| Keyword list fused with the vector top-50 | Paraphrase strict hit@5 | Paraphrase acc@5 | Lexical hit@1 / hit@5 / MRR@5 |
| --- | --- | --- | --- |
| AND→OR backfill (Task 2 code) | 0/10 | 5/10 | 11/14 / 13/14 / 0.848 |
| **porter AND only (shipped)** | **2/10** | **8/10** | **12/14 / 14/14 / 0.905** |

`docsindex.search_ex` and `benchmark.vector_rankings` now fuse the porter AND top-50
with the vector top-50 (`_lexical_candidate_rows(..., mode="and")`); new test
`test_hybrid_lexical_side_is_and_only`.

**Gate outcome (no gate was edited).**

| Gate | Target | Measured | Result |
| --- | --- | --- | --- |
| Latency | ≤ 6.0 s cold / ≤ 0.5 s warm | 4.53 s / 0.23 s | met |
| Failed chunks from >512-token overflow | 0 | 0 (189,353/189,353 embedded) | met |
| Lexical set regression | ≥ 12/14 hit@1, ≥ 13/14 hit@5, ≥ 0.893 MRR@5 | 12/14, 14/14, 0.905 | met |
| Paraphrase accepted@5 | ≥ 7/10 | 8/10 (lexical 3/10) | met |
| Paraphrase strict hit@5 | ≥ 5/10 | **2/10** (lexical 0/10) | **NOT met** |

The two strict hits are `OBD-II-Codes.html` (vector rank 1) and `Stop-Process.md`
(vector rank 3). The other eight authored targets have best-chunk vector ranks of 34,
54, 56, 69, 69, 315, 1,138 and 2,948 of 189,353 — the 137,882-chunk book corpus (73 % of
the index) outranks the short HTML/Markdown guides for these terse paraphrases.

**Why the strict gate was not reached (variants measured, not adopted).** Reweighting
the fusion (`wl` 0.5–2, `wv` 1–3) and changing `k` (10/20/30/60) all cap paraphrase
strict hit@5 at 2/10 while acc@5 stays ≤ 8/10. Ranking candidate documents by their
per-document vector centroid instead of chunks lifts strict hit@5 to 4/10 but drops
acc@5 to 5/10 and lexical hit@5 to 13/14; a 3-way fusion (AND + chunk vector + centroid)
tops out at strict hit@5 3/10 with acc@5 6/10 and lexical MRR@5 0.881 — every one of
those regresses the accepted/lexical gates above. Reaching 5/10 strict with this corpus
would need something outside PR 2's approved scope: a cross-encoder reranker over the
fused top-50 (out of scope by the PR 2 plan), or a larger embedding model
(`bge-base-en-v1.5`, 768-d) with its own pin, dim and full re-embed.

**Alternate hits inspected (Task 3 requirement).** Per paraphrase query, accepted source
at rank in the vector top-5: swallowed something toxic 3, something stuck in their
throat 3, sanitizing muddy creek water 1 (Water (6).pdf), filtering river sludge through
cloth 1 (Water (7).pdf), how thick a wire for twenty amp circuit 2, blinking check
engine warning lamp 1 (strict), stop a frozen application 3 (strict), make a new folder
including missing parents 3, watch a log file update live — none, what is taking up
room on my hard drive — none. The rank-1–3 book/PDF hits on the water, toxic and circuit
queries are on-topic alternate sources, counted under `acc@N` with the alternates
pre-declared in `benchmark.py` before any hybrid run.

**Tests:** 86 unit tests pass on host Python 3.14 (pytest) and the drive's portable
Python 3.15.3 (`unittest discover -s C:\projects\EmergenC\content\Dev\Reference\rag\tests`
with `SURVIVALONASTICK_VENDOR_DIR=D:\Dev\Reference\rag\vendor`). Running the suite from the
drive copy of the tree instead fails 3 ZIM tests, because there `DEFAULT_INDEX_PATH`
exists and `list_zims(drive_root=<temp>)` reads the real drive's `zim_sources` instead
of scanning the fixture root; the documented command runs the repo tree, where that
file is absent.

### 7.8 bge-base-en-v1.5 switch and document-level RRF (2026-12-30, operator-approved)

Because §7.7's paraphrase strict gate (5/10) was missed with `bge-small-en-v1.5`
(2/10), the operator chose to try a larger embedding model. `bge-base-en-v1.5-f16.gguf`
(218,789,984 bytes, 768-d, MIT, sha256
`88360fdf8521af0ac08d43818bd272da679ab97c685d9b273c48efd01a4187c2`) replaces the
small model: same manifest item id `ai-embed-model` (new fileName/url/sha/size 208.7 MB),
same `THIRD_PARTY.md` row, `content\AI\README.html` updated, and the small model removed
from `D:\AI\models`. `vectors.py` DIM is 768; the sidecar header still checks the pinned
dim, so a 384-d sidecar is rejected (and any old sidecar was already model-mismatched).

**Full embed (CUDA, default flags).** `mcp-docs-server.py --embed --gpu`:
`total_chunks 189353, embedded 189353, reused 0, failed_chunks 0, split_chunks 1092,
windows 2305, checkpoints 38, seconds 2081.47` (~34.7 min, ~91 chunks/s). Sidecar
`D:\Dev\Reference\rag\docs-vectors.bin`: 189,353 rows × 768 float16, **293,875,980
bytes (280.3 MiB)**, valid CRC, sampled row norms 0.99998–1.00001. `--stats`:
`Vectors: 189353 / 189353 chunks (100.0 %), 280.3 MB float16, model 88360fdf8521...`.
A second `--embed --gpu` run: `embedded 0, reused 189353, failed_chunks 0, seconds 8.95`.
Quick CUDA throughput check on 384 comparable chunks: 127.5 chunks/s (batch 32), 123.3
(batch 64), 141.6 with `--batch-size 4096 --ubatch-size 4096`.

**Latency (portable Python 3.15.3, CPU embed server; gates ≤ 6.0 s cold / ≤ 0.5 s warm):**

| Measurement | Value |
| --- | --- |
| `FILE_FLAG_NO_BUFFERING` read of the 293,875,980-byte sidecar | 6.81 s (41.2 MiB/s) |
| Cold `load_sidecar` after that uncached read (includes CRC32 of 280 MB) | 7.08 s |
| Cold first hybrid query: load 7.08 + CPU embed-server start and model hash 0.74 + vector scan 0.37 + lexical 0.08 | **≈ 8.3 s** |
| Warm component costs (3 runs): query embed 0.011–0.012 s, vector scan 0.37–0.39 s, lexical 0.08–0.09 s | — |
| Warm hybrid queries (3 runs) | 0.386 / 0.400 / 0.500 s |

The 768-d float16 matrix doubles the sidecar, and the cold USB read is the whole cost:
the cold-latency gate (≤ 6.0 s) is now **missed by ~2.3 s**, and the warm gate is met
only at its edge (one run at 0.500 s). The small model read 3.45 s / 4.53 s cold and
0.21 s warm.

**Document-level RRF (fusion fix).** With the 768-d vectors the chunk-level RRF used in
§7.6 regressed the lexical set (11/14 hit@1, MRR 0.857): a book with several chunks in
the vector top-50 collected several `1/(60 + rank)` terms, so it outranked a one-chunk
guide. `docsindex.search_ex` and `benchmark.vector_rankings` now fuse **document-level
lists** — each side is reduced to its first (best-ranked) chunk per document, one vote
per document per list, ties broken by lexical rank then vector rank. New tests:
`test_hybrid_counts_one_vote_per_document` (a second chunk of the same document adds no
vote) and `test_vector_rankings_uses_one_vector_vote_per_document`.

**Full benchmark with bge-base (same scratch bench DB, `--set all`):**

Lexical set (14 queries):

| Builder | hit@1 | hit@3 | hit@5 | hit@10 | MRR@5 |
| --- | --- | --- | --- | --- | --- |
| `porter_and_fill_or` (shipped PR 1) | 12/14 | 13/14 | 13/14 | 13/14 | 0.893 |
| `vector_only` | 8/14 | 11/14 | 14/14 | 14/14 | 0.708 |
| `hybrid_rrf` | 12/14 | 14/14 | 14/14 | 14/14 | 0.905 |

Paraphrase set (10 queries; `hit@N` = strict authored target only, `acc@N` = strict or a
pre-declared alternate):

| Builder | hit@1 | hit@3 | hit@5 | hit@10 | MRR@5 | acc@5 | acc@10 | accMRR@5 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `porter_and_fill_or` (PR 1 lexical) | 0/10 | 0/10 | 0/10 | 0/10 | 0.000 | 3/10 | 5/10 | 0.145 |
| `vector_only` | 1/10 | 3/10 | 4/10 | 4/10 | 0.225 | 9/10 | 9/10 | 0.633 |
| `hybrid_rrf` | 0/10 | 2/10 | 4/10 | 4/10 | 0.150 | 9/10 | 9/10 | 0.542 |

Small model (§7.7) for comparison: hybrid paraphrase strict hit@5 2/10, acc@5 8/10;
lexical set 12/14 hit@1, 14/14 hit@5, 0.905 MRR@5.

Per-query paraphrase ranks for hybrid (strict / accepted): wire gauge 4/1, blinking check
engine 2/2, stop a frozen application 2/2, what is taking up room 4/4, swallowed something
toxic 17/3, something stuck in their throat 22/1, filtering river sludge 15/1, make a new
folder 17/3, sanitizing muddy creek water —/2, watch a log file update live —/—. A
document-level fusion grid (`k` 20/60/100; lexical weights 1–2; vector weights 0.5–2) caps
paraphrase strict hit@5 at 4/10; the equal-weight `k = 60` settings that reach 4/10 and
acc@5 9/10 also hold the lexical set at 12/14 hit@1, 14/14 hit@5, 0.905 MRR@5 (weighting
the vector side up to 1.5× raises accMRR to 0.617 but drops lexical hit@1 to 11/14).

**Gate outcome with bge-base (no gate was edited; operator accepted the two misses on
2026-12-30 — see §7.10).**

| Gate | Target | Measured | Result |
| --- | --- | --- | --- |
| Zero failed chunks | 0 | 0 (189,353/189,353; 1,092 chunks split into 2,305 windows) | met |
| Lexical set regression | ≥ 12/14 hit@1, ≥ 13/14 hit@5, ≥ 0.893 MRR@5 | 12/14, 14/14, 0.905 | met |
| Paraphrase accepted@5 | ≥ 7/10 | 9/10 (lexical 3/10) | met |
| Paraphrase strict hit@5 | ≥ 5/10 | **4/10** | **missed by 1 — accepted as the baseline** |
| Cold latency | ≤ 6.0 s | ≈ 8.3 s | **missed — accepted as the baseline** |
| Warm latency | ≤ 0.5 s | 0.39–0.50 s | met at the edge |

So the larger model lifts strict hit@5 from 2/10 to 4/10 (one short of the gate) and
accepted@5 from 8/10 to 9/10, holding the lexical set, but it doubles the sidecar and
breaks the cold-latency gate. Two options were offered and not taken (§7.10 records
their numbers for a future session): (a) quantize the sidecar to int8 (per-row scale:
about 786 bytes/row ≈ 149 MB, ~3.6 s cold read) and re-measure the strict/acc numbers;
or (b) keep 768-d float16 and add a cross-encoder reranker over the fused top-50/100
(new scope) to lift the strict targets currently at ranks 15–22 into the top 5.

**Tests:** 88 unit tests pass on host Python 3.14 and the drive's portable Python
3.15.3 (the two new document-level RRF tests included); Pester 81 passed.

### 7.9 Task 4 — `ask_docs.py --tools` agentic tool loop (2026-12-30)

**CLI.** `ask_docs.py --tools` replaces the deterministic retrieve-then-answer flow
with a multi-turn `llama-server --jinja` tool loop; without `--tools` nothing changed.
`--max-turns` (default 4) caps the tool-calling rounds and `--ctx` defaults to 16384
with `--tools` (8192 without). `server_command()` appends `--jinja` only in tools
mode; `--sources-only` still runs the deterministic retrieval.

**Tools.** Four OpenAI-format functions, executed by `ToolSession`:
`search_docs(query, limit)` (hybrid/lexical/vector per `--mode`), `read_doc(path,
max_chars)`, `search_zim(query, limit)` and `read_zim_article(zim, path, max_chars)`;
`--no-zim` and `--zims` apply to the ZIM tools. Every chunk/article returned is
appended to the same numbered `[1..N]` Sources list the deterministic path prints
(deduplicated by chunk/doc/zim-article key, numbered in tool-execution order), the
tool result shows the number plus document label and a 240-char plain preview, and
the final answer goes through the unchanged `check_answer()` verifier. Previews are
plain text — FTS5's `[highlight]` brackets are not shown, because a model that
quotes them fails the exact-quote check against the real body (observed live).

**Validation and limits.** `read_doc` refuses path traversal through
`docsindex.read_doc`. Tool arguments are parsed as a JSON object and type-checked
(`query`/`path`/`zim` non-empty strings, `limit` clamped 1–10, `max_chars` clamped
200–8000); malformed JSON, missing fields, unknown tool names and the 24-call cap
(`MAX_TOOL_CALLS`) come back to the model as `Error: …` text and are recorded in a
`Tool loop:` note block — none of them raise.

**Context budget.** The tool template and results share the window: measured on
Qwen3.5-4B a tools+system request is 860 prompt tokens vs 168 without tools (~690
tokens of template overhead), and dense text (paths, code, tables) tokenises near
1.5 chars/token. Tool output is therefore clipped to
`(ctx − answer_tokens − 1500) × 1.5` characters; `read_doc`/`read_zim_article`
default to 2500 chars. A first live run at the 8192 default hit `HTTP 400
exceed_context_size_error (8,374 prompt tokens)` on turn 4 — that is now caught
inside the loop, recorded as a note, and the collected sources are still printed and
checked. If the model spends every `--max-turns` round on tools, one final request is
sent with the tool list removed plus an explicit `FINAL_ANSWER_INSTRUCTION` user
message; `<tool_call>…</tool_call>` markup in that answer is stripped and noted.

**Live checks (drive, 189,353-chunk index, bge-base sidecar).**
- Gemma 4 12B Q4_K_M (`--tools --gpu`, CUDA): turn 1 `search_docs` (5 sources),
  turn 2 answered: *Plain liquid chlorine bleach should be added at a rate of 8 drops
  per liter of clear water [4]: "Plain Liquid chlorine bleach 8 drops per liter of
  clear water".* — citation check passed, exit 0, no llama-server left behind.
- Qwen3.5-4B Q4_K_M (`--tools`, CPU): used all 4 tool rounds (search_docs,
  search_zim, read_doc; 11 sources), the forced final answer cited [11] but wrote no
  quote, so `check_answer` printed `⚠ [11] has no quote` and the wrapper exited 1
  (the same quote-strictness the deterministic path flags for this model). No
  llama-server left behind.
- Default path regression (`ask_docs.py "How much chlorine per litre for clear
  water?"`, Qwen3.5-4B CPU): exit 0, `Citation check: every citation quotes its
  source.`; `--sources-only` unchanged.

**Tests:** 94 unit tests pass on host Python 3.14 and the drive's portable Python
3.15.3; new `TestAskDocsMechanics` cases cover the ToolSession (dedupe, plain
preview, traversal refusal, malformed/missing/unknown arguments), the `--jinja`
server command, the full loop with a scripted loopback tool server (tools payload,
tool messages, 2 sources, passing citation check), the `--max-turns` stop plus the
forced no-tools answer request, HTTP 400 inside the loop keeping sources, and
`main --tools` printing the answer, `Sources` and the citation line with no active
child process.

### 7.10 PR 2 close-out — accepted baseline (2026-12-30)

The operator reviewed the two open gates (§7.8) and the explanations of the two fix
options (int8 sidecar for the cold read; cross-encoder reranker for the strict hit)
and **accepted the measured numbers as the PR 2 baseline**. PR 2 is complete; no
gate stays open.

**Accepted baseline (drive, 9,602 documents / 189,353 chunks, `bge-base-en-v1.5-f16`,
768-d float16 sidecar 293,875,980 bytes):**

| Measure | Value |
| --- | --- |
| Lexical-set regression (14 exact/lexical queries), hybrid | 12/14 hit@1, 14/14 hit@5, 0.905 MRR@5 (PR 1 keyword builder: 12/14, 13/14, 0.893) |
| Paraphrase set (10 queries), hybrid, accepted@5 (target or pre-declared alternate) | 9/10 (keyword only: 3/10) |
| Paraphrase set, hybrid, strict hit@5 (the authored target only) | 4/10 (keyword only: 0/10) |
| Failed chunks from >512-token overflow | 0 (1,092 chunks split into 2,305 windows) |
| Warm hybrid query (same process, 3 runs) | 0.386 / 0.400 / 0.500 s |
| Cold first hybrid query (fresh process: sidecar load + CPU embed-server start + scan + lexical) | ≈ 8.3 s (sidecar USB read 6.81 s at 41.2 MiB/s, load 7.08 s, embed server 0.74 s, scan 0.37 s, lexical 0.08 s) |

The latency figures are the worst case: the sidecar was read with
`FILE_FLAG_NO_BUFFERING`, i.e. with the Windows cache bypassed. The operative figure
for field use is accepted@5 9/10 — in 9 of 10 paraphrase questions a valid source
was in the top 5 excerpts handed to the model.

**Options recorded for a future session (not taken):**

- **int8 sidecar dtype** — 1 byte per dimension plus a per-row float16 scale:
  786 bytes/row, ≈ 142 MiB instead of 280.3 MiB, cold read ≈ 3.4 s → first query
  ≈ 4.8 s (would meet the 6.0 s gate). Measured risk from Task 0: int8 vs float16
  top-50 overlap 0.9867 (float16 vs float16 0.9992), so the benchmark would have to
  be re-run, not assumed. Needs a `dtype = 1` value in the existing header plus
  quantize/dequantize and tests.
- **Cross-encoder reranker** — a second ~600 MB model (e.g. `bge-reranker-v2-m3` or
  `Qwen3-Reranker-0.6B`) scoring the fused top-50/100 on the CPU. The four strict
  misses sit at fused ranks 15, 17, 17 and 22, so this is the plausible route to
  strict ≥ 5/10, at the cost of 1–3 s per query on the CPU build (which would break
  the ≤ 0.5 s warm gate) and another pinned model on the drive.

**Qwen3-Embedding-0.6B evaluated and rejected (same day).** Spiked offline against
the same 189,353-chunk index (`Qwen/Qwen3-Embedding-0.6B-GGUF` Q8_0, 639,150,592 B,
Apache-2.0, 1024-d, 32 K context, `--pooling last`, `-b 8192 -ub 8192`; full CUDA
embed 2,026 s, no overflow because the chunk cap is 1,300 chars). The documented
instruction prefix (`Instruct: Given a web search query, …\nQuery:{q}`) performed
badly through llama.cpp (paraphrase strict hit@5 1/10, lexical vector hit@1 3/14);
plain query text was much better: at 1024 dims hybrid reached **12/14 lexical hit@1,
14/14 hit@5, 0.907 MRR@5, paraphrase strict 6/10, accepted 7/10 — it did clear the
retrieval gates**. Truncating to 768 or 512 dims lost them. It was rejected for cost:
sidecar 390,824,716 B (372.7 MiB, cold USB read 9.05 s), 1024-d vector scan
0.73–0.82 s per query (warm hybrid ≈ 0.9 s), and a CPU embedding-server start of
4.63 s from OS cache (~15 s with the model cold from the drive) → cold first query
≈ 15–25 s versus the 6.0 s gate. `bge-small-en-v1.5` (384-d) scored paraphrase
strict 2/10, accepted 8/10, cold 4.53 s, warm 0.21 s (§7.7).

**Offline verification (loopback only).** Every network call in the RAG scripts is
`http://127.0.0.1:<port>`: `vectors.py` (`/health`, `/v1/embeddings`, `/tokenize`),
`ask_docs.py` (`/health`, `/v1/models`, `/v1/chat/completions`, twice — deterministic
and `--tools`). `socket` is used only to bind loopback ports (`_free_port`,
`port_is_free`, `find_free_port`). No host name, DNS lookup or external URL exists in
the retrieval, embedding or answer paths, so a network-disabled adapter cannot change
their behaviour; an operator run with the adapter disabled remains the physical
confirmation.

**Issue #1** ("Offline docs index: optional hybrid (embedding) search") is closed with
these numbers.

## 8. Verification

Unit suite (in-code fixtures: EPUB zip, PalmDOC MOBI, text PDF, image-only 0-text PDF and
a tiny ZIM written with `libzim.writer`; dependency tests fail rather than skip when a
vendored wheel is missing).  The vendor folder used on the drive is
`D:\Dev\Reference\rag\vendor`:

```powershell
$env:SURVIVALONASTICK_VENDOR_DIR = 'D:\Dev\Reference\rag\vendor'
C:\Python314\python.exe -m unittest discover -s C:\projects\EmergenC\content\Dev\Reference\rag\tests -v
```

The same suite passed on the drive's portable Python 3.15.3 (88 tests, 2026-12-30,
`SURVIVALONASTICK_VENDOR_DIR = 'D:\Dev\Reference\rag\vendor'`; running it from the drive copy of
the tree instead fails 3 ZIM tests because there `DEFAULT_INDEX_PATH` exists — see §7.7).

Benchmark (build a scratch FTS pair, then run the lexical and paraphrase sets; add
`--vectors D:\Dev\Reference\rag\docs-vectors.bin --drive D:/` for the `vector_only` and
`hybrid_rrf` rows, as in §7.7):

```powershell
$env:SURVIVALONASTICK_VENDOR_DIR = 'D:\Dev\Reference\rag\vendor'
C:\Python314\python.exe content\Dev\Reference\rag\benchmark.py --index D:\Dev\Reference\rag\docs-index.sqlite --make-bench --bench C:\rag-bench\bench.sqlite
C:\Python314\python.exe content\Dev\Reference\rag\benchmark.py --index C:\rag-bench\bench.sqlite
C:\Python314\python.exe content\Dev\Reference\rag\benchmark.py --index C:\rag-bench\bench.sqlite --set paraphrase --verify-paraphrase
C:\Python314\python.exe content\Dev\Reference\rag\benchmark.py --index C:\rag-bench\bench.sqlite --vectors D:\Dev\Reference\rag\docs-vectors.bin --drive D:/ --set all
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
python D:\Dev\Reference\rag\mcp-docs-server.py --embed --gpu      # build/extend docs-vectors.bin
python D:\Dev\Reference\rag\mcp-docs-server.py --stats
python D:\Dev\Reference\rag\mcp-docs-server.py --search "swallowed something toxic" --mode hybrid
python D:\Dev\Reference\rag\mcp-docs-server.py --verify
python D:\Dev\Reference\rag\ask_docs.py --sources-only "sourdough starter"
python D:\Dev\Reference\rag\ask_docs.py --tools --gpu "How much chlorine per litre for clear water?"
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
