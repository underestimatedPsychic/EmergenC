# Offline Knowledge Index (`/Docs/Index`)

This folder holds the machine-friendly documentation corpus and the instructions
for searching it offline with the local FTS5 index and the MCP docs server.

## What is here

| Path | Contents |
|---|---|
| `rfc/rfc-index.txt` | Master index of all RFCs (number, title, status) |
| `rfc/rfc*.txt` | Curated set of core Internet/network RFCs (see below) |
| `rfc/` (rest) | Add more plain-text RFCs from https://www.rfc-editor.org/rfc/ while online |

The RFC set: 768 (UDP), 791 (IPv4), 792 (ICMP), 793 + 9293 (TCP), 826 (ARP),
854 (Telnet), 1034 + 1035 (DNS), 1180 (TCP/IP tutorial), 1918 (private
addresses), 2131 + 2132 (DHCP), 2460 (IPv6), 3339 (date/time), 3550 (RTP),
3986 (URI), 4122 (UUID), 5321 (SMTP), 5322 (Internet message format), 7252
(CoAP), 8446 (TLS 1.3), 9110 (HTTP semantics), 9111 (HTTP caching), 9112 (HTTP/1.1).
Each file is the unmodified IETF/editor plain text.

Other corpora live next to this folder on the drive and are indexed too:

- `/Dev/Reference/tldr`, `/Dev/Reference/PowerShell-docs`, `/Dev/Reference/Python-Doc`
- the authored field guides under `/Comms`, `/Bench`, `/Power`, `/Mobility`, `/FieldOps`,
  `/Docs`, `/Recovery`, `/Printing`

## Searching offline

`mcp-docs-server.py` (in `/Dev/Reference/rag/`) builds a SQLite FTS5 index
(`docs-index.sqlite`) from all the corpora and exposes it as an MCP stdio server
and a CLI.

```powershell
# from a shell started with /Dev/Start-DevShell.cmd so python is the portable one
python ..\..\Dev\Reference\rag\mcp-docs-server.py --stats
python ..\..\Dev\Reference\rag\mcp-docs-server.py --search "water treatment chlorine dose"
python ..\..\Dev\Reference\rag\mcp-docs-server.py --search "torque spec wheel"
python ..\..\Dev\Reference\rag\mcp-docs-server.py --search "1918 private address"
python ..\..\Dev\Reference\rag\mcp-docs-server.py --rebuild-index
```

For VS Code agents: run `..\..\Dev\Reference\rag\Enable-RagMcp.ps1` (optionally
`-Workspace <project>`) to write the MCP configuration; it uses the real drive
paths.

## Index notes

- Index scope: markdown, reStructuredText, plain text and HTML (headings
  preserved; scripts/styles stripped). CSV and ZIM files are not indexed.
- The index file (`docs-index.sqlite` in `/Dev/Reference/rag/`) is generated on
  the drive, not shipped. It is rebuilt automatically when missing or when the
  index version changes; run `--rebuild-index` after editing docs.
- No embeddings or external models are used: ranking is SQLite FTS5 bm25 over
  OR-ed quoted terms. Keep queries to a few specific words.
- To add more content: drop `.md`, `.txt`, `.rst` or `.html` files into one of
  the corpus folders below the size cap (2 MB each), or add RFCs to `rfc/`, then
  rebuild the index.

## Provenance and licenses

- RFC text: IETF Trust / RFC Editor documents (see each document's
  copyright notice; free to copy and distribute per the IETF Trust licence).
- tldr pages: CC-BY-4.0. PowerShell docs: CC-BY-4.0. CPython Doc: PSF-2.0.
- Authored Survival on a Stick guides: CC0-1.0.

Original Survival on a Stick content in this folder is CC0-1.0.
