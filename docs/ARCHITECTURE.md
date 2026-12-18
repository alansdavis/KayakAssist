# Architecture

## Principles

- **Sync, then go offline.** One "Prepare trip" sync pulls everything for the chosen area and
  days. After that the app never touches the network on the water.
- **Battery first.** Each feature has a power budget; when something costs power, the user turns it on.

## Layers

```
SwiftUI views (Map home, Forecast, Tides, Plan, Charts)
        │
   ViewModels (@Observable)
        │
 Domain services ── TimeCursor (the selected forecast hour, shared by every overlay)
        │          ── RouteService (waypoints, legs, ETA, ferry angle)
        │          ── TrackService (GPS log)
        │
 Offline store (SQLite via GRDB) + MBTiles files
        │
 Sync (only when online): NCDS MBTiles, NWS CWF, CO-OPS tides/currents, NDBC buoys, wind grid
```

## Map

- MapLibre Native for iOS with the NOAA Chart Display Service as a raster source
  (cached tiles, 256 px PNG). NOAA's tile levels are standard zoom minus 2, so
  `NOAATileURLProtocol` rewrites `kayakassist-z/{z}/{y}/{x}` to `MapServer/tile/{z-2}/{y}/{x}`; usable zoom 2–18.
- Offline: MapLibre offline packs (`MLNTilePyramidOfflineRegion`) store an area's tiles on the phone;
  the map then reads them with no network. NOAA's weekly MBTiles packages are a possible later alternative.
- Overlays are lightweight vector layers redrawn only when the time cursor or viewport changes.
- No continuous animation; wind and current are static arrows for the selected hour.

## Location and power

- Planning (not tracking): location only when the app is in the foreground, reduced accuracy is fine.
- Tracking: `CLLocationManager` with `activityType = .otherNavigation`,
  `distanceFilter` ≈ 10–20 m, `desiredAccuracy = kCLLocationAccuracyNearestTenMeters`,
  `pausesLocationUpdatesAutomatically = true`, background location only while a track is on.
- Screen can dim or lock during tracking; the log keeps recording.

## Data

| Store | Contents |
|---|---|
| MapLibre offline store | NOAA chart tiles per downloaded area |
| `forecast` | CWF text per zone and issuance, parsed periods, advisories |
| `tides` / `currents` | Station metadata and predictions (hi/lo, max flood/ebb, slack) |
| `obs` | Buoy observations, last 3 days |
| `wind` | Gridded hourly wind/gust/wave for the synced area |
| `routes`, `tracks` | User data, kept on the phone; export as GPX |

## Open questions

- Wind grid source and resolution for small bays.
- Whether to bundle a starter midcoast chart pack with the app.
