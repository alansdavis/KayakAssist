# Backlog

## Built (Dec 2026)
- **Route planner** (Plan tab): tap to add waypoints, select to move or delete; legs with distance
  and bearing (°T and °M); total, time and finish at your speed; save, show on map, share GPX.
- **Planned vs. actual vs. predicted**: planned route and "where you should be" in blue, your track
  in fuchsia, predicted path and "where you'll be" in red; minutes ahead/behind, off-route distance, ETA.
- **Tracking extras**: saved tracks list with GPX sharing; heading; moving time and moving average.
- **Tides and currents**: NOAA predictions for midcoast stations, offline; Tides tab; map overlays.
- **Wind and weather**: NWS hourly grid forecast, offline; wind arrows; Weather = summary badge
  (visibility/fog, rain, thunder, air and water temperature) plus shaded fog/rain/storm areas;
  Forecast tab with the NWS coastal waters forecast text.

- **Weather detail** (Forecast tab, from the design): conditions-coloured hero card, wind dial,
  kayak read, thunder banner, hourly strip, wind and visibility/rain charts, cold-water note.
- **Marine forecast**: zone picker, parsed periods with chips and kayak read, NWS text and synopsis,
  past 3 days vs. buoy 44007.
- **SOS**: red button on the map; position in DDM and decimal; nearest named place; MAYDAY call with
  your caller name; Call 911 and Text position.

- **Forecast map** (PredictWind-style): coloured layer for wind, gusts, waves, rain, cloud, fog,
  air and sea temperature from Open-Meteo (HRRR, NBM, ECMWF, GFS or best match) on a ~7 km grid,
  moving streaks for wind and waves, colour scale, tap-anywhere readout; kept offline.
- **SOS in the tab bar**; offline charts moved into the map tools; consistent tide-chart scale per station.

## Next
- **Gridded currents**: Open-Meteo's ocean currents are ~8 km and not meant for coastal navigation.
  NECOFS (UMass FVCOM model for the Gulf of Maine) has much finer currents for the bays; worth trying.
- **Lightning / CAPE layer** for thunderstorm risk.
- **Crossing planner extras** (designed): best launch window, ferry angle against current, return-by time.
- **Float plan**: who's going, kayak colour, return time; shared with a contact; feeds the SOS caller name.
- **Route editing**: drag waypoints; insert between two; name waypoints; import GPX.
- **Magnetic variation** from the World Magnetic Model instead of a fixed 15° W.
- **Predictions with current and wind**: adjust predicted speed and ETA for tidal current and headwind.
- **Saved track on the chart**: open a saved track to view it, rename it.
- **Forecast along a route**: wind and weather at each waypoint at its planned time.
- **More named places** for the SOS landmark (islands and points from the chart data).
- **Trip prep**: one "Get ready" button that refreshes charts, tides, currents and forecast before launch,
  with the age of each shown.

## Hiking and overlanding (future apps)
- USGS topo and topo + aerial base maps are built (Map style in the map tools); reuse them.
- Overlays: Forest Service Motor Vehicle Use Maps (legal routes), BLM roads, trailheads.
