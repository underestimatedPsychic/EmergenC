# Offline docs index, MCP server, and Q&A with citations

`docsindex.py` indexes the documents on the drive into a local SQLite database
(schema v3, FTS5 full-text search); `mcp-docs-server.py` exposes it as a Model
Context Protocol (MCP) stdio server and a small command line; `ask_docs.py` asks
the local `llama.cpp` model using the indexed excerpts and prints the sources
with a citation check.

## What is indexed

| Corpus | Source folder | Formats |
|---|---|---|
| `tldr` | `Dev\Reference\tldr` | markdown |
| `PowerShell-docs` | `Dev\Reference\PowerShell-docs` | markdown |
| `Python-Doc` | `Dev\Reference\Python-Doc` | reStructuredText |
| `rfc` | `Docs\Index\rfc` | plain text |
| `Docs`, `Comms`, `Bench`, `Power`, `Mobility`, `FieldOps`, `Recovery`, `Printing` | those top-level folders | HTML, markdown, text, PDF |
| `Books` | `Docs\Books` (the operator's EPUB/MOBI collections) | EPUB, MOBI |
| `ZIM-PDF` | the PDF shelves inside the index-less ZIMs (virtual documents `<zim>::<entry>`) | PDF |

Indexed ZIM archives (Wikipedia, iFixit, the Stack Exchange sites, NHS
Medicines) are **not** copied into SQLite: they are registered in `zim_sources`
and searched at query time through their own Xapian index with `libzim`.

MOBI decoding is a built-in PalmDOC decoder (312 of the 315 books are PalmDOC;
three have a damaged or empty record table and are recorded as `error` rows).
EPUB and MOBI text is extracted without any external tool. PDF text comes from
the vendored `pypdf` wheel; the index-less ZIM shelves' embedded PDFs go through
the same extractor.

## Quick check from a shell

```powershell
# open Start-DevShell.cmd first so `python` resolves to the portable interpreter
python ..\Reference\rag\mcp-docs-server.py --update-index      # blocking incremental scan
python ..\Reference\rag\mcp-docs-server.py --embed             # build/extend docs-vectors.bin (add --gpu for CUDA bulk)
python ..\Reference\rag\mcp-docs-server.py --stats             # corpora, chunks, errors, ZIMs, vector coverage
python ..\Reference\rag\mcp-docs-server.py --search "git commit amend"
python ..\Reference\rag\mcp-docs-server.py --search "sourdough starter" --mode hybrid
python ..\Reference\rag\mcp-docs-server.py --search-zim "faraday cage"
python ..\Reference\rag\mcp-docs-server.py --verify            # PRAGMA quick_check + sample query
```

Or from Explorer: `Update-DocsIndex.cmd` (blocking incremental scan) and
`Ask-Docs.cmd "your question"` (retrieve, ask, cite).

## The on-drive update pipeline

`Update-DocsIndex.cmd` (or `--update-index`) runs the same incremental ingest the
MCP server runs in the background when it starts:

- every corpus file is compared on `(size, mtime)` and extractor version — an
  unchanged file is skipped, a changed or new file is re-extracted and its old
  chunks replaced, a deleted file's chunks are removed;
- an extractor failure is recorded on that file (`status = error`) and the rest
  of the scan continues; a PDF page with no text is `status = empty`;
- a schema-version mismatch rebuilds the database; a corrupt database (only the
  SQLite `malformed` / `not a database` signatures) is moved to
  `docs-index.sqlite.corrupt` and rebuilt — a locked database is never renamed;
- writers serialise on `docs-index.lock` with an OS byte-range lock
  (`msvcrt.locking`), so a crashed run or a drive moved between machines cannot
  leave a stale lock, and a second writer skips while one is running;
- all stored paths are **drive-root-relative POSIX** (`Docs/Books/...`,
  `Dev/Reference/tldr/...`), so mounting the stick as `E:` instead of `D:`
  reuses the index with no re-index.

New files added offline to any corpus folder are picked up by the next
`Update-DocsIndex.cmd` or the next MCP server start — no network, no models, no
extra tools.

## Tools exposed over MCP

| Tool | Arguments | Returns |
|------|-----------|---------|
| `search_docs` | `query`, `limit` (1-25, default 8), `mode` (`hybrid` default / `lexical` / `vector`) | Best matching chunks with drive-relative path, title, heading, page and a highlighted snippet |
| `read_doc` | `path` (drive-relative), `max_chars`, `offset` | The document text (binary documents are read from their indexed text; paths outside the drive root are refused) |
| `list_sources` | none | Document, chunk, error and empty counts per corpus, the registered ZIMs and vector coverage |
| `search_zim` | `query`, `limit`, `zims` (optional filter) | Article titles, entry paths and snippets from the indexed ZIM archives |
| `read_zim_article` | `zim`, `path`, `max_chars` | One ZIM article as plain text |
| `list_zims` | none | The ZIM archives and whether each carries a search index |

**Search modes.** `mode="hybrid"` (the default) runs two searches and fuses them
by Reciprocal Rank Fusion (k = 60, the top 50 of each list):
1. keyword: stopword-stripped `porter` AND matches only, up to 50 (the OR backfill
   is low precision — a common word matches thousands of chunks and, fused at equal
   weight, pushed the semantic hits out of the top 5);
2. vector: the question is embedded with `bge-base-en-v1.5` (CPU
   `llama-server --embeddings` started on demand on a free loopback port) and
   compared with the float16 sidecar `docs-vectors.bin` by cosine similarity.
   `rrf = 1/(60 + keyword_rank) + 1/(60 + vector_rank)`; each side is reduced to
   its best-ranked chunk per document first, so a book with many chunks in the
   top 50 gets one vote, not one per chunk.
`mode="lexical"` is the keyword path alone; `mode="vector"` is the semantic path
alone. Search never fails when the sidecar, numpy or the embedding model is
missing: it returns keyword results and the MCP reply states the fallback reason.
Chunks are capped at 1,300 characters (word or hard split), so no unbroken block
can produce a huge chunk. The query-time embedding server is always the CPU build
(it starts in ~0.5–1 s and does not compete with Gemma for GPU memory); bulk
`--embed` may use CUDA (`--gpu`).

`benchmark.py` compares the old `unicode61` OR builder, stopword-stripped `porter`
OR, `porter` AND only and the shipped `porter` AND→OR backfill on two query sets:
14 exact/lexical queries (the shipped builder leads: 12/14 hit@1, 0.893 MRR@5 vs
10/14 and 0.792 for `unicode61` OR) and 10 paraphrase queries whose answer documents
do not contain the question's vocabulary (every lexical builder scores 0/10 strict at
hit@10, and 3/10 acc@5 on pre-declared accepted alternates — the PR 2 hybrid-search
gate). Build the scratch FTS pair with
`python benchmark.py --index <docs-index.sqlite> --make-bench --bench <scratch.sqlite>`,
then `python benchmark.py --index <scratch.sqlite>` (`--set lexical|paraphrase|all`;
`--verify-paraphrase` prints the shared terms per target; the paraphrase table shows
strict and accepted-alternate columns side by side). With
`--vectors <docs-vectors.bin>` (or `--source-index <docs-index.sqlite>`) the table
gains two PR 2 rows: `vector_only` and `hybrid_rrf`. On the full 189,353-chunk index
with the pinned 768-d `bge-base-en-v1.5` model, `hybrid_rrf` scores 12/14 hit@1 and
0.905 MRR@5 on the lexical set and 4/10 strict / 9/10 accepted at hit@5 on the
paraphrase set (the lexical builders get 0/10 strict / 3/10 accepted); those are the
accepted PR 2 baseline numbers (details in `docs/offline-rag.md` §7.8 and §7.10).

