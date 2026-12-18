#!/usr/bin/env python3
"""Builds TestData/HogIslandLoop.gpx, a simulated paddle for Xcode's location simulation.

Waypoints are traced from NOAA chart tiles and given as zoom-14 tile coordinates
(fractional x, y), so they're easy to check against the chart. Edit WAYPOINTS and run:
    python3 scripts/make-test-paddle.py

Xcode plays GPX files in real time, so it also writes sped-up copies
(HogIslandLoop-10x.gpx, HogIslandLoop-60x.gpx) for quick tests.
"""
import datetime
import math

ZOOM = 14
SPEED_KNOTS = 3.0
POINT_EVERY_S = 30
START_UTC = datetime.datetime(2026, 7, 11, 13, 0, 0)  # 9:00 AM EDT

# (tile x, tile y, label or None, break minutes)
WAYPOINTS = [
    (5031.57, 5959.59, "Muscongus Harbor (start)", 0),
    (5031.78, 5959.59, None, 0),
    (5031.95, 5959.30, "Muscongus Sound", 0),
    (5032.00, 5959.05, None, 0),
    (5032.25, 5958.80, "Hockomock Channel", 0),
    (5032.55, 5958.86, "North tip of Hog Island", 0),
    # Beach on the outer (north-east) side of the camp, away from the dock that faces the mainland.
    (5032.74, 5958.96, "Audubon Camp beach (break)", 15),
    (5032.85, 5959.02, None, 0),
    (5032.82, 5959.15, "East side of Hog Island", 0),
    (5032.80, 5959.35, None, 0),
    (5032.93, 5959.49, "Crotch Islands (break)", 15),
    (5032.75, 5959.75, None, 0),
    (5032.60, 5959.98, None, 0),
    (5032.40, 5960.18, "South tip campground (break)", 20),
    (5032.20, 5960.33, "Hog Island Bar", 0),
    (5032.02, 5960.30, None, 0),
    (5031.95, 5960.00, "Muscongus Sound", 0),
    (5031.85, 5959.75, None, 0),
    (5031.62, 5959.62, None, 0),
    (5031.57, 5959.59, "Muscongus Harbor (finish)", 0),
]


def to_latlon(x, y):
    n = 2 ** ZOOM
    lon = x / n * 360 - 180
    lat = math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * y / n))))
    return lat, lon


def metres(a, b):
    r = 6371000
    la1, lo1, la2, lo2 = map(math.radians, (*a, *b))
    h = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin((lo2 - lo1) / 2) ** 2
    return 2 * r * math.asin(math.sqrt(h))


def build(speedup=1):
    speed = SPEED_KNOTS * 1852 / 3600 * speedup
    points = [(to_latlon(x, y), label, stop) for x, y, label, stop in WAYPOINTS]
    t = START_UTC
    total = 0.0
    rows = []

    def add(p, when, name=None):
        tag = f"<name>{name}</name>" if name else ""
        rows.append(f'  <wpt lat="{p[0]:.6f}" lon="{p[1]:.6f}">{tag}<time>{when:%Y-%m-%dT%H:%M:%SZ}</time></wpt>')

    add(points[0][0], t, points[0][1])
    for i in range(1, len(points)):
        a, b = points[i - 1][0], points[i][0]
        d = metres(a, b)
        total += d
        steps = max(1, int(d / (speed * POINT_EVERY_S)))  # a point every ~30 s of playback
        for k in range(1, steps + 1):
            f = k / steps
            t += datetime.timedelta(seconds=d / steps / speed)
            add((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f), t, points[i][1] if k == steps else None)
        for _ in range(points[i][2]):  # sit still for the break, one fix a minute (scaled)
            t += datetime.timedelta(minutes=1) / speedup
            add(b, t)

    stops = ", ".join(f"{label.replace(' (break)', '')} ({m} min)" for _, _, label, m in WAYPOINTS if m)
    header = [
        '<?xml version="1.0"?>',
        '<gpx version="1.1" creator="KayakAssist">',
        f"  <!-- Test paddle: Muscongus Harbor, clockwise around Hog Island and back."
        + (f" PLAYS {speedup}x FASTER than real time." if speedup > 1 else ""),
        f"       Breaks: {stops}.",
        f"       ~{total / 1852:.1f} nm at {SPEED_KNOTS:g} kt; plays in {(t - START_UTC).total_seconds() / 60:.1f} min.",
        "       Traced from NOAA chart tiles; approximate, for simulator testing only. -->",
    ]
    name = "TestData/HogIslandLoop.gpx" if speedup == 1 else f"TestData/HogIslandLoop-{speedup}x.gpx"
    with open(name, "w") as f:
        f.write("\n".join(header + rows + ["</gpx>"]) + "\n")
    print(f"{name}: {total / 1852:.2f} nm, {len(rows)} points, plays in {(t - START_UTC).total_seconds() / 60:.1f} min")


if __name__ == "__main__":
    for speedup in (1, 10, 60):
        build(speedup)
