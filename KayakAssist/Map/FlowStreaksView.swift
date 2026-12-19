import MapLibre
import SwiftUI

/// Streaks drifting with the wind (or waves) over the chart, like PredictWind.
/// Each streak is anchored to a chart position, so it moves with the chart while you pan
/// or zoom. Animated while you plan; when `animated` is false (e.g. recording a track)
/// they are drawn as still streaks to save battery.
struct FlowStreaksView: View {
    let data: FieldSet
    let speed: FieldKind
    let direction: FieldKind
    let time: Date
    let viewport: LiveViewport
    let animated: Bool
    let color: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Particle {
        var p: LatLon
        var age: Double
        var trail: [LatLon]
    }

    private static let count = 260
    private static let life = 3.5

    var body: some View {
        if animated && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 20)) { context in
                Canvas { ctx, size in
                    _ = context.date // redraw each frame
                    guard let b = viewport.bounds else { return }
                    step(dt: 1.0 / 20, bounds: b, size: size)
                    draw(&ctx, bounds: b, size: size)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            Canvas { ctx, size in
                guard let b = viewport.bounds else { return }
                drawStill(&ctx, bounds: b, size: size)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    // Particle state lives outside SwiftUI's diffing: mutate a reference box.
    private final class Box { var particles: [Particle] = [] }
    private static let box = Box()

    private func spawn(_ b: MLNCoordinateBounds, size: CGSize, age: Double = 0) -> Particle {
        let pt = CGPoint(x: .random(in: 0...size.width), y: .random(in: 0...size.height))
        return Particle(p: LiveViewport.position(pt, in: b, size: size), age: age, trail: [])
    }

    private func step(dt: Double, bounds b: MLNCoordinateBounds, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        var ps = Self.box.particles
        if ps.count != Self.count {
            ps = (0..<Self.count).map { _ in spawn(b, size: size, age: .random(in: 0...Self.life)) }
        }
        // Speed: 1 knot moves about 2.5 pt per second on screen, whatever the zoom.
        let k = 2.5 * dt
        for i in ps.indices {
            ps[i].age += dt
            let pt = LiveViewport.point(ps[i].p, in: b, size: size)
            // Streaks that left the screen (by drifting or by panning) start again somewhere visible.
            guard ps[i].age < Self.life,
                  pt.x > -20, pt.x < size.width + 20, pt.y > -20, pt.y < size.height + 20,
                  let f = data.flow(speed: speed, from: direction, at: ps[i].p, time: time) else {
                ps[i] = spawn(b, size: size)
                continue
            }
            ps[i].trail.append(ps[i].p)
            if ps[i].trail.count > 8 { ps[i].trail.removeFirst() }
            let next = CGPoint(x: pt.x + f.east * k, y: pt.y - f.north * k)
            ps[i].p = LiveViewport.position(next, in: b, size: size)
        }
        Self.box.particles = ps
    }

    private func draw(_ ctx: inout GraphicsContext, bounds b: MLNCoordinateBounds, size: CGSize) {
        for p in Self.box.particles where p.trail.count > 1 {
            var path = Path()
            path.move(to: LiveViewport.point(p.trail[0], in: b, size: size))
            for t in p.trail.dropFirst() { path.addLine(to: LiveViewport.point(t, in: b, size: size)) }
            path.addLine(to: LiveViewport.point(p.p, in: b, size: size))
            let fade = min(1, p.age / 0.6) * min(1, (Self.life - p.age) / 0.8)
            ctx.stroke(path, with: .color(color.opacity(0.75 * fade)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
    }

    /// Short still streaks on a chart-anchored grid, pointing with the flow and longer where it's stronger.
    private func drawStill(_ ctx: inout GraphicsContext, bounds b: MLNCoordinateBounds, size: CGSize) {
        // Grid spacing in degrees that is about 34 pt on screen, snapped so the
        // streaks stay put on the chart while you pan.
        let degPerPt = (b.ne.longitude - b.sw.longitude) / Double(size.width)
        let spacing = 34 * degPerPt
        guard spacing > 0 else { return }
        let lon0 = (b.sw.longitude / spacing).rounded(.down) * spacing
        let lat0 = (b.sw.latitude / spacing).rounded(.down) * spacing
        var lat = lat0
        while lat < b.ne.latitude + spacing {
            var lon = lon0
            while lon < b.ne.longitude + spacing {
                let here = LatLon(lat: lat, lon: lon)
                if let f = data.flow(speed: speed, from: direction, at: here, time: time) {
                    let mag = hypot(f.east, f.north)
                    if mag > 0.5 {
                        let c = LiveViewport.point(here, in: b, size: size)
                        let len = min(22, 6 + mag * 0.8)
                        let dx = f.east / mag * len / 2, dy = -f.north / mag * len / 2
                        var path = Path()
                        path.move(to: CGPoint(x: c.x - dx, y: c.y - dy))
                        path.addLine(to: CGPoint(x: c.x + dx, y: c.y + dy))
                        ctx.stroke(path, with: .color(color.opacity(0.7)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    }
                }
                lon += spacing
            }
            lat += spacing
        }
    }
}
