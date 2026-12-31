# Network Utilities & VPN — `/Net` Pack

Status: **pinned, authored, staged, extracted and host smoke-tested (2026-12-28)** — VPN clients (WireGuard, OpenVPN), Tor Browser + Tor expert bundle, scanning/diagnostics (Nmap/Zenmap, Angry IP Scanner, WinMTR, iperf3), encrypted DNS (dnscrypt-proxy), LAN file sharing (Caddy, LocalSend), diagnostic/LAN launchers, a field reference, a VPN guide and three placeholder config templates. Not yet rehearsed in the Stage 7 VM/boot path. Register: [payload.md](payload.md). Licences: [THIRD_PARTY.md](../THIRD_PARTY.md).

## Why

The drive covers offline content, comms, power and recovery, but it had no network toolbox: when a link exists, the operator needs to diagnose why it is failing, connect privately (VPN/Tor), share files on a LAN with no internet, test throughput/path quality, and manage DNS. The pack gives the drive a curated, licensed set of network utilities plus step-by-step field guidance &mdash; without duplicating what already ships in `/Apps` (Wireshark, PuTTY, WinSCP, Sysinternals/TCPView/PsPing/WhoIs), `/Torrents` (qBittorrent, aria2) or Windows (curl, ipconfig/ping/tracert/nslookup/netsh/Test-NetConnection).

## What was added

