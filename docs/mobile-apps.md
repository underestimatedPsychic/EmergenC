# Mobile Apps & Phone/Tablet Pack — `/Mobile`

Status: **authored, pinned, and staged (2026-12-29)** — 11 pinned Android APKs (Kiwix, Organic Maps, KOReader arm64 + arm, GrapheneOS PdfViewer, mpv-android, Material Files, KeePassDX, Meshtastic, LocalSend, PocketPal AI), 3 repo-authored files (`README.html`, `iPhone-iPad.html`, `mobile-apps.csv`), and an iPhone/iPad App Store guide. Downloads were SHA-256 verified and every APK's package id/version was read from its `AndroidManifest.xml`. Not yet rehearsed on a phone/tablet or on the Stage 7 drive. Register: [payload.md](payload.md). Licences: [THIRD_PARTY.md](../THIRD_PARTY.md).

## Why

The drive was Windows-first with one stray Organic Maps APK under `/Maps/Android`; nothing else let an Android phone or tablet use the drive's content while the drive is plugged in. The pack puts a single folder on the drive with:

- **readers** — Kiwix Android for the ZIM library, KOReader for EPUB/PDF/DjVu/CBZ, GrapheneOS PdfViewer for quick PDFs;
- **offline maps** — Organic Maps (moved here from `/Maps/Android`), with the drive's PMTiles basemaps explained for the laptop viewer and LAN-to-phone;
- **field glue** — Material Files (USB-OTG/exFAT browsing), Meshtastic (pairs with the `/Comms` radios/firmware), KeePassDX (KeePass `.kdbx`), LocalSend (phone↔PC pairing with `/Net`), mpv-android (media), PocketPal AI (runs `/AI` GGUF models on-device);
- **Apple with no friction** — iOS/iPadOS has no installable files (App Store only), so `iPhone-iPad.html` lists the free App Store equivalents and how to read the drive through the Files app.

## What was added

| Item | File | Version | Size | Licence | Notes |
|---|---|---|---:|---|---|
| `mobile-kiwix` | `Kiwix-Android-4.1.0-universal.apk` | 4.1.0 | 94.45 MB | GPL-3.0 | Universal (all ABIs); offline ZIM reader (`org.kiwix.kiwixmobile.standalone`) |
| `organic-maps-android` | `OrganicMaps-26122602-web-release.apk` | 2026.12.26-2 | 63.08 MB | Apache-2.0 | Moved from `/Maps/Android`; offline vector maps (`app.organicmaps.web`); download regions in-app while online |
| `mobile-koreader-arm64` | `koreader-android-arm64-v2026.07.1.apk` | 2026.07.1 | 28.69 MB | AGPL-3.0 | Reader for modern arm64 devices (`org.koreader.launcher`) |
| `mobile-koreader-arm` | `koreader-android-arm-v2026.07.1.apk` | 2026.07.1 | 27.74 MB | AGPL-3.0 | Same app for older 32-bit ARM devices |
| `mobile-pdfviewer` | `GrapheneOS-PdfViewer-33.apk` | 33 | 4.61 MB | MIT | Permission-free pdf.js PDF viewer (`app.grapheneos.pdfviewer`); upstream asset is misspelled `PdfViwer-33.apk` |
| `mobile-mpv` | `mpv-android-2026-09-17-arm64-v8a.apk` | 2026-09-17 | 32.70 MB | MIT | Local video/audio player (`is.xyz.mpv`) |
| `mobile-material-files` | `MaterialFiles-1.7.5-universal.apk` | 1.7.5 | 13.11 MB | GPL-3.0 | Universal file manager with USB-OTG/exFAT + SMB (`me.zhanghai.android.files`) |
| `mobile-keepassdx` | `KeePassDX-4.6.3-libre.apk` | 4.6.3 | 15.62 MB | GPL-3.0 | KeePass `.kdbx` manager, libre build (`com.kunzisoft.keepass.libre`) |
| `mobile-meshtastic` | `Meshtastic-Android-2.8.6-foss-universal.apk` | 2.8.6 | 64.93 MB | GPL-3.0 | Meshtastic radios over Bluetooth, FOSS universal build (`com.geeksville.mesh`) |
| `mobile-localsend` | `LocalSend-1.19.1-android-arm64v8.apk` | 1.19.1 | 44.72 MB | Apache-2.0 | Phone↔PC LAN transfer (`org.localsend.localsend_app`); pairs with `/Net/LocalSend` |
| `mobile-pocketpal` | `PocketPal-AI-1.25.1.apk` | 1.25.1 | 290.77 MB | MIT | On-device GGUF LLM runner (`com.pocketpalai`); copy a model from `/AI/models` to the phone |

