# KayakAssist — project context

Knowledge file for the KayakAssist Claude Project. It holds what a new chat needs to pick up the work: what the app is, the decisions already made, how the code is laid out and how we work. Keep it current when decisions change.

## The app

An iPhone and iPad app for sea kayak navigation on the Maine coast. It focuses on the midcoast: Muscongus Bay, Hog Island, Friendship and Port Clyde.

The aim is to do better than the apps Alan uses now:
- **PredictWind**: he likes it and finds its models accurate, but the time slider makes it hard to land on the right time.
- **iSailGPS**: dated interface, poor UX.
- Neither gives a good free way to read the NWS marine forecast.

His biggest needs are measuring distance, planning routes, live tracking and chart management.

It's the first of a planned "Your track" family of apps (sea kayaking first, then hiking and overlanding), which share an icon style.

## Design principles (decided)

- **The map is the main screen.** The app opens to the chart at your position, because most sessions are planning or research.
- **Real NOAA charts**, 100% offline, lowest power use.
- **Overlays** (wind, tide, current, weather, route, track, predicted, course, forecast map) each switch on and off and can be followed through time on a timeline. All are **off by default**.
- **The timeline is hidden by default.** It has a slider plus ±15 min steps and starts at "now".
- **Long press on the map** opens a tool sheet (home-screen-style grid) with overlays, forecast map settings, tracking, map style, map detail and offline maps.
- **Separate tool screens are kept**: bottom tabs for Map, Forecast, Tides, Plan and SOS.
- **Colours**: the track is bright fuchsia and gets thicker as you zoom in, the planned route is blue and the predicted route is red.
- **SOS** shows only the initial MAYDAY text: who is calling (the caller name setting), position (degrees and decimal minutes, plus a spoken version) and the nearest landmark. It has Call 911 and text buttons. No other prompts are wanted.
- **Tracking** refreshes every 10 s to 60 min (30 s default). You can save, continue or start a new track, and the map stays centred on you while recording.
- **Tide chart scale** is fixed per station for the year (0–15 ft midcoast, higher Down East), so it doesn't jump day to day.
- **Weather screen order**: hero card, storm banner, hour strip, wind chart, visibility and rain (no legend), then today's marine forecast with "View all". Chips must never cut off text. Pull down to refresh everything. The Saved badge shows the last update time, yellow if over 4 h old and red if over 8 h.
- **Forecast map** is PredictWind-style: coloured field, moving streaks anchored to the chart, legend and tap readout. There's a detailed midcoast grid over a coarse Gulf of Maine grid, layer strength defaults to 45% (adjustable), and you can pick the streak colour. Layers: wind, gust, waves, rain, cloud, visibility, air, sea temp. A model can be picked.
- **Map style**: NOAA chart, USGS topo, or topo + aerial. Each offline area stores one style.
- **The chart is always north-up** (rotation and tilt are off).
- Magnetic variation is fixed at 15°W for now.

## Decided against, and why

- **Traditional NOAA paper/raster charts (RNC, KAP, tile service)**: NOAA ended them in January 2025. NOAA Custom Chart GeoPDF import was offered and declined.
- **Open-Meteo currents layer**: about 8 km resolution, and Open-Meteo says it isn't suitable for coastal navigation. Gridded currents (NECOFS) are on the backlog instead.

## Data sources

- **NOAA Chart Display Service (NCDS)** chart tiles. NOAA's tile level equals web zoom − 2, so the app asks for `gis.charttools.noaa.gov/kayakassist-z/{z}/{y}/{x}` and `NOAATileURLProtocol` rewrites it to `.../MarineChart_Services/NOAACharts/MapServer/tile/{z-2}/{y}/{x}`. It's throttled to 2 connections, with retry/backoff on 403, 429 and 5xx.
- **USGS The National Map**: USGSTopo and USGSImageryTopo tiles, standard zoom, cached to about z16, public domain.
- **NOAA CO-OPS**: tide hi/lo for a year, current max/slack, water temperature (Rockland 8415490).
- **NWS api.weather.gov**: gridpoints for the area, and CWF marine products from GYX (zones ANZ150–153) with 3 days of history.
- **NDBC buoy 44007**: daily maxima.
- **Open-Meteo** forecast (multi-location, model choice) and marine API (waves, sea temperature) for the forecast map. Only the `best_match` model ID is verified; switch to Best if a model fails.

## Code

- Repo: **github.com/alansdavis/KayakAssist**, branch `main`. Commit and push after each change.
- SwiftUI, iOS 17 (`@Observable`), **XcodeGen** (`project.yml`), **MapLibre Native iOS** (SPM, 6.x). Bundle prefix `com.alansdavis`, team `PSYZH7PHM6`, iPhone + iPad.
- Folders: `App/` (KayakAssistApp, tabs), `Data/` (stores: ChartAreaStore, TideStore, WeatherStore, FieldStore, TrackService, RouteStore, LocationService, NetworkMonitor), `Map/` (ChartMapView, ChartStyle/MapStyle, layers, FieldLayer, FlowStreaksView, LiveViewport, ToolGridView, ChartsView, EmergencyView), `Plan/`, `Tides/`, `Forecast/`.
- See `docs/ARCHITECTURE.md` and `docs/BACKLOG.md`.
- Test data: `TestData/HogIslandLoop*.gpx` (Muscongus Harbor clockwise round Hog Island, with stops at the Audubon Camp beach, Crotch Islands and the south-tip campground; 1×, 10× and 60×).
- `scripts/export-charts.sh` exports simulator offline charts to bundle as preloaded charts.

## How we work

- Claude edits code in a Linux workspace and can't compile Swift there. Alan builds on his Mac at `/Users/alan/Projects/KayakAssist`: `git pull && xcodegen`, then builds in Xcode. He sends back build errors (Issue navigator, ⌘5) and screenshots or screen recordings.
- Explain console noise rather than chasing it. Only red errors and crashes matter.
- Alan likes short, plain answers on mobile, and options when there's a real choice.
- Design mockups live in the "KayakAssist" design canvas artifact (pages: screens, icon).

## Open items

- iPhone "Unable to Verify App" / Verify App doing nothing: unresolved at last check.
- Not yet confirmed on device: the forecast map with the regional grid, streaks tied to panning, streak colour, map styles, and the fix for blocked zoom-width expressions.
- Offered, not yet asked for: an iPad layout (chart plus side panel), remembering overlay choices between launches.
- Backlog highlights: NECOFS gridded currents, lightning/CAPE, float plan (feeds the SOS caller), route editing (drag/insert, GPX import), WMM variation, predictions using current and wind, forecast along route, trip prep "Get ready".