| Item | Where | Notes |
|---|---|---|
| `README.html` | `content/Net/` | Folder index: what is on the drive, quick start, install command, signatures, notes |
| `Net-Reference.html` | `content/Net/` | Field reference: no-connection triage flow, built-in Windows command cheat sheet, addresses/ports/Wi-Fi channels, tethering, common faults and fixes, LAN file transfer, VPN/Tor/DNS overview, scanning and throughput tests, security on untrusted networks |
| `VPN-Guide.html` | `content/Net/` | WireGuard, OpenVPN, Tor Browser/Tor SOCKS proxy and dnscrypt-proxy setup, options, safety/law notes, troubleshooting table |
| `network-tools.csv` | `content/Net/` | Machine-readable tool catalogue: `id, name, category, version, license, source, location, launch, notes` (all 11 pinned tools plus cross-folder/built-in tools) |
| `Net-Check.cmd` | `content/Net/` | Read-only diagnostic collector: writes adapters, Wi-Fi scan, routes, ARP, gateway/Internet pings, DNS lookups, traceroute, HTTPS check to `Logs\Net-Check-<timestamp>.txt` |
| `Serve-Folder.cmd` | `content/Net/` | Starts Caddy as a read-only HTTP file server for a folder on the LAN (`Serve-Folder.cmd [folder] [port]`, default drive root, 8080); prints the LAN URLs |
| `Start-TorBrowser.cmd` | `content/Net/` | Launches Tor Browser from `TorBrowser\` (finds the usual install layouts; explains how to install the pinned installer) |
| `Start-TorProxy.cmd` | `content/Net/` | Runs `tor-expert\tor\tor.exe` as a SOCKS5 proxy on `127.0.0.1:9050` with `TorData\` for state and `tor.log` |
| `templates\wireguard-client.conf.example` | `content/Net/templates/` | Placeholder-only client config (full/split tunnel, DNS, keepalive) |
| `templates\wireguard-server.conf.example` | `content/Net/templates/` | Placeholder-only Linux server config (PostUp NAT example, peer block) |
| `templates\openvpn-client.ovpn.example` | `content/Net/templates/` | Placeholder-only OpenVPN client profile |
| `WireGuard\wireguard-amd64-1.1.1.msi` | `Net` (pinned) | WireGuard for Windows 1.1.1 (3.14 MB; Authenticode **Valid**, WireGuard LLC; contains `wireguard.exe` + `wg.exe`); admin install; `copy` |
| `OpenVPN\OpenVPN-2.7.10-I001-amd64.msi` | `Net` (pinned) | OpenVPN Community 2.7.10-I001 (5.63 MB; Authenticode **Valid**, OpenVPN Inc.; includes OpenVPN GUI + TAP driver); admin install; `copy` |
| `TorBrowser\tor-browser-windows-x86_64-portable-16.0.4.exe` | `Net` (pinned) | Tor Browser 16.0.4 installer (120.74 MB; Authenticode **Valid**, The Tor Project; FileVersion 16.0.4); install into `TorBrowser\`; `copy` |
| `tor-expert\tor\tor.exe` | `Net` (pinned) | Tor 0.4.9.18 expert bundle (22.78 MB tar.gz; `tor.exe`, `geoip`/`geoip6`, pluggable transports, docs); `tgz`; launched through `Start-TorProxy.cmd` |
| `Nmap\nmap-7.993-setup.exe` | `Net` (pinned) | Nmap 7.993 self-installer (36.16 MB; Authenticode **Valid**, Nmap Software LLC; Nmap + Zenmap + Ncat + Nping + Ndiff); `copy` |
| `AngryIPScanner\ipscan.exe` | `Net` (pinned) | Angry IP Scanner 3.12.2 (23.97 MB NSIS installer with bundled JRE; not signed; extracted with `7z`, no install or system Java needed; 47 MB extracted); `7z` |
| `WinMTR\WinMTR64.exe` | `Net` (pinned) | WinMTR 1.0 static build, White-Tiger fork (1.74 MB zip; `WinMTR64.exe` + LICENSE/README); `zip` |
| `iperf3\iperf3.exe` | `Net` (pinned) | iperf3 3.22.2 Windows x64 community build by ar51an (1.16 MB zip; `iperf3.exe` + `cygwin1.dll`; reports `iperf 3.22.2`); `zip` |
| `dnscrypt-proxy\dnscrypt-proxy.exe` | `Net` (pinned) | dnscrypt-proxy 2.1.22 win64 (4.84 MB zip; stripRoot; includes `example-dnscrypt-proxy.toml`, service batch files, licence; reports 2.1.22); `zip` |
| `Caddy\caddy.exe` | `Net` (pinned) | Caddy 2.11.9 windows amd64 (17.53 MB zip; single `caddy.exe` + LICENSE/README; publisher SHA-512 matched; reports `v2.11.9`); `zip` |
| `LocalSend\localsend_app.exe` | `Net` (pinned) | LocalSend 1.19.1 windows x86-64 (24.92 MB zip; Flutter portable app; FileVersion 1.19.1+66; launched and stayed running in host smoke test); `zip` |

Totals: ~242 MB of tool downloads (~428 MB unpacked including the Tor Browser installer, which is installed later) and ~100 KB of authored content (CC0-1.0). Nothing here is a copy of an existing `/Apps` tool.

## Tool selection

| Need | Tool | Why this one |
|---|---|---|
| Self-hosted VPN / untrusted Wi-Fi | WireGuard 1.1.1 | Official, signed, small, modern; single `.conf`; Linux server is one `wg-quick` file |
| Existing VPN profiles (`.ovpn`) | OpenVPN Community 2.7.10 | Official signed MSI with the standard GUI; widest profile compatibility |
| No-account anonymity / censorship | Tor Browser 16.0.4 + Tor expert bundle | Official Tor Project; GUI for browsing, CLI `tor.exe` for any app via SOCKS5 |
| Port/LAN scanning | Nmap 7.993 + Zenmap | Official installer includes Zenmap GUI, Ncat, Nping, Ndiff; the de-facto standard |
| Simple GUI LAN scan | Angry IP Scanner 3.12.2 | One-window host/port scan with export; bundled JRE extracted with 7z so no system Java is needed |
| Intermittent loss / path | WinMTR 1.0 | Live ping + per-hop traceroute; complements Windows `pathping` |
| Throughput | iperf3 3.22.2 | Standard client/server test; the community Windows build includes its `cygwin1.dll` |
| DNS privacy | dnscrypt-proxy 2.1.22 | DNSCrypt/DoH local resolver with cache; ISC licence |
| LAN file sharing | Caddy 2.11.9 + `Serve-Folder.cmd` | Single exe, read-only browse of any folder over HTTP to any phone/PC browser |
| Phone ↔ PC transfer | LocalSend 1.19.1 | Cross-platform LAN transfer with no internet; official Flutter Windows app |

Already-present tools (linked, not duplicated): `/Apps/WiresharkPortable64_4.6.11.paf.exe` (packet capture; Npcap not bundled), `/Apps/putty.zip` (SSH/SCP), `/Apps/WinSCPPortable_6.7.2.paf.exe` (SFTP/FTP), `/Apps/SysinternalsSuite.zip` (TCPView, PsPing, WhoIs), `/Torrents` (qBittorrent + aria2), Windows `curl.exe`/OpenSSH and the built-in network commands.

## Installation and use

Same flow as the rest of the payload:

```powershell
.\scripts\Get-SurvivalOnAStickPayload.ps1 -ItemId net-readme,net-reference,net-vpn-guide,net-tools-catalogue,net-check-helper,net-serve-folder-helper,net-start-torbrowser,net-start-torproxy,net-template-wireguard-client,net-template-wireguard-server,net-template-openvpn-client,wireguard-windows,openvpn-windows,tor-browser-portable,tor-expert-bundle,nmap-windows,angry-ip-scanner,winmtr,iperf3-windows,dnscrypt-proxy,caddy-windows,localsend-windows -Download
.\scripts\Update-SurvivalOnAStickPortableTools.ps1 -Destination D:\Net -Folder Net -Apply
.\scripts\Install-SurvivalOnAStickPayload.ps1 -DriveLetter D -Apply     # copies the repo content + pinned files when required
.\scripts\New-SurvivalOnAStickManifest.ps1 -Root D:\
.\scripts\Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter D   # expects the Net folder too
```

`Update-SurvivalOnAStickPortableTools.ps1 -Folder Net -Apply` verifies every cached file against its manifest SHA-256 and writes `tools-manifest.json`, producing `Caddy\caddy.exe`, `LocalSend\localsend_app.exe`, `dnscrypt-proxy\dnscrypt-proxy.exe`, `iperf3\iperf3.exe`, `WinMTR\WinMTR64.exe`, `tor-expert\tor\tor.exe`, `AngryIPScanner\ipscan.exe` (+ `jre\`), and copies the installers into `WireGuard\`, `OpenVPN\`, `Nmap\` and `TorBrowser\`. `7z.exe` is needed for the Angry IP Scanner `7z` extraction; `tar.exe` (bsdtar, built into Windows 10/11) handles the Tor expert `.tar.gz`.

On the drive: `/Net/README.html` is the entry point; `Net-Reference.html` and `VPN-Guide.html` are the guides. Double-click `Net-Check.cmd` to capture diagnostics, `Serve-Folder.cmd "D:\FieldOps" 8080` to share a folder on the LAN, and `Start-TorProxy.cmd` / `Start-TorBrowser.cmd` for Tor. VPN configs and real keys stay in the encrypted `/Vault` container &mdash; the bundled templates are placeholders only. WireGuard/OpenVPN/Nmap need an admin install (drivers/services); Tor Browser installs without admin into `TorBrowser\`.

## Update checks

| Item(s) | `updateCheck` | Notes |
|---|---|---|
| `wireguard-windows` | `urlRegex` on `https://download.wireguard.com/windows-client/`, pattern `wireguard-amd64-(?<v>[\d.]+)\.msi` | Matched current 1.1.1 at pin; publisher-signed MSI |
| `openvpn-windows` | `urlRegex` on `https://openvpn.net/community-downloads/`, pattern `OpenVPN-(?<v>[\d.]+-I\d+)-amd64\.msi` | Matched 2.7.10-I001; template keeps the `-I001` build suffix in `{v}` |
| `tor-browser-portable`, `tor-expert-bundle` | `urlRegex` on `https://dist.torproject.org/torbrowser/` directory index, `versionFilter ^\d+\.\d+\.\d+$` | Rejects alpha/branch dirs (`17.0a2`), picks 16.0.4 by numeric version |
| `nmap-windows` | `urlRegex` on `https://nmap.org/download.html`, pattern `nmap-(?<v>[\d.]+)-setup\.exe` | Matched 7.993 (Nmap ships only the self-installer for Windows now) |
| `angry-ip-scanner` | `github` `angryip/ipscan`, asset `^ipscan-[\d.]+-setup\.exe$` | Matched 3.12.2; setup exe is the bundled-JRE package (the 3 MB `-win.exe` needs a system Java 21 and failed on the host) |
| `winmtr` | `github` `White-Tiger/WinMTR`, asset `^WinMTR-v\d+-static\.zip$`, `versionStrip ^v` | Matched v1.0 |
| `iperf3-windows` | `github` `ar51an/iperf3-win-builds`, asset `^iperf-[\d.]+-win64\.zip$` | Matched 3.22.2 |
| `dnscrypt-proxy` | `github` `DNSCrypt/dnscrypt-proxy`, asset `^dnscrypt-proxy-win64-[\d.]+\.zip$` | Matched 2.1.22 |
| `caddy-windows` | `github` `caddyserver/caddy`, asset `^caddy_[\d.]+_windows_amd64\.zip$`, `versionStrip ^v` | Matched v2.11.9; publisher SHA-512 |
| `localsend-windows` | `github` `localsend/localsend`, asset `^LocalSend-[\d.]+-windows-x86-64\.zip$`, `versionStrip ^v` | Matched v1.19.1 |
| `net-*` repo items | none | Changed by editing `content/Net/` and re-staging with `Get-SurvivalOnAStickPayload.ps1` |

