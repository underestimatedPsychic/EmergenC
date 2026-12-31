# `/Dev` — Offline Development Platform

Status: **pinned, staged, extracted, and host smoke-tested (2026-12-26)** — 38 manifest items (9 toolchains incl. VS Code, 5 Zeal docsets, 3 reference sets, 9 VSIX extensions, 12 repo-authored helpers). Extracted in place on the drive `D:\Dev` on 2026-12-29 (`Update-SurvivalOnAStickPortableTools.ps1 -Destination D:\Dev -Folder Dev -Apply`: 19 items `Extracted` from the verified payload cache, `D:\Dev\tools-manifest.json` written, VS Code `data\` preserved). Not yet rehearsed inside a clean offline VM. Register: [payload.md](payload.md). Licenses: [THIRD_PARTY.md](../THIRD_PARTY.md).

## Why

The rest of the drive is built for rescue and reference. `/Dev` adds the ability to *work* offline after reaching a machine: open and edit code, run Python/PowerShell/Node/.NET scripts for repairs, compile C/C++ with a real toolchain, browse offline documentation, and (optionally) run a local LLM with a chat/autocomplete front end. Everything extracts into the drive; nothing installs to the host; caches and `HOME` are pointed back at the drive by a launcher.

## Drive layout

```
/Dev/
  README.html                 index page (paths, quick start, offline AI, caveats)
  Start-DevShell.cmd/.ps1     opens pwsh with every toolchain on PATH and caches on the drive
  VSCode/                     VS Code 1.151.1 portable (data/ = user data + extensions, preserved on upgrade)
    data/user-data/User/      settings.json, chatLanguageModels.json (seeded)
  PowerShell/                 pwsh 7.7.1
  Python/                     CPython 3.15.3 (pip, tkinter, bundled Doc)
  Git/                        PortableGit 2.56.1.2 (Git Bash included)
  Node/                       Node.js 26.15.1 LTS + npm
  dotnet/                     .NET SDK 10.0.405 (relocatable)
  w64devkit/                  MinGW-w64 GCC 16.2.0 / G++ / GNU Make 4.4.1 / BusyBox
  CMake/                      CMake 4.5.2
  Zeal/                       Zeal 0.9.2 portable docs browser (zeal.ini, session.toml next to the exe)
    docsets/                  Python, NodeJS, Bash, CMake, SQLite docsets
  Extensions/                 9 offline .vsix + Install-VSCodeExtensions.cmd/.ps1
  Reference/
    tldr/                     tldr-pages 2.3 (7788 markdown pages)
    PowerShell-docs/          MicrosoftDocs/PowerShell-Docs reference/7.7 + includes (483 markdown files)
    Python-Doc/               CPython Doc/**/*.rst (557 files)
    rag/                      mcp-docs-server.py, mcp.json, Enable-RagMcp.ps1, README.md
  Docsets/                    original docset .tgz archives (re-extractable)
  Home/                       created on first Start-DevShell run (HOME, dotnet/NuGet, pip, npm, shell history)
```

The manifest `folder` for the tool archives is `Dev`, so `Get-SurvivalOnAStickPayload.ps1 -Download` stages them under `payload/staging/Dev` and `Install-SurvivalOnAStickPayload.ps1 -Apply` copies archives plus repo-authored helpers onto the drive; `Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Dev -Folder Dev -Apply` extracts the tool/reference/docset archives into the folders above.

## Inventory (pinned 2026-12-26)

| Item id | Component | Version | Source | Download | License |
|---|---|---|---:|---:|---|
| `dev-vscode` | VS Code (Windows x64 zip, portable) | 1.151.1 | `update.code.visualstudio.com/1.151.1/win32-x64-archive/stable` | 348 MB | MIT (source) / Microsoft Software License Terms (binaries) |
| `dev-powershell` | PowerShell | 7.7.1 | GitHub `PowerShell/PowerShell` release asset | 110 MB | MIT |
| `dev-python` | CPython relocatable zip | 3.15.3 | `python.org/ftp/python/3.15.3/python-3.15.3-amd64.zip` | 34 MB | PSF-2.0 |
| `dev-git` | Git for Windows PortableGit | 2.56.1.2 | GitHub `git-for-windows/git` release asset (`.7z.exe`) | 66 MB | GPL-2.0 |
| `dev-node` | Node.js LTS | 26.15.1 | `nodejs.org/dist/v26.15.1/node-v26.15.1-win-x64.zip` | 39 MB | MIT |
| `dev-dotnet-sdk` | .NET SDK (LTS) | 10.0.405 | `builds.dotnet.microsoft.com/dotnet/Sdk/10.0.405/...zip` | 290 MB | MIT |
| `dev-w64devkit` | w64devkit (GCC/G++, make, BusyBox) | 2.12.1 | GitHub `skeeto/w64devkit` release asset | 66 MB | Unlicense (bundled components keep their licenses) |
| `dev-cmake` | CMake | 4.5.2 | GitHub `Kitware/CMake` release asset | 54 MB | BSD-3-Clause |
| `dev-zeal` | Zeal portable docs browser | 0.9.2 | GitHub `zealdocs/zeal` portable asset | 121 MB | GPL-3.0 |
| `dev-docset-{python,nodejs,bash,cmake,sqlite}` | Dash/Zeal docsets | 2026-12-26 snapshot | `kapeli.com/feeds/*.tgz` | 51 MB | upstream doc licenses |
| `dev-ref-tldr` | tldr-pages (en) | 2.3 | GitHub `tldr-pages/tldr` release asset | 3.3 MB | CC-BY-4.0 |
| `dev-ref-cpython-doc` | CPython Doc `.rst` sources | 3.15.3 | `codeload.github.com/python/cpython/tar.gz/refs/tags/v3.15.3` | 33 MB | PSF-2.0 |
| `dev-ref-powershell-docs` | PowerShell 7.7 markdown docs | commit `7fc681d` (2026-12-17) | `codeload.github.com/MicrosoftDocs/PowerShell-Docs/tar.gz/<sha>` | 28 MB | CC-BY-4.0 |
| `dev-vsix-*` | VSIX: `ms-python.python` 2026.15.2026121701, `ms-python.vscode-pylance` 2026.4.103, `ms-python.debugpy` 2026.7.13511011, `ms-python.vscode-python-envs` 1.47.2026121601, `ms-vscode.powershell` 2026.1.2, `ms-vscode.cpptools` 1.36.0, `ms-dotnettools.csharp` 11.17.17, `ms-dotnettools.vscode-dotnet-runtime` 3.2.0, `ggml-org.llama-vscode` 0.0.82 | as listed | Marketplace `vspackage` (gzip-encoded) | 376 MB | MIT / Microsoft Software License Terms |
| `dev-*` (repo) | README, dev shell, VS Code settings + model config, extension installer, RAG MCP server + configs | 1.0 | `content/Dev/` | 35 KB | CC0-1.0 |

Total: ~1.6 GB download, ~4.0 GB extracted (plus the archives kept on the drive).

## Installation (from a connected host)

```powershell
.\scripts\Get-SurvivalOnAStickPayload.ps1 -Download                       # stages pinned + repo items (or -ItemId dev-*)
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E -Apply       # copies /Dev archives and repo helpers
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Dev -Folder Dev -Apply
```

`Update-SurvivalOnAStickPortableTools.ps1` needs `7z.exe` (PortableGit/w64devkit `.7z.exe`) and `tar.exe` (Windows bsdtar, since Windows 10 1803) on the host that performs the extraction.

## On the drive (no host installs)

1. **`Start-DevShell.cmd`** — opens pwsh (portable 7.7.1 when present) with `pwsh`, `python`, `git`, `node`, `gcc`/`make`, `cmake`, `dotnet` and `code` resolved from `/Dev`, and sets `HOME`, `DOTNET_ROOT`, `DOTNET_CLI_HOME`, `NUGET_PACKAGES`, `PIP_CACHE_DIR`, `NPM_CONFIG_CACHE`, `SURVIVALONASTICK_DEV`, `SURVIVALONASTICK_PYTHON`. It prints the detected versions and leaves the session open.
2. **`VSCode\Start-VSCode.cmd`** (or `code` from the dev shell) — portable VS Code. `data/` next to `Code.exe` holds `user-data` and `extensions`, so the profile travels with the drive (`update.mode`/telemetry/extension auto-update are disabled in the seeded settings).
3. **`Extensions\Install-VSCodeExtensions.cmd`** — installs the 9 bundled VSIX files into `VSCode\data\extensions` in dependency order (Python tools before the Python extension, .NET Install Tool before C#). Requires no network.
4. **Offline AI** — `data/user-data/User/chatLanguageModels.json` defines a *Custom Endpoint* BYOK group "Local llama.cpp" (`http://127.0.0.1:8080/v1/chat/completions`, model id `local-model`, `chat-completions`). Start `llama-server.exe -m <model>.gguf --alias local-model --port 8080` from `/AI/llama.cpp` and pick the group in the chat model picker. `chat.agentHost.byokModels.enabled` is pre-seeded so BYOK also works in the Copilot harness; the Local harness needs no setting. `ggml-org.llama-vscode` provides local FIM autocomplete against a llama.cpp server.
5. **Reference lookup** — Zeal (`Zeal\zeal.exe`) with the seeded docsets; `python Reference\rag\mcp-docs-server.py --search "..."`; or `Reference\rag\Enable-RagMcp.ps1` to register the MCP server with VS Code (writes profile `mcp.json`, optionally workspace `.vscode\mcp.json` and `.mcp.json`).

## Offline RAG / MCP server and Q&A with citations

`content/Dev/Reference/rag/` holds the offline document index: `docsindex.py` (schema v3, extractors, search, ZIM access), `mcp-docs-server.py` (MCP stdio server + CLI), `ask_docs.py` (retrieve → prompt → answer, with `Sources` and a citation check), `Update-DocsIndex.cmd`, `Ask-Docs.cmd` and the unit suite `tests/test_docsindex.py`. Full design, trade-offs and measurements: [`offline-rag.md`](offline-rag.md).

- **Indexed:** authored field guides (`Docs`, `Comms`, `Bench`, `Power`, `Mobility`, `FieldOps`, `Recovery`, `Printing`) in HTML/MD/txt plus PDFs; the Dev reference (`tldr`, `PowerShell-docs`, `Python-Doc`); the RFC set; the operator's EPUB and MOBI books under `Docs\Books`; the embedded PDFs of the four index-less ZIM shelves (as virtual documents `<zim>::<entry>`). **Indexed ZIM archives** (Wikipedia, iFixit, Stack Exchange, NHS) are registered in `zim_sources` and searched at query time through libzim — their articles are never copied into SQLite.
- **Storage:** `docs-index.sqlite` next to the scripts: `documents`, `chunks`, external-content `chunks_fts` (`porter unicode61`, BM25) and `zim_sources`. All paths are drive-root-relative POSIX, so a different drive letter reuses the index without a re-index.
- **Incremental ingest:** `Update-DocsIndex.cmd` / `--update-index` (blocking) and the MCP server's background daemon thread at startup share one writer path: stat-compare `(size, mtime)` + extractor version, replace changed chunks, drop deleted files, record per-file `error`/`empty`, rebuild on schema bump, move a corrupt database to `.corrupt` (never on a lock error). Writers serialise on `docs-index.lock` with `msvcrt.locking` (OS-released, so no stale lock).
- **MCP tools:** `search_docs` (`mode` = hybrid default / lexical / vector), `read_doc` (drive-relative; binary docs read from indexed text), `list_sources`, `search_zim`, `read_zim_article`, `list_zims`. CLI: `--update-index`, `--rebuild-index`, `--embed` (`--gpu` for CUDA bulk), `--stats`, `--verify`, `--search` (`--mode`), `--read`, `--search-zim`, `--list-zims`.
- **Query building:** stopword-stripped `porter` AND matches first, backfilled with the same terms OR-ed up to `limit` (chunk ids already returned skipped); `mode="and"`/`"or"` run a single query. `search_docs` / `search_ex` add `hybrid` (default: Reciprocal Rank Fusion, k = 60, over the keyword AND-match top-50 and the vector top-50 of the float16 `docs-vectors.bin` sidecar, one vote per document per list), `vector` (cosine only) and `lexical` (keyword only), falling back to keyword results with a stated reason when the sidecar, numpy, the CPU embedding server or the pinned `bge-base-en-v1.5` model is unavailable. `--embed` builds/extends the sidecar (incremental by chunk id + content hash, checkpoints every 5,000 chunks); `--stats` prints `Vectors:` coverage. `content/Dev/Reference/rag/benchmark.py` compares the `unicode61` OR builder, `porter` OR, `porter` AND only and the shipped `porter` AND→OR backfill on 14 exact/lexical queries (shipped builder leads: 12/14 hit@1, 0.893 MRR@5 vs 10/14 and 0.792) and 10 paraphrase queries (every lexical builder 0/10 at hit@10, 3/10 acc@5 on accepted alternates — the PR 2 hybrid gate); with `--vectors` the tables add `vector_only` and `hybrid_rrf` rows (768-d bge-base, 189,353 rows: hybrid 12/14 hit@1 and 0.905 MRR@5 on the lexical set; paraphrase strict 4/10, accepted 9/10).
- **Chunk cap:** every chunk body is at most 1,300 characters (`split_oversize` word/hard split); measured across the 189,353-chunk drive index the max is 1,300 chars (p99 1,298) and a 165-chunk bge tokenizer sample on the earlier 152,786-chunk index had max 412 tokens (0 over 512). PR 2 keeps a defensive token-split guard anyway, since dense text can tokenize near the limit.
- **`ask_docs.py`:** explicit per-source budgets (SQLite list and ZIM list ranked separately, interleaved by rank position, never a BM25-vs-Xapian score comparison), `--mode hybrid|lexical|vector` for the SQLite search (hybrid by default), a context budget that drops the lowest-ranked excerpts, a `llama-server` lifecycle that starts the drive's build on a free loopback port and stops it on exit/interrupt and reuses an existing server only when `/v1/models` confirms a live llama-server (or with `--reuse-server`; `--port` may name it), the CPU query-embedding server stopped right after retrieval, a `Sources` block built from the retrieved excerpts, and a citation check (unknown `[n]`, zero-citation answer, `[n]` with no quote, quote not found after normalisation incl. de-hyphenation). The prompt includes a quoted-citation example for small models. `--tools` adds an optional multi-turn `llama-server --jinja` loop where the model calls `search_docs` / `read_doc` / `search_zim` / `read_zim_article` itself (max `--max-turns` tool rounds, default 4, then one no-tools answer request; `--ctx` defaults to 16384 there), accumulating every returned chunk/article into the same `[1..N]` `Sources` list and running the same citation check; malformed tool arguments and a server HTTP 400 end the loop cleanly with the collected sources, and no llama-server child is left behind.
- **Dependencies:** vendored wheels in `Dev\Reference\rag\vendor\` (`libzim` 4.1.0, GPL-3.0; `pypdf` 7.4.2, BSD-3-Clause) and `vendor\py315\` (`numpy` 2.6.0, BSD-3-Clause; loaded only on Python 3.15), hash-pinned manifest items `dev-rag-vendor-libzim` / `dev-rag-vendor-pypdf` / `dev-rag-vendor-numpy` (`installType: zip`, `targetFolder: Reference/rag/vendor`, `sharedTarget: true`). `SURVIVALONASTICK_VENDOR_DIR` overrides the vendor folder.
- **`llama.cpp` on the drive:** `AI\Extract-LlamaCpp.cmd` extracts the four zips in place into `AI\llama.cpp\cpu\`, `cuda\` and `vulkan\` (the manifest's `llama-cpp-win-*` items now carry `installType: zip` + `targetFolder` and pinned SHA-256 values).
- **PR 2 (complete, 2026-12-30):** Task 0 spike, Task 1 vector sidecar (`vectors.py`, float16 `docs-vectors.bin`, numpy 2.6.0 under `vendor\py315\`), Task 2 hybrid RRF search (`docsindex.search_ex`, MCP/CLI `--mode` / `--embed` / `Vectors:` stats, `benchmark.py` `vector_only` / `hybrid_rrf` rows), Task 3 (pinned `bge-base-en-v1.5-f16`, 189,353 chunks embedded, 280.3 MB sidecar, document-level RRF) and Task 4 (`ask_docs.py --tools`, the agentic `--jinja` tool loop) are recorded in [`offline-rag.md`](offline-rag.md) §7.7–7.10. Accepted baseline (§7.10): lexical set 12/14 hit@1, 14/14 hit@5, 0.905 MRR@5; paraphrase accepted@5 9/10 and strict hit@5 4/10; warm query 0.39–0.50 s; cold first query ≈ 8.3 s (sidecar read with `FILE_FLAG_NO_BUFFERING`); 0 failed chunks. The two fix options the operator declined (int8 sidecar ≈ 142 MiB; cross-encoder reranker) and the rejected Qwen3-Embedding-0.6B spike are recorded there for a future session. Issue #1 closed.

## Update checks

| Item(s) | `updateCheck` | Notes |
|---|---|---|
| `dev-vscode` | `urlRegex` on `https://update.code.visualstudio.com/api/releases/stable` with `fileNameTemplate` | Picks the highest stable version from the JSON list |
| `dev-powershell`, `dev-git`, `dev-cmake`, `dev-w64devkit`, `dev-zeal`, `dev-ref-tldr` | `github` (asset pattern + `versionStrip`) | Latest non-prerelease release with a matching x64 asset |
| `dev-python`, `dev-ref-cpython-doc` | `urlRegex` on the Python Windows downloads page | Avoids the 3.16.0-alpha directory; the `.zip` / tag tarball is derived from the stable version |
| `dev-dotnet-sdk` | `urlRegex` on `.../Sdk/10.0/latest.version` | Channel (10.0) is baked into the recipe; change it manually when moving to a new LTS |
| `dev-node` | `urlRegex` on `nodejs.org/dist/index.json` | Regex matches only entries with a named `lts` value, so current releases are ignored |
| `dev-ref-powershell-docs` | `githubCommit` (`MicrosoftDocs/PowerShell-Docs@main`) | Version = commit date (`yyyy-MM-dd`); downloads `codeload .../tar.gz/<sha>` with `fileNameTemplate` |
| `dev-vsix-*` | `vscodeMarketplace` | Marketplace `extensionquery` for the latest version; apply decodes the gzip envelope (`encoding: gzip`) |
| `dev-docset-*` | none (manual) | Rolling feeds without a versioned URL; re-pin the snapshot when a download fails its SHA-256 check |

`Update-SurvivalOnAStickAll.ps1` therefore reports the `Dev` items alongside the rest; `-Select` applies only the chosen ones and stages the new archives for the next install run.

## Verified behaviour (host, 2026-12-26)

Extraction into `C:\ec-dev-test` via `Update-SurvivalOnAStickPortableTools.ps1 -Folder Dev -Apply` (17 tool/reference items, `tools-manifest.json` written):

- `pwsh` 7.7.1, `python` 3.15.3 (`pip` 26.3, `tkinter`, SQLite FTS5), `git` 2.56.1.windows.2, `node` v26.15.1 (npm 11.21.3), `dotnet` 10.0.405 (`--list-sdks` shows the drive SDK), `gcc` 16.2.0, GNU Make 4.4.1, `cmake` 4.5.2.
- `Start-DevShell.ps1` resolves every tool from `/Dev`, sets `SURVIVALONASTICK_DEV`, `SURVIVALONASTICK_PYTHON`, `HOME` and `DOTNET_ROOT`, and prints the banner.
- `VSCode\bin\code.cmd --version` → `1.151.1` / `5333c1dd…` / `x64`; `data\user-data\User\settings.json` and `chatLanguageModels.json` survive re-extraction (`preserve: data`), and the archive keeps its `5333c1dd67/` resources folder next to `Code.exe` (flattening it breaks `bin\code.cmd`).
- `Install-VSCodeExtensions.ps1` installed 9 of 9 VSIX offline into `data\extensions`; `code --list-extensions --show-versions` lists them with the pinned versions.
- `mcp-docs-server.py`: index build (8827 docs / 41641 chunks), `--stats`, `--search`, and an MCP stdio session (`initialize`, `tools/list`, `search_docs`, `read_doc`, path traversal refused, unknown tool/method errors) all behave as expected.
- `Enable-RagMcp.ps1` wrote `VSCode\data\user-data\User\mcp.json` and (with `-Workspace`) `.vscode\mcp.json` + `.mcp.json`, merging idempotently.
- `Zeal\zeal.exe` starts, writes `zeal.ini` (`[docsets] path=docsets`) and `session.toml` next to the exe, and registers the 5 seeded docsets in `Zeal\docsets`. Qt WebEngine still writes its shader/pipeline cache to `%LOCALAPPDATA%\Zeal\Zeal\cache` — the only host-side write observed.

## Known issues and caveats

- **Copilot Chat is built in** to VS Code 1.151 (`github.copilot-chat` 0.79.0); the Marketplace's 0.48.1 VSIX cannot be installed ("cannot be downgraded"), so it is not part of the bundle. Offline chat still works through the BYOK `chatLanguageModels.json` entry; GitHub-service features (semantic search, Copilot inline suggestions, embeddings) need a network connection.
- **PowerShell extension** declares the legacy dependency id `vscode.powershell`; installation succeeds anyway, but a dependency warning may appear.
- **C# extension** wants the bundled .NET Install Tool and an offline .NET runtime; point it at `Dev\dotnet` (on `PATH` in the dev shell) or it will try to download a runtime.
- **Zeal QtWebEngine cache** goes to `%LOCALAPPDATA%\Zeal\Zeal\cache` (small); everything else stays next to `zeal.exe`.
- **Dash docset feeds** are rolling snapshots pinned 2026-12-26; if upstream rebuilds them the SHA-256 check will fail until the snapshot is re-pinned.
- **Reference subsets** are deliberate: PowerShell 7.7 cmdlet/conceptual markdown and CPython `Doc/**/*.rst` only (no images/build scaffolding, no other doc versions).
- **VS Code portable TMP**: temp files use the host temp folder unless an empty `VSCode\data\tmp` directory exists.
- **`tar.exe`** (Windows bsdtar) is required on the staging host for `tar`/`tgz` extraction (reference docs; Zeal docsets). The drive itself needs no extra tools at runtime.
- Not included (deferred): other language toolchains (Rust, Go, Java, .NET Framework targeting packs), Windows SDK, Visual Studio Build Tools, other docsets (C/C++ and .NET docsets are not available as free Dash feeds), and .vsix export tooling for extensions that are not in the bundle.
