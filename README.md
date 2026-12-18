# KayakAssist

An iPhone app for sea kayak navigation on the Maine coast, starting with the midcoast
(Muscongus Bay, Penobscot Bay, Boothbay, Port Clyde).

The map is the home screen. You open to an official NOAA chart at your position. From there you plan,
research and paddle, with overlays you can switch on and scrub forward in time.

## Core features

- **Chart home:** official NOAA charts, current position, course over ground, speed.
- **Overlays:** wind, current, tide, weather, planned route, track, predicted progress and course,
  each toggled on its own from the long-press tool grid. See docs/BACKLOG.md for what's next.
- **Time scrubber:** step through predicted conditions hour by hour; every overlay follows.
- **Measure:** distance and bearing between any two points.
- **Routes:** tap to drop waypoints, with leg distances, total distance and ETA at your paddling speed.
- **Live tracking:** records your track with a save interval from 10 s to 60 min (30 s default);
  shows distance, time and average speed; the timeline marks where you were at any time today.
- **Marine forecast:** NWS Coastal Waters Forecast by zone, as a plain-language summary
  plus the original text, with a 3-day history of forecast vs. buoy measurements.
- **Tides & currents:** NOAA station predictions, slack water times.
- **Chart management:** pick areas on the chart to download for offline use; weekly updates on Wi-Fi;
  interrupted downloads resume; offline, zooming past the download enlarges the closest tiles.

## Ground rules

1. **100% offline on the water.** Everything downloads before you launch. Nothing needs a network while paddling.
2. **Lowest possible power.** Raster chart tiles, overlays that don't animate, GPS sampled only as often as needed, and no redraws while you aren't touching the screen.
3. **Official data first.** NOAA charts, NWS forecasts, NOAA tide and current predictions, NDBC buoys.

## Data sources

| Data | Source | Offline form |
|---|---|---|
| Charts | NOAA Chart Display Service (NCDS) | MBTiles per region, updated weekly |
| Marine forecast | NWS Coastal Waters Forecast (CWF), zones ANZ150–153 | Text + parsed periods, cached at sync |
| Tides | NOAA CO-OPS tide predictions | Predictions stored a year ahead |
| Currents | NOAA CO-OPS current predictions | Predictions stored a year ahead |
| Wind / waves grid | NOAA / open model data (TBD) | Gridded forecast cached at sync |
| Observations | NDBC buoys (e.g. 44007) | Last 3 days cached at sync |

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
