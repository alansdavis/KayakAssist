import MapLibre
import SwiftUI

/// Streaks drifting with the wind (or waves) over the chart, like PredictWind.
/// Animated while you plan; when `animated` is false (e.g. recording a track) they
/// are drawn once as still streaks to save battery.
struct FlowStreaksView: View {
    let data: FieldData
    let speed: FieldKind
    let direction: FieldKind
    let time: Date
    /// Visible area of the chart; streaks reset when it changes.
    let bounds: MLNCoordinateBounds?
    let animated: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Particle {
        var x: Double, y: Double     // 0–1 across the view
        var age: Double
        var trail: [(Double, Double)]
    }

    private static let count = 260
    private static let life = 3.5

    var body: some View {
        GeometryReader { geo in
            if animated && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 20)) { context in
                    Canvas { ctx, size in
                        _ = context.date // redraw each frame
                        step(dt: 1.0 / 20, size: size)
                        draw(&ctx, size: size)
                    }
                }
            } else {
                Canvas { ctx, size in drawStill(&ctx, size: size) }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: boundsKey) { _, _ in Self.box.particles = [] }
        .accessibilityHidden(true)
    }

    private var boundsKey: String {
        guard let b = bounds else { return "" }
        return String(format: "%.3f,%.3f,%.3f,%.3f", b.sw.latitude, b.sw.longitude, b.ne.latitude, b.ne.longitude)
    }

    /// Screen position (0–1) → chart position.
    private func position(_ x: Double, _ y: Double) -> LatLon? {
        guard let b = bounds else { return nil }
        return LatLon(lat: b.ne.latitude - (b.ne.latitude - b.sw.latitude) * y,
                      lon: b.sw.longitude + (b.ne.longitude - b.sw.longitude) * x)
    }

    private func flow(_ x: Double, _ y: Double) -> (east: Double, north: Double)? {
        guard let p = position(x, y) else { return nil }
        return data.flow(speed: speed, from: direction, at: p, time: time)
    }

    // Particle state lives outside SwiftUI's diffing: mutate a reference box.
    private final class Box { var particles: [Particle] = [] }
    private static let box = Box()

    private func step(dt: Double, size: CGSize) {
        var ps = Self.box.particles
        if ps.count != Self.count {
            ps = (0..<Self.count).map { _ in Particle(x: .random(in: 0...1), y: .random(in: 0...1), age: .random(in: 0...Self.life), trail: []) }
        }
        // Speed: 1 knot moves about 2.5 pt per second on screen, whatever the zoom.
        let k = 2.5 * dt
        for i in ps.indices {
            ps[i].age += dt
            guard ps[i].age < Self.life, let f = flow(ps[i].x, ps[i].y),
                  ps[i].x > 0, ps[i].x < 1, ps[i].y > 0, ps[i].y < 1 else {
                ps[i] = Particle(x: .random(in: 0...1), y: .random(in: 0...1), age: 0, trail: [])
                continue
            }
            ps[i].trail.append((ps[i].x, ps[i].y))
            if ps[i].trail.count > 8 { ps[i].trail.removeFirst() }
            ps[i].x += f.east * k / size.width
            ps[i].y -= f.north * k / size.height
        }
        Self.box.particles = ps
    }

    private func draw(_ ctx: inout GraphicsContext, size: CGSize) {
        for p in Self.box.particles where p.trail.count > 1 {
            var path = Path()
            path.move(to: CGPoint(x: p.trail[0].0 * size.width, y: p.trail[0].1 * size.height))
            for t in p.trail.dropFirst() { path.addLine(to: CGPoint(x: t.0 * size.width, y: t.1 * size.height)) }
            path.addLine(to: CGPoint(x: p.x * size.width, y: p.y * size.height))
            let fade = min(1, p.age / 0.6) * min(1, (Self.life - p.age) / 0.8)
            ctx.stroke(path, with: .color(.white.opacity(0.65 * fade)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
    }

    /// Short still streaks on a grid, pointing with the flow and longer where it's stronger.
    private func drawStill(_ ctx: inout GraphicsContext, size: CGSize) {
        let step = 34.0
        var y = step / 2
        while y < size.height {
            var x = step / 2
            while x < size.width {
                if let f = flow(x / size.width, y / size.height) {
                    let mag = hypot(f.east, f.north)
                    if mag > 0.5 {
                        let len = min(22, 6 + mag * 0.8)
                        let dx = f.east / mag * len / 2, dy = -f.north / mag * len / 2
                        var path = Path()
                        path.move(to: CGPoint(x: x - dx, y: y - dy))
                        path.addLine(to: CGPoint(x: x + dx, y: y + dy))
                        ctx.stroke(path, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    }
                }
                x += step
            }
            y += step
        }
    }
}
