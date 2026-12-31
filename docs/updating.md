# Updating Survival on a Stick Payload

Status: **update orchestrator available (`scripts/Update-SurvivalOnAStickAll.ps1`) — checks upstream versions, lets the operator select updates, then updates pins/cache/staging.**

Related: [payload.md](payload.md) · [offline-content.md](offline-content.md) · [../scripts/SurvivalOnAStick.PayloadManifest.json](../scripts/SurvivalOnAStick.PayloadManifest.json)

## How it works

`Update-SurvivalOnAStickAll.ps1` reads the payload manifest and uses each item's `updateCheck` recipe to find newer versions:

1. **Check** — queries the latest upstream version for every item that has an `updateCheck`:
   - `github` — latest GitHub release (or first release in the list with a matching asset, for example llama.cpp), picking the asset that matches `assetPattern` (optional `fileNameTemplate`, e.g. to give a generic upstream asset such as `app-release.apk` a descriptive drive name); with `tagArchive: true`, releases that ship no assets use the tag's source tarball instead (optional `urlTemplate`/`fileNameTemplate`);
   - `githubCommit` — latest commit on a GitHub branch (version = commit date); used for docs pinned to a commit, e.g. PowerShell-Docs;
   - `urlRegex` — a version regex on a directory index or vendor page, then builds the new URL from `urlTemplate` (optional `fileNameTemplate`);
   - `vscodeMarketplace` — latest version of a VS Code Marketplace extension (downloads the gzip-encoded VSIX);
   - `npm` — latest registry version for vendored JS libraries (`pmtiles`, `@protomaps/basemaps`);
   - `protomaps` — latest dated Protomaps Basemap daily build for the map extract.
2. **Select** — shows the numbered candidates (`Current -> Latest`) and asks which to apply. Interactive prompt by default; non-interactive via `-Select`.
3. **Apply** — for each selected update:
   - downloads to gitignored `payload/cache`, computes SHA-256;
   - updates the manifest pin (`version`, `url`, `fileName`, `sha256`, `sizeMb`, `status`, `checksumSource`; updates `launch` if it matched the old file name);
   - stages the verified file into `payload/staging/<folder>/`;
   - for vendored repo files (`npm` / GitHub `zipEntry`) refreshes `content/` and the manifest hash;
   - for the Protomaps map re-extracts the `.pmtiles` with `New-SurvivalOnAStickMap.ps1`.

It never writes to a removable drive and never changes unselected items.

## Usage

```powershell
# Check only (no prompt, no writes)
.\scripts\Update-SurvivalOnAStickAll.ps1 -CheckOnly

# Check and list items that have no automatic check recipe
.\scripts\Update-SurvivalOnAStickAll.ps1 -CheckOnly -IncludeManual

# Check, prompt for selection, then apply
.\scripts\Update-SurvivalOnAStickAll.ps1

# Non-interactive selection by id, number, range, or "all"
.\scripts\Update-SurvivalOnAStickAll.ps1 -Select rufus,bluescreenview
.\scripts\Update-SurvivalOnAStickAll.ps1 -Select 1,3-5
.\scripts\Update-SurvivalOnAStickAll.ps1 -Select all
.\scripts\Update-SurvivalOnAStickAll.ps1 -Select none
```

Selection prompt accepts numbers (`1,3`), ranges (`2-4`), `a`/`all`, or Enter to cancel.

### After applying

The orchestrator updates the manifest and staging only. Deploy to the drive with the existing scripts:

```powershell
# /Apps folders (extract/reinstall portable apps from cache)
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Apps -Apply

# /Dev, /Printing, /Torrents and /Net tool platforms (extract/reinstall from cache; data dirs and launchers are preserved)
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Dev -Folder Dev -Apply
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Printing -Folder Printing -Apply
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Torrents -Folder Torrents -Apply
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination E:\Net -Folder Net -Apply

# Other payload folders (ISO, AI, Kiwix, Recovery, ESP32, Maps, Radio, Docs, Torrents and Net content)
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E -Apply

# Refresh checksums and verify
.\scripts\New-SurvivalOnAStickManifest.ps1 -Root E:\
.\scripts\Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter E
```