## Asking the local model — `ask_docs.py`

```powershell
python ..\Reference\rag\ask_docs.py "How much chlorine per litre for clear water?"
python ..\Reference\rag\ask_docs.py --sources-only "sourdough starter"
python ..\Reference\rag\ask_docs.py --mode lexical "sourdough starter"
python ..\Reference\rag\ask_docs.py --gpu "What does the iFixit guide say about battery adhesive?"
python ..\Reference\rag\ask_docs.py --tools --gpu "How much chlorine per litre for clear water?"
```

1. **Retrieve.** SQLite chunks and ZIM hits are two separate ranked lists (BM25
   and Xapian scores are never compared) interleaved by rank position. The SQLite
   search runs in `--mode hybrid` by default (keyword + vector RRF, falling back
   to keyword when vectors are absent); `--mode lexical` / `--mode vector` pick
   one side. Budgets: `--sql-chunks 8`, at most `--sql-docs 4` documents,
   `--per-doc 2`, `--zim-per-zim 2`, `--zim-max 6` (`--no-zim` to skip ZIMs,
   `--zims` to limit them).
2. **Prompt.** The excerpts are numbered `[1..N]`; the model must cite every
   claim as `[n]` and quote the supporting words. Excerpts are dropped from the
   lowest rank until the prompt fits `--ctx` (default 8192, reserve
   `--answer-tokens` 512).
3. **Answer.** By default a free loopback port is picked and the drive's build is
   started (`AI\llama.cpp\cpu\llama-server.exe`, or `cuda\llama-server.exe` with
   `-ngl 99` and the Gemma 12B model for `--gpu`) and stopped again on exit,
   Ctrl-C and kill of the wrapper — no orphaned server (`--keep-server` opts
   out). An existing server is reused only when `GET /v1/models` confirms a live
   llama-server (probe port 8080, or an explicit `--port`), or when
   `--reuse-server` requires one; a port held by any other process is never
   mistaken for llama-server. Startup waits up to `--startup-timeout 600` s
   because the 6.8 GB Gemma model loads from the USB drive in ~2 minutes.
