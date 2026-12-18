# Backlog

Items agreed but not yet built. Newest decisions first.

## Weather overlay (to define)
Replaces the separate rain and fog overlays with one **Weather** overlay.
Open questions:
- Which conditions: rain, fog/visibility, thunderstorms, air temperature, water temperature?
- How to draw them without clutter: shaded areas, icons per grid cell, or a single summary badge?
- Source and resolution that work offline (NWS gridded forecast? model data?) and how far ahead.
- Thresholds that matter for kayaks (e.g. visibility under 1 nm, lightning risk).

## Route planner
- Tap to add waypoints, drag to move, leg distances and bearings, total distance.
- Save named routes; export/import GPX.
- Prerequisite for the comparison items below.

## Planned vs. actual vs. predicted progress
Overlays that can be on together, all following the timeline.
Colours (in `RouteColors`): **planned = blue**, **actual track = bright fuchsia**, **predicted = red**.
- **Route** (planned): the route line, with where you *should* be at the timeline's time
  given your planned start and speed.
- **Track** (actual): what you recorded, with where you *were* at the timeline's time. *(built)*
- **Predicted**: from your current position and average speed (and later, current and wind),
  where you'll be at the timeline's time and your ETA at each waypoint.
- A summary line: ahead/behind plan by N minutes, distance off route.

## Tracking follow-ups
- Track history: a list of saved tracks to view on the chart, rename, delete and export as GPX.
  (Saving with a name is built; tracks are stored under Tracks/ in the app's files.)
- Live speed and heading readout; distance to next waypoint.
- Auto-pause when stopped on shore.

## Timeline drives overlays
Wind, current, tide and weather overlays read the timeline's time once their data is in.
