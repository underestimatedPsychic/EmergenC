<#
.SYNOPSIS
    Serves the Survival on a Stick Offline Map folder on localhost and opens the viewer.

.DESCRIPTION
    A tiny local static HTTP server with Range support for PMTiles archives.
    No installation and no administrator rights are required; it listens only on
    127.0.0.1 so nothing is exposed to the network. Close the PowerShell window
    (or press Ctrl+C) to stop serving.

.PARAMETER Port
    Local TCP port (default 8765).

.PARAMETER NoBrowser
    Do not open the default browser.

.EXAMPLE
    .\Start-Maps.ps1
    .\Start-Maps.ps1 -Port 8766 -NoBrowser

.NOTES
    Original Survival on a Stick content is CC0-1.0. Map data: OpenStreetMap contributors (ODbL);
    tiles: Protomaps Basemap; viewer: MapLibre GL JS (BSD-3-Clause).
#>
[CmdletBinding()]
param(
    [int]$Port = 8765,
    [switch]$NoBrowser
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$indexPath = Join-Path $root 'index.html'
if (-not (Test-Path -LiteralPath $indexPath -PathType Leaf)) {
    throw "index.html not found next to Start-Maps.ps1: $root"
}
if (-not (Test-Path -LiteralPath (Join-Path $root 'world_z5.pmtiles') -PathType Leaf)) {
    Write-Warning 'world_z5.pmtiles not found in the Maps folder. The viewer will load but the basemap will be empty.'
}

$mimeTypes = @{
    '.html' = 'text/html; charset=utf-8'
    '.htm'  = 'text/html; charset=utf-8'
    '.js'   = 'text/javascript; charset=utf-8'
    '.mjs'  = 'text/javascript; charset=utf-8'
    '.css'  = 'text/css; charset=utf-8'
    '.json' = 'application/json; charset=utf-8'
    '.pmtiles' = 'application/octet-stream'
    '.pbf'  = 'application/x-protobuf'
    '.png'  = 'image/png'
    '.jpg'  = 'image/jpeg'
    '.jpeg' = 'image/jpeg'
    '.svg'  = 'image/svg+xml'
    '.ico'  = 'image/x-icon'
    '.txt'  = 'text/plain; charset=utf-8'
    '.md'   = 'text/plain; charset=utf-8'
}

function Send-HttpResponse {
    param(
        [System.Net.Sockets.NetworkStream]$Stream,
        [string]$StatusLine,
        [string]$ContentType,
        [long]$ContentLength,
        [string]$ExtraHeaders = '',
        [string]$FilePath,
        [long]$RangeStart = 0,
        [long]$RangeLength = 0
    )
    $head = "HTTP/1.1 $StatusLine`r`nContent-Type: $ContentType`r`nContent-Length: $ContentLength`r`nAccept-Ranges: bytes`r`nConnection: close`r`n$ExtraHeaders`r`n"
    $headBytes = [System.Text.Encoding]::ASCII.GetBytes($head)
    $Stream.Write($headBytes, 0, $headBytes.Length)
    if ($FilePath) {
        $bufferSize = 131072
        $buffer = New-Object byte[] $bufferSize
        $fs = [System.IO.File]::Open($FilePath, 'Open', 'Read', 'ReadWrite')
        try {
            if ($RangeStart -gt 0) { $fs.Seek($RangeStart, 'Begin') | Out-Null }
            $remaining = $RangeLength
            while ($remaining -gt 0) {
                $want = [int][Math]::Min($bufferSize, $remaining)
                $read = $fs.Read($buffer, 0, $want)
                if ($read -le 0) { break }
                $Stream.Write($buffer, 0, $read)
                $remaining -= $read
            }
        } finally {
            $fs.Dispose()
        }
    }
}

$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $Port)
$listener.Start()
$url = "http://localhost:$Port/"
Write-Host "Survival on a Stick Offline Map server listening on $url"
Write-Host "Files: $root"
Write-Host 'Close this window or press Ctrl+C to stop.'
if (-not $NoBrowser.IsPresent) {
    try { Start-Process $url | Out-Null } catch { Write-Warning "Could not open the browser: $($_.Exception.Message)" }
}