Authored files (`status: repo`, staged from `content/Mobile/`, CC0-1.0):

| File | Contents |
|---|---|
| `README.html` | Index, install/quick-start steps, app table, per-content usage table (ZIMs, PDFs, maps, GGUF, Meshtastic, KeePass, LocalSend, media), LAN map tip, repo install commands, caveats |
| `iPhone-iPad.html` | Apple path: why there are no installers, free App Store apps with links (Kiwix, Organic Maps, VLC, LocalSend, Meshtastic, KeePassium, PocketPal AI) plus built-in Books/Files, adapter and copying notes, what is not possible on iOS |
| `mobile-apps.csv` | Machine-readable catalogue: `id, app, version, package, fileName, category, license, sizeMb, opensOnDrive, source, notes` |

Totals: ~677 MB of Android APK downloads (stored as-is on the drive; largest is PocketPal at ~291 MB) plus ~27 KB of authored HTML/CSV.

### Verification performed at pin

- Every APK downloaded to `payload/staging/Mobile/` and verified with `Get-SurvivalOnAStickPayload.ps1` (`SHA-256 matches manifest`).
- Every APK is a valid ZIP (`zipfile.testzip()` clean) and its `AndroidManifest.xml` package id / `versionName` was parsed and recorded in `mobile-apps.csv` (e.g. Kiwix standalone `org.kiwix.kiwixmobile.standalone` 4.1.0; Organic Maps `app.organicmaps.web` 2026.12.26-2-Web; KOReader `org.koreader.launcher` v2026.07.1; mpv `is.xyz.mpv` 2026-09-17-release).
- VLC for Android was rejected at pin because `get.videolan.org` returns an HTML redirect page to non-browser clients (`Invoke-WebRequest`), which would break `Get-SurvivalOnAStickPayload.ps1`; mpv-android (GitHub-hosted) replaced it.

## Installation and use

```powershell
.\scripts\Get-SurvivalOnAStickPayload.ps1 -Download        # or -ItemId the mobile-* ids plus organic-maps-android
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter E -Apply
.\scripts\New-SurvivalOnAStickManifest.ps1 -Root E:\
.\scripts\Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter E   # now expects Mobile too
```

On the drive, `/Mobile` holds the APKs plus `README.html`, `iPhone-iPad.html` and `mobile-apps.csv`. Plug the drive into an Android phone/tablet with a USB-OTG adapter, open it in Files or Material Files, allow "install unknown apps" for that app, and tap the APK. Apps that cannot see USB storage on Android 11+ can be fed files copied into the phone's Downloads folder (Material Files does the copy).

## Update checks

