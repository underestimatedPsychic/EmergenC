Survival on a Stick Offline Map
=====================

Open the map offline:

  1. Double-click Start-Maps.cmd (Windows). It serves this folder on
     http://localhost:8765/ and opens your browser. No install or admin rights
     are needed. Close the console window to stop the server.
  2. Or run: powershell -ExecutionPolicy Bypass -File .\Start-Maps.ps1

What is here:

  index.html                      offline map viewer (MapLibre GL JS)
  world_z5.pmtiles                low-zoom world basemap (OpenStreetMap data
                                  via Protomaps Basemap, zoom 0-5, ~15 MB)
  vendor\maplibre\                MapLibre GL JS 6.23.1 (BSD-3-Clause)
  vendor\pmtiles\pmtiles.js       PMTiles JS 4.5.0 (BSD-3-Clause)
  vendor\basemaps\basemaps.js     Protomaps Basemap styles 5.7.2 (BSD-3-Clause)
  Start-Maps.ps1 / Start-Maps.cmd local static server with Range support

Add a regional map with more street detail:

  The map data comes from Protomaps Basemap daily builds
  (https://maps.protomaps.com/builds/). Use the pmtiles CLI (Windows archive in
  /Maps/tools or from https://github.com/protomaps/go-pmtiles/releases) while
  you have internet:

    pmtiles.exe extract https://build.protomaps.com/20261223.pmtiles my_region.pmtiles --bbox=MIN_LON,MIN_LAT,MAX_LON,MAX_LAT

  or, for an overview with more detail than the world file:

    pmtiles.exe extract https://build.protomaps.com/20261223.pmtiles region_z10.pmtiles --bbox=... --maxzoom=10

  Copy the resulting .pmtiles into this folder and edit index.html to change
  'pmtiles://world_z5.pmtiles' to your file name (or replace world_z5.pmtiles).
  Sizes grow roughly 2x per extra zoom level. Use bboxfinder.com to pick bounds.

On phones (optional):

  The /Mobile folder has the Android apps (Kiwix, Organic Maps, PDF/e-book
  readers, file manager and more) plus an iPhone/iPad guide; see
  /Mobile/README.html. Install Organic Maps from there, then download the
  regions you need inside the app while you are still online. Organic Maps
  works fully offline on Android/iOS; the .pmtiles here is for this desktop
  viewer and is not read by Organic Maps.

  To view this drive's map data from a phone browser on the same LAN, serve
  this folder from a laptop with /Net/Serve-Folder.cmd "E:\Maps" 8080 and open
  the printed URL on the phone (read-only, trusted LAN only). Start-Maps.cmd
  below listens on 127.0.0.1 only.

Limitations:

  - This viewer uses the unlabelled Protomaps style to keep the drive
    self-contained (no font/glyph files). To enable labels, copy the Protomaps
    basemaps-assets fonts and sprites and add the label layers from the
    @protomaps/basemaps package.
  - The world file is zoom 0-5 only: good for country/region orientation, not
    street navigation. Add a regional extract for street detail.
  - MapLibre GL JS needs a modern browser with WebGL2. A desktop browser is
    recommended on a laptop; the server listens on 127.0.0.1 only.

Attribution and licenses:

  - Map data (c) OpenStreetMap contributors, Open Database License (ODbL):
    https://www.openstreetmap.org/copyright
  - Protomaps Basemap: https://protomaps.com
  - MapLibre GL JS: BSD-3-Clause (see vendor\maplibre\LICENSE.txt)
  - PMTiles: BSD-3-Clause (see vendor\pmtiles\LICENSE.txt)
  - @protomaps/basemaps: BSD-3-Clause (see vendor\basemaps\LICENSE.md)

Original Survival on a Stick content is CC0-1.0.