try {
    while ($true) {
        $client = $listener.AcceptTcpClient()
        try {
            $client.ReceiveTimeout = 5000
            $client.SendTimeout = 30000
            $stream = $client.GetStream()
            $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::ASCII, $false, 4096, $true)
            $requestLine = $reader.ReadLine()
            if ([string]::IsNullOrWhiteSpace($requestLine)) { continue }
            $headers = @{}
            while ($true) {
                $line = $reader.ReadLine()
                if ([string]::IsNullOrEmpty($line)) { break }
                $colon = $line.IndexOf(':')
                if ($colon -gt 0) {
                    $headers[$line.Substring(0, $colon).Trim().ToLowerInvariant()] = $line.Substring($colon + 1).Trim()
                }
            }
            $parts = $requestLine -split ' '
            $method = $parts[0]
            $rawTarget = if ($parts.Length -gt 1) { $parts[1] } else { '/' }
            if ($method -ne 'GET' -and $method -ne 'HEAD') {
                Send-HttpResponse -Stream $stream -StatusLine '405 Method Not Allowed' -ContentType 'text/plain; charset=utf-8' -ContentLength 0
                continue
            }
            $target = [uri]::UnescapeDataString(($rawTarget -split '\?')[0])
            if ($target -eq '/' -or $target -eq '') { $target = '/index.html' }
            $relative = $target.TrimStart('/').Replace('/', '\')
            $fullPath = [System.IO.Path]::GetFullPath((Join-Path $root $relative))
            $rootFull = [System.IO.Path]::GetFullPath($root)
            if (-not ($fullPath.StartsWith($rootFull, [System.StringComparison]::OrdinalIgnoreCase))) {
                Send-HttpResponse -Stream $stream -StatusLine '403 Forbidden' -ContentType 'text/plain; charset=utf-8' -ContentLength 0
                continue
            }
            if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
                Send-HttpResponse -Stream $stream -StatusLine '404 Not Found' -ContentType 'text/plain; charset=utf-8' -ContentLength 0
                continue
            }
            $extension = [System.IO.Path]::GetExtension($fullPath).ToLowerInvariant()
            $contentType = if ($mimeTypes.ContainsKey($extension)) { $mimeTypes[$extension] } else { 'application/octet-stream' }
            $length = (Get-Item -LiteralPath $fullPath).Length
            $rangeHeader = if ($headers.ContainsKey('range')) { $headers['range'] } else { '' }
            if ($rangeHeader -and $rangeHeader -match '^bytes=(\d*)-(\d*)$') {
                $startText = $Matches[1]
                $endText = $Matches[2]
                $start = if ($startText -ne '') { [long]$startText } else { 0 }
                $end = if ($endText -ne '') { [long]$endText } else { $length - 1 }
                if ($start -ge $length -or $end -lt $start) {
                    Send-HttpResponse -Stream $stream -StatusLine '416 Range Not Satisfiable' -ContentType 'text/plain; charset=utf-8' -ContentLength 0 -ExtraHeaders "Content-Range: bytes */$length`r`n"
                    continue
                }
                if ($end -ge $length) { $end = $length - 1 }
                $rangeLength = $end - $start + 1
                $extra = "Content-Range: bytes $start-$end/$length`r`n"
                if ($method -eq 'HEAD') {
                    Send-HttpResponse -Stream $stream -StatusLine '206 Partial Content' -ContentType $contentType -ContentLength $rangeLength -ExtraHeaders $extra
                } else {
                    Send-HttpResponse -Stream $stream -StatusLine '206 Partial Content' -ContentType $contentType -ContentLength $rangeLength -ExtraHeaders $extra -FilePath $fullPath -RangeStart $start -RangeLength $rangeLength
                }
            } else {
                if ($method -eq 'HEAD') {
                    Send-HttpResponse -Stream $stream -StatusLine '200 OK' -ContentType $contentType -ContentLength $length
                } else {
                    Send-HttpResponse -Stream $stream -StatusLine '200 OK' -ContentType $contentType -ContentLength $length -FilePath $fullPath -RangeStart 0 -RangeLength $length
                }
            }
        } catch {
            Write-Verbose "Request error: $($_.Exception.Message)"
        } finally {
            try { $client.Close() } catch {}
        }
    }
} finally {
    $listener.Stop()
}