4. **Verify.** The `Sources` block comes from the retrieved excerpts, never
   from the model's text. The check flags an `[n]` that is not a retrieved
   source, an answer with no citation (`NO_SOURCE_FOUND` is the only accepted
   uncited reply), an `[n]` with no quote in its sentence, and a quote of 20+
   characters that is not found in the cited chunk (after normalising
   whitespace, markup, case, curly punctuation and de-hyphenated line breaks).

If the excerpts do not answer the question, the wrapper prints `NO_SOURCE_FOUND`
and exits without pretending to have a source.

**`--tools` (agentic loop).** With `--tools` the model runs retrieval itself over
a `llama-server --jinja` tool loop instead of the fixed retrieve-then-answer
flow: it can call `search_docs`, `read_doc`, `search_zim` and `read_zim_article`,
at most `--max-turns` tool rounds (default 4; then one last request is sent
without tools so it must answer from the collected sources). `--ctx` defaults to
16384 in that mode because the tool template and the tool results share the
window. Every chunk or article a tool returns is added to the same numbered
`[1..N]` `Sources` list, out-of-range or malformed tool arguments come back to
the model as error text, and the final answer goes through the same citation
check. The deterministic path stays the default.

## Wiring it into VS Code

VS Code 1.151 has two MCP configuration dialects:

- **Editor-managed** (`"servers"` object): profile `mcp.json`
  (`..\..\VSCode\data\user-data\User\mcp.json` in portable mode) or a
  workspace `.vscode\mcp.json`.
- **Copilot native** (`"mcpServers"` object): workspace-root `.mcp.json` or
  `~\.copilot\mcp-config.json`.

Two sample files are provided here:

- `mcp.json` - editor-managed format with `${env:SURVIVALONASTICK_PYTHON}` and
  `${env:SURVIVALONASTICK_DEV}` references. Copy it to
  `VSCode\data\user-data\User\mcp.json` when you start VS Code from
  `Start-DevShell.cmd` (that script sets both variables).
- `mcp.copilot.sample.json` - Copilot native format (`mcpServers`) for a
  workspace-root `.mcp.json`; the same environment variables are used.

Because environment variables are not set when VS Code is launched from a
desktop shortcut, the simplest option is the helper script, which writes the
configuration with the real drive-letter paths:

```powershell
# writes VSCode\data\user-data\User\mcp.json (profile config)
.\Enable-RagMcp.ps1

# also writes .vscode\mcp.json and .mcp.json into a project folder
.\Enable-RagMcp.ps1 -Workspace E:\Projects\myrepo
```

Restart VS Code afterwards and confirm `survivalOnAStickDocs` is running in the MCP
servers list. Existing entries in those files are preserved; only the
`survivalOnAStickDocs` server entry is added or replaced.

## Dependencies (vendored wheels)

`libzim` 4.1.0 (ZIM reading and search) and `pypdf` 7.4.2 (PDF text) live in
`vendor\` as unpacked wheels and are put on `sys.path` (and the DLL search path)
by `docsindex.py`. Set `SURVIVALONASTICK_VENDOR_DIR` to use another vendor folder.
`libzim` is GPL-3.0, `pypdf` is BSD-3-Clause — see `THIRD_PARTY.md`.

`numpy` 2.6.0 (BSD-3-Clause) is used for the PR 2 float16 vector sidecar and is
vendored under `vendor\py315\` only: its cp315 wheel is not abi3, so `vectors.py`
adds that folder to `sys.path` only when the running Python is 3.15 (the drive's
portable Python); other interpreters use their own numpy.

## Notes and limits

- FTS5 uses the `porter unicode61` tokenizer over an external-content table, so
  the chunk text is stored once; ranking is BM25. `vectors.py` holds the float16
  sidecar `docs-vectors.bin` next to the index: 112-byte header (`model_sha256`,
  dim 768, dtype float16, count) + `chunk_id` and 64-bit `content_hash` per row +
  the normalized float16 matrix + crc32 footer, loaded into RAM and refreshed
  when the file changes. `--embed` fills it incrementally (re-embeds on content
  hash change, prunes deleted chunks, checkpoints every 5,000 chunks).
- Corpus contents: tldr pages (CC-BY-4.0), PowerShell 7.7 cmdlet/conceptual
  markdown (CC-BY-4.0), CPython `Doc/**/*.rst` (PSF-2.0), RFCs (IETF/editor
  documents), the SurvivalOnAStick-authored field guides (CC0-1.0), and the operator's
  own EPUB/MOBI books (their own licences apply; not redistributed).
- The index database (`docs-index.sqlite`), its lock (`docs-index.lock`) and the
  vector sidecar (`docs-vectors.bin`, rebuilt by `--embed`) live next to this
  script. Delete the database to reset; the next `Update-DocsIndex.cmd` rebuilds
  it (run `--embed` again to refill the vectors).
- The MCP `initialize` call returns immediately; the incremental scan runs in a
  background thread, so the first search after a fresh start may not yet include
  newly added files.

Original Survival on a Stick content is CC0-1.0.