All 11 checks were exercised against the live upstreams at pin time and resolved to the pinned version.

## Decisions and caveats

- **Admin requirements:** WireGuard, OpenVPN and Nmap install services/drivers and ask for UAC. Tor Browser installs per-user without admin; Tor expert bundle, Caddy, LocalSend, iperf3, WinMTR, dnscrypt-proxy and Angry IP Scanner run from the drive after extraction (no install). The drive's `/Apps` pattern is to keep the pinned packages in the folder; `Update-SurvivalOnAStickPortableTools.ps1 -Folder Net -Apply` does the extraction.
- **Angry IP Scanner packaging:** `ipscan-3.12.2-win.exe` (3 MB) is only a launcher and failed on the host with `UnsupportedClassVersionError` (needs Java 21; host has Java 11). The pinned `ipscan-3.12.2-setup.exe` (24 MB) was inspected with 7z: it is an NSIS installer containing `ipscan.exe`, `ipscan.jar` and a bundled `jre\`. Extracting it with 7z (the manifest's `7z` installType) yields a working portable folder (`ipscan.exe` stayed running in the smoke test) with no install and no system Java. It is not Authenticode-signed.
- **Tor Browser vs Tor expert bundle:** Tor Browser's installer is the only official GUI package; it is copied as an installer (run once, install to `TorBrowser\`) and `Start-TorBrowser.cmd` probes the usual layouts. The expert bundle's <code>tor.exe</code> is documented as a SOCKS5 proxy for other apps; it needs internet to build circuits and is slow for bulk transfers. Tor's `--version` reports GPL-3.0 binary notice; the source is BSD-3-Clause; both are noted in the manifest/THIRD_PARTY.
- **Nmap license:** current Nmap is under the Nmap Public Source License (NPSL, GPL-2.0-based), not plain GPL-2.0; recorded as such.
- **iperf3 build:** ESnet's GitHub release publishes only source; the pinned Windows binary is the widely used community build by ar51an of iperf 3.22.2 (BSD-3-Clause, includes `cygwin1.dll`, reports `iperf 3.22.2`). Recorded in the manifest/THIRD_PARTY.
- **WireGuard licence:** the Windows client's `COPYING` is MIT (`wireguard-windows`); it bundles the WireGuardNT driver and other components that keep their own licences &mdash; note that in attribution.
- **Keys and configs:** all templates contain placeholders only. Real WireGuard/OpenVPN profiles, private keys and certificates belong in `/Vault` (VeraCrypt), never in the exFAT tree or the repository. The manifest/THIRD_PARTY and docs repeat this.
- **Offline behaviour:** VPN, Tor, dnscrypt-proxy, iperf3 between hosts and scans against non-LAN hosts need a network. Everything else (docs, `Net-Check.cmd`, serving a LAN folder with `Serve-Folder.cmd`, LocalSend) works on a LAN/hotspot with no internet; the drive remains usable with no network at all.
- **Safety/law:** `Net-Reference.html` and `README.html` carry the authorised-networks-only notice for scans/captures, the no-emergency-calls-over-VPN/Tor warning, and the unauthenticated-LAN warning for `Serve-Folder.cmd` (never serve `/Vault`).
- **Pruning rule:** tools total ~242 MB downloads (~428 MB unpacked including the Tor Browser installer); removing LocalSend or Angry IP Scanner would save the most if a smaller footprint is ever needed; nothing here is required for offline boot.

## Validation

- Manifest: 232 items (11 repo + 11 pinned Net items added); Pester suites **75 passing** (5 new Net tests).
- Pinned downloads: all 11 downloaded to gitignored `payload/cache`, SHA-256 recorded (Caddy matched the publisher SHA-512 `98753d5d…509b06871`; Authenticode signatures Valid for WireGuard/OpenVPN/Nmap/Tor Browser; Angry IP Scanner unsigned and recorded). `Get-SurvivalOnAStickPayload.ps1 -ItemId <22 Net ids> -Download` staged all 11 repo files and verified all 11 pinned files.
- `Update-SurvivalOnAStickPortableTools.ps1 -Destination C:\ec-net-test -Folder Net -Apply` extracted/copied all 11 items and wrote `tools-manifest.json`; extracted sizes: AngryIPScanner 47.1 MB, Caddy 49.6 MB, dnscrypt-proxy 12.3 MB, iperf3 3.2 MB, LocalSend 62.5 MB, Nmap 36.2 MB, OpenVPN 5.6 MB, tor-expert 74.8 MB, TorBrowser 120.7 MB, WinMTR 3.9 MB, WireGuard 3.1 MB (~428 MB total incl. installer).
- Host smoke tests: `caddy version` → `v2.11.9`; `iperf3 --version` → `iperf 3.22.2`; `dnscrypt-proxy -version` → `2.1.22`; `tor.exe --version` → `Tor 0.4.9.18`; file versions WinMTR 1.0.0.0, LocalSend 1.19.1+66, Angry IP Scanner 3.12.2, Nmap 7.993, Tor Browser 16.0.4; LocalSend and Angry IP Scanner launched and stayed running; the extracted MSI product names match (`wireguard.exe`/`wg.exe`, `openvpn.exe`, etc.).
- Launchers/helpers: `Net-Check.cmd` wrote a 16 KB log (adapters, Wi-Fi, routes, gateway ping `10.9.8.7`, `1.1.1.1`, DNS, traceroute, HTTPS 200); `Serve-Folder.cmd Caddy 18080` returned HTTP 200 with a directory listing and printed LAN URLs; `Start-TorProxy.cmd` started `tor.exe` and opened the SOCKS listener on 127.0.0.1:9050 (geoip parsed); `Start-TorBrowser.cmd` printed the install instructions when Tor Browser was not installed.
- Update-check regexes: all resolved to the pinned versions against live upstreams (`wireguard 1.1.1`, `openvpn 2.7.10-I001`, `tor 16.0.4`, `nmap 7.993`, and all six GitHub asset patterns).
- Drive: the 22 staged Net files were copied to `D:\Net`; drive `MANIFEST.sha256` regenerated (**229 entries, 229/229 verified**) and `Test-SurvivalOnAStickWriteVerification.ps1 -DriveLetter D` returned **Pass (26 checks, 0 failed)**.
- Not yet done: Stage 7 VM rehearsal of the Net clients (D18 in [test-plan.md](test-plan.md)) — installing WireGuard/OpenVPN/Nmap and completing a real VPN/Tor handshake need a network and a user session.
