# Offline docs search (RAG) and MCP server

`mcp-docs-server.py` indexes the offline documentation on the drive into a local
SQLite FTS5 database and exposes it as a Model Context Protocol (MCP) stdio
server and as a small command-line search tool.

Corpora indexed (when present):

| Corpus | Source folder |
|---|---|
| `tldr` | `Dev\Reference\tldr` (tldr-pages markdown) |
| `PowerShell-docs` | `Dev\Reference\PowerShell-docs` (PowerShell 7.7 markdown) |
| `Python-Doc` | `Dev\Reference\Python-Doc` (CPython `Doc\**\*.rst`) |
| `rfc` | `Docs\Index\rfc` (plain-text RFCs + `rfc-index.txt`) |
| `Docs`, `Comms`, `Bench`, `Power`, `Mobility`, `FieldOps`, `Recovery`, `Printing` | the authored HTML/markdown field guides in those top-level folders |

HTML files are converted to text with their h1&ndash;h3 headings preserved, so the
same chunker works for markdown, reStructuredText and HTML. Sample queries:
`--search "git commit amend"`, `--search "water treatment chlorine dose"`,
`--search "torque spec"`, `--search "1918 private address"`.

It uses only the Python standard library, so it runs with the portable Python
on this drive (`..\..\Python\python.exe`) and nothing is downloaded.

## Quick check from a shell

```powershell
# open Start-DevShell.cmd first so `python` resolves to the portable interpreter
python ..\Reference\rag\mcp-docs-server.py --stats
python ..\Reference\rag\mcp-docs-server.py --search "git commit amend"
python ..\Reference\rag\mcp-docs-server.py --rebuild-index
```

The first run builds `docs-index.sqlite` here (a few seconds, a few MB). The
index version is stored in the database; after documentation updates run
`--rebuild-index` (or delete the `.sqlite` file) and the next run rebuilds it.

## Tools exposed over MCP

| Tool | Arguments | Returns |
|------|-----------|---------|
| `search_docs` | `query`, `limit` (1-25, default 8) | Best matching chunks with file path, title and a highlighted snippet |
| `read_doc` | `path` (Reference-relative), `max_chars` | The document text (path is restricted to the Reference folder) |
| `list_sources` | none | Document and chunk counts per corpus |

## Wiring it into VS Code

VS Code 1.151 has two MCP configuration dialects:

- **Editor-managed** (`"servers"` object): profile `mcp.json`
  (`..\..\VSCode\data\user-data\User\mcp.json` in portable mode) or a
  workspace `.vscode\mcp.json`.
- **Copilot native** (`"mcpServers"` object): workspace-root `.mcp.json` or
  `~\.copilot\mcp-config.json`.

Two sample files are provided here:

- `mcp.json` - editor-managed format with `${env:EMERGENC_PYTHON}` and
  `${env:EMERGENC_DEV}` references. Copy it to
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

Restart VS Code afterwards and confirm `emergencDocs` is running in the MCP
servers list. Existing entries in those files are preserved; only the
`emergencDocs` server entry is added or replaced.

## Notes and limits

- FTS5 is used for ranking (bm25); queries are OR-ed quoted tokens, so extra
  words widen the search. Use a few specific terms for best results.
- Corpus contents: tldr pages (CC-BY-4.0), PowerShell 7.7 cmdlet/conceptual
  markdown (CC-BY-4.0), CPython `Doc/**/*.rst` (PSF-2.0), RFCs (IETF/editor
  documents), and the EmergenC-authored field guides (CC0-1.0). Kiwix ZIM
  archives and Zeal docsets are not indexed here - use Kiwix/Zeal for those.
- The index database lives on the drive (`docs-index.sqlite`). Delete it to
  reset; it is rebuilt on the next run.

Original EmergenC content is CC0-1.0.