`New-SurvivalOnAStickManifest.ps1` hashes the **static payload only** and writes `MANIFEST.scope.txt` beside the manifest; paths the drive rewrites (`__pycache__`, the RAG index, logs, `Torrents/Downloads`, SumatraPDF settings/cache) are skipped so a later verification is not broken by normal use. `-Full` hashes the whole drive for an archive snapshot. Because a full pass reads all ~237 GiB (~1.8 h hash + ~1.8 h verify), regenerate at Stage 8/9 sign-off and after large content changes, not after every edit — `Test-SurvivalOnAStickWriteVerification.ps1 -SkipHash` is the quick presence check in between. See [payload.md](payload.md#drive-manifest-scope).

Review `git diff scripts/SurvivalOnAStick.PayloadManifest.json` before committing manifest changes; new downloads are gitignored.

## GitHub API rate limits

GitHub's anonymous API allows 60 requests/hour. The script uses `$env:GITHUB_TOKEN` if set, otherwise `gh auth token` when the GitHub CLI is installed/logged in. If the limit is hit, the check reports `rate limit exceeded` and prints a hint; run `gh auth login` or pass `-GitHubToken`. Responses are cached per repository within a single run.

## Large updates

Updates estimated at **5 GB or more** (for example the full Wikipedia ZIM) are refused unless `-AllowLarge` is passed. Staging a 100+ GB file also needs that much free space in both cache and staging.

## Items without an automatic check

Items with no `updateCheck` recipe are listed under `Manual/no update check` with `-IncludeManual`; update those by hand in the manifest or add a recipe. As of 2026-12-26 that is:

- `chirp-windows` — CHIRP archive is behind Cloudflare (automated requests return 403); download via a browser and record SHA-256.
- `hwinfo` — hwinfo.com returned 403 to automated page requests; check the site manually.
- `hxd` — the official `mh-nexus.de` site returned 502; the pinned package is the PortableApps-format dev build.
- `occt` — version is rendered client-side on the OCCT site.
- `emsisoft-emergency-kit`, `adwcleaner`, `sysinternals-suite` — evergreen URLs with no version string to compare; check the page or file metadata manually.
- `dev-docset-python`, `dev-docset-nodejs`, `dev-docset-bash`, `dev-docset-cmake`, `dev-docset-sqlite` — rolling Dash/Zeal docset feeds without a versioned URL; re-pin the snapshot when a download fails its SHA-256 check.
- `docs-rfc-*` — plain-text RFCs are static; add new RFCs by hand when needed.
- `torrents-*` — repo-authored `content/Torrents/` files (README, catalogue, CSV, launchers); edit the content and re-stage. Catalogue entries (Kiwix ZIMs, ISOs, dumps) are dated snapshots refreshed by hand from publisher `.torrent` files.
- `net-*` — repo-authored `content/Net/` files (README, Net-Reference, VPN-Guide, network-tools.csv, launchers, templates); edit the content and re-stage. The pinned `/Net` tools have automatic checks: `wireguard-windows`, `openvpn-windows`, `tor-browser-portable`, `tor-expert-bundle` and `nmap-windows` use `urlRegex`; `angry-ip-scanner`, `winmtr`, `iperf3-windows`, `dnscrypt-proxy`, `caddy-windows` and `localsend-windows` use `github`.
- `mobile-readme`, `mobile-apple-guide`, `mobile-apps-csv` — repo-authored `content/Mobile/` files (phone guide, iPhone/iPad guide, apps catalogue); edit the content and re-stage. All 11 pinned `/Mobile` APKs (`organic-maps-android`, `mobile-kiwix`, `mobile-koreader-arm64`, `mobile-koreader-arm`, `mobile-pdfviewer`, `mobile-mpv`, `mobile-material-files`, `mobile-keepassdx`, `mobile-meshtastic`, `mobile-localsend`, `mobile-pocketpal`) use `github` update checks.
- `fieldops-emp-cisa-guidelines`, `fieldops-emp-commission-report` — static US Government PDFs with no versioned download URL; re-pin by hand if the publisher replaces the file.
- `esp32-micropython` — MicroPython's firmware files carry a date in the name and the site publishes no digest; check https://micropython.org/download/ESP32_GENERIC/ and re-pin by hand.
- `ai-model-*` (`ai-model-cpu`, `ai-model-gpu`, `ai-model-qwen35-9b`, `ai-model-qwen38-27b`, `ai-model-qwen38-27b-mmproj`, `ai-model-qwen3-coder-30b`, `ai-model-qwen4-35b-00001`, `ai-model-qwen4-35b-00002`, `ai-model-qwen4-35b-mmproj`) — GGUF model files from HuggingFace. The SHA-256 is the LFS oid at pin time; for two of them (`ai-model-qwen38-27b`, `ai-model-qwen4-35b-00001`) the repo has since re-uploaded a different file, so the manifest holds the local file's hash (recorded in the item notes). A model change is a deliberate operator choice (size/licence/VRAM fit), not an automated update — replace the file by hand, update the `sha256`/`sizeMb`/`notes` in the manifest, then regenerate `MANIFEST.sha256`.
- `vc-redist-x64` — the `aka.ms/vc14/vc_redist.x64.exe` permalink always serves the current Visual C++ Redistributable, so there is no version to compare; re-download and re-pin the SHA-256 by hand if `llama.cpp` starts failing with `0xC0000135`.
- `operator-supplied` items (Windows repair ISO, the `/Vault` container) are skipped until supplied.

## Adding an updateCheck recipe

Add an `updateCheck` object to a manifest item:

```json
"updateCheck": { "type": "github", "repo": "owner/repo", "assetPattern": "^name-[\\d.]+\\.exe$", "versionStrip": "^v" }
"updateCheck": { "type": "github", "repo": "BelfrySCAD/BOSL2", "tagArchive": true, "versionStrip": "^v", "urlTemplate": "https://codeload.github.com/BelfrySCAD/BOSL2/tar.gz/refs/tags/v{v}", "fileNameTemplate": "BOSL2-{v}.tar.gz" }
"updateCheck": { "type": "githubCommit", "repo": "MicrosoftDocs/PowerShell-Docs", "ref": "main", "fileNameTemplate": "PowerShell-Docs-{v}.tar.gz" }
"updateCheck": { "type": "urlRegex", "url": "https://vendor/page", "pattern": "Version (?<v>\\d+\\.\\d+)", "urlTemplate": "https://vendor/file-{v}.zip", "fileNameTemplate": "vendor-{v}.zip" }
"updateCheck": { "type": "vscodeMarketplace", "extensionId": "ms-python.python" }
"updateCheck": { "type": "npm", "package": "package-name", "entry": "dist/file.js" }
"updateCheck": { "type": "protomaps", "maxZoom": 5 }
```

Optional `urlRegex` fields: `versionFilter` (regex to reject unwanted branches, e.g. betas), `versionTransform` (`underscoreToDot`), and `{v_us}` in `urlTemplate` (version dots replaced with underscores). `github` supports `releaseList` (scan recent releases for a matching asset, needed for llama.cpp's build tags), `fileNameTemplate` (rename the matched asset in the manifest and staging using `{v}`; used for Android APKs whose upstream asset names are generic), `zipEntry` (extract a single file from the release zip into a `repo` content file) and `tagArchive` (source tarball for tags without release assets). Items decoded after download (Marketplace VSIX) carry `"encoding": "gzip"` on the manifest item, which `Get-SurvivalOnAStickPayload.ps1` and the orchestrator both honour.

## Tests

Payload tooling tests (including mocked update-check, selection, and apply cases) run with:

```powershell
Invoke-Pester -Path .\scripts\tests
```
