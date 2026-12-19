# KayakAssist

An iPhone app for sea kayak navigation on the Maine coast, starting with the midcoast
(Muscongus Bay, Penobscot Bay, Boothbay, Port Clyde).

The map is the home screen. You open to an official NOAA chart at your position. From there you plan,
research and paddle, with overlays you can switch on and scrub forward in time.

## Core features

- **Chart home:** official NOAA charts, your position, course and speed; long-press for map tools.
- **Overlays:** wind, current, tide, weather, planned route, track, predicted progress and course,
  each toggled on its own; they follow the timeline.
- **Timeline:** scrub through today and ahead; track playback; where you should be / will be.
- **Routes:** tap to build; legs with distance and bearing (true and magnetic); ETA; GPX export.
- **Tracking:** 10 s – 60 min save interval (30 s default); moving time and speed; saved tracks; GPX.
- **Tides & currents:** NOAA predictions for midcoast stations, downloaded once and kept offline.
- **Forecast:** NWS hourly wind and weather on a grid (shaded fog/rain/storm areas, summary badge)
  and the NWS coastal waters forecast text.
- **Charts:** pick areas to download for offline use; weekly updates on Wi-Fi.

See docs/BACKLOG.md for what's next.

## Ground rules

1. **100% offline on the water.** Everything downloads before you launch. Nothing needs a network while paddling.
2. **Lowest possible power.** Raster chart tiles, overlays that don't animate, GPS sampled only as often as needed, and no redraws while you aren't touching the screen.
3. **Official data first.** NOAA charts, NWS forecasts, NOAA tide and current predictions, NDBC buoys.

## Data sources

| Data | Source | Offline form |
|---|---|---|
| Charts | NOAA Chart Display Service (NCDS) | MBTiles per region, updated weekly |
| Marine forecast | NWS Coastal Waters Forecast (CWF), Gray ME office | Latest text, cached at sync |
| Tides | NOAA CO-OPS tide predictions | Predictions stored a year ahead |
| Currents | NOAA CO-OPS current predictions | Max/slack predictions six months ahead |
| Wind / weather grid | NWS gridpoint forecast (api.weather.gov) | Hourly values for a 6×5 grid, refreshed hourly |
| Water temperature | NOAA CO-OPS, Rockland | Latest reading |
| Forecast map layers | Open-Meteo weather + marine APIs (free, non-commercial) | 72 h on a 12×20 grid, refreshed every 3 h |

## Project layout

```
KayakAssist/
  App/        app entry, tab structure
  Map/        chart view, overlays, time scrubber
  Data/       models, offline store, sync
  Resources/  assets
docs/         architecture and design notes
project.yml   XcodeGen spec (generates the Xcode project)
```

## Building

Requires a Mac with Xcode 16+.

```sh
brew install xcodegen
xcodegen
open KayakAssist.xcodeproj
```

## Testing location in the simulator

The simulator's built-in locations (City Run, Freeway Drive) are in California, off the Maine charts.
Use the test paddle instead: in Xcode, **Debug → Simulate Location → Add GPX File to Workspace…**, pick
`TestData/HogIslandLoop.gpx`, then choose it from the same menu while the app runs. It leaves
Muscongus Harbor, circles Hog Island clockwise at about 3 knots with breaks at the Audubon Camp beach,
the Crotch Islands and the south tip campground, and returns. To change it, edit the waypoints in
`scripts/make-test-paddle.py` and run `python3 scripts/make-test-paddle.py`.

Xcode plays GPX in real time (the full loop takes ~2¼ hours), so there are fast copies too:
`HogIslandLoop-10x.gpx` (~14 min) and `HogIslandLoop-60x.gpx` (~2½ min). With these, set the
track's save interval to 10 sec so the track still gets enough points.

## Preloading charts

To ship the app with charts already on it (no first-time download):

1. Run the app in the simulator, open **Charts**, and let your areas finish downloading.
2. `sh scripts/export-charts.sh` copies the chart database into `KayakAssist/Resources/Charts/`.
3. `xcodegen`, then build. On first launch the app loads those charts.

The database is kept out of git because of its size.

## Design

The UI mockups are on the design canvas in Claude.