| Item(s) | `updateCheck` | Notes |
|---|---|---|
| `mobile-kiwix` | `github` `kiwix/kiwix-android`, asset `^app-universal-standalone\.apk$`, `fileNameTemplate` `Kiwix-Android-{v}-universal.apk` | Upstream asset name is generic; the template keeps a descriptive drive name |
| `mobile-koreader-arm64`, `mobile-koreader-arm` | `github` `koreader/koreader`, asset `^koreader-android-arm64-v[\\d.]+\.apk$` / `…-arm-v…`, `versionStrip` `^v` | Asset name already carries the version |
| `mobile-pdfviewer` | `github` `GrapheneOS/PdfViewer`, asset `^PdfViwer-[\d]+\.apk$`, `fileNameTemplate` `GrapheneOS-PdfViewer-{v}.apk` | Fixes the upstream filename typo on the drive |
| `mobile-mpv` | `github` `mpv-android/mpv-android`, asset `^app-default-arm64-v8a-release\.apk$`, `fileNameTemplate` `mpv-android-{v}-arm64-v8a.apk` | Date-tagged releases |
| `mobile-material-files` | `github` `zhanghai/MaterialFiles`, asset `^app-release-universal\.apk$`, `fileNameTemplate` `MaterialFiles-{v}-universal.apk` | |
| `mobile-keepassdx` | `github` `Kunzisoft/KeePassDX`, asset `^KeePassDX-[\\d.]+-libre\.apk$` | Asset carries the version |
| `mobile-meshtastic` | `github` `meshtastic/Meshtastic-Android`, asset `^androidApp-foss-universal-release\.apk$`, `fileNameTemplate` `Meshtastic-Android-{v}-foss-universal.apk` | |
| `mobile-localsend` | `github` `localsend/localsend`, asset `^LocalSend-[\\d.]+-android-arm64v8\.apk$` | |
| `mobile-pocketpal` | `github` `a-ghorbani/pocketpal-ai`, asset `^app-prod-release\.apk$`, `fileNameTemplate` `PocketPal-AI-{v}.apk` | |
| `organic-maps-android` | `github` `organicmaps/organicmaps`, asset `^OrganicMaps-.*-web-release\.apk$` | Existing pin, folder moved |
| `mobile-readme`, `mobile-apple-guide`, `mobile-apps-csv` | none | Repo-authored; edit `content/Mobile/` and re-stage |

`github` update checks now honour an optional `fileNameTemplate` (see [updating.md](updating.md)); this was added for the APK assets whose upstream file names are generic.

## Decisions and caveats

- **Why these apps:** every one is free/open-source, available as a direct GitHub release APK (no Play Store account), and useful offline. Kiwix is the only way to read the ZIM library on Android; KOReader + PdfViewer cover EPUB/PDF; Organic Maps was already the chosen phone map app; Material Files is the reliable way to browse an exFAT OTG drive; Meshtastic/KeePassDX/LocalSend/PocketPal pair with content already on the drive (`/Comms`, vault KeePass DB, `/Net`, `/AI`).
- **ABI coverage:** universal builds for Kiwix, Organic Maps, PdfViewer, Material Files and Meshtastic; KOReader ships arm64 + arm; mpv-android and LocalSend are arm64-v8a only (very old 32-bit devices can fetch the 32-bit variants online). The README says so.
- **Offline maps data:** Organic Maps downloads regions inside the app to phone storage while online; the drive's `.pmtiles` files are for the laptop MapLibre viewer and cannot be read by Organic Maps. To show the drive's map data on a phone browser on a LAN, serve `/Maps` with `/Net/Serve-Folder.cmd "E:\Maps" 8080` (read-only, trusted LAN).
- **Apple:** iOS/iPadOS cannot install files from a drive and App Store binaries cannot be redistributed, so the drive only carries `iPhone-iPad.html` (App Store app names/links + Files-app steps) and the content itself stays in open formats (ZIM, PDF, EPUB, media, GGUF, `.kdbx`). Links require internet; install before an emergency.
- **Sideloading risk:** APKs are pinned release assets verified by SHA-256 (`MANIFEST.sha256`); the README tells the user to allow installs only for the file manager and to keep the phone backed up. None of the apps need Play Services.
- **VeraCrypt on mobile:** not supported; the vault stays desktop-only. KeePassDX is for a separate `.kdbx` copy.
- **VLC rejected at pin:** `get.videolan.org` serves an HTML redirect page to `Invoke-WebRequest` (curl follows it; the repo downloader does not), so the manifest would not verify; mpv-android replaced it.
- **Moved item:** `organic-maps-android` moved from `Maps/Android` to `Mobile` (manifest folder + docs updated); the drive's old `Maps\Android` folder can be deleted by the operator.

## Remaining work

1. Rehearse on a real Android phone/tablet via USB-OTG: install from `/Mobile`, open a ZIM in Kiwix, a PDF in PdfViewer/KOReader, download a map region in Organic Maps, pair a Meshtastic radio, and confirm LocalSend/PocketPal where hardware is available.
2. Copy `/Mobile` to the Stage 7 drive, regenerate `MANIFEST.sha256`, and confirm `Test-SurvivalOnAStickWriteVerification.ps1` passes with the new expected folder; remove the stale `Maps\Android` folder.
3. Decide whether to add 32-bit builds of mpv-android/LocalSend or an additional media/ebook app after the phone rehearsal.
