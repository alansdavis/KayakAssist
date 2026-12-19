import MapLibre
import SwiftUI
import UIKit

/// The coloured forecast layer shown on the chart (one at a time, as in PredictWind).
enum FieldLayer: String, CaseIterable, Identifiable {
    case wind, gust, waves, rain, cloud, visibility, air, seaTemp
    var id: String { rawValue }

    var title: String {
        switch self {
        case .wind: "Wind"
        case .gust: "Gusts"
        case .waves: "Waves"
        case .rain: "Rain"
        case .cloud: "Cloud"
        case .visibility: "Fog"
        case .air: "Air temp"
        case .seaTemp: "Sea temp"
        }
    }

    var symbol: String {
        switch self {
        case .wind: "wind"
        case .gust: "tornado"
        case .waves: "water.waves"
        case .rain: "cloud.rain"
        case .cloud: "cloud"
        case .visibility: "cloud.fog"
        case .air: "thermometer.medium"
        case .seaTemp: "thermometer.and.liquid.waves"
        }
    }

    var kind: FieldKind {
        switch self {
        case .wind: .wind
        case .gust: .gust
        case .waves: .waves
        case .rain: .rain
        case .cloud: .cloud
        case .visibility: .visibility
        case .air: .air
        case .seaTemp: .seaTemp
        }
    }

    var unit: String {
        switch self {
        case .wind, .gust: "kt"
        case .waves: "ft"
        case .rain: "in/h"
        case .cloud: "%"
        case .visibility: "nm"
        case .air, .seaTemp: "°F"
        }
    }

    /// Streaks show flow direction for these layers.
    var streaks: (speed: FieldKind, direction: FieldKind)? {
        switch self {
        case .wind, .gust: (.wind, .windDir)
        case .waves: (.waves, .waveDir)
        default: nil
        }
    }

    /// Colour stops: value → RGBA (0–1).
    var stops: [(Double, (Double, Double, Double, Double))] {
        switch self {
        case .wind, .gust: [
            (0, (0.36, 0.17, 0.63, 0.75)), (5, (0.20, 0.30, 0.90, 0.75)), (10, (0.18, 0.71, 0.66, 0.75)),
            (15, (0.71, 0.83, 0.20, 0.78)), (20, (0.95, 0.70, 0.16, 0.8)), (25, (0.90, 0.26, 0.18, 0.82)),
            (30, (0.64, 0.10, 0.10, 0.85)), (40, (0.37, 0.04, 0.04, 0.88)), (50, (0.10, 0.02, 0.02, 0.9)),
        ]
        case .waves: [
            (0, (0.20, 0.30, 0.90, 0.6)), (1, (0.18, 0.60, 0.85, 0.7)), (2, (0.18, 0.75, 0.55, 0.75)),
            (3, (0.85, 0.85, 0.20, 0.78)), (4, (0.95, 0.60, 0.16, 0.8)), (6, (0.90, 0.20, 0.15, 0.82)), (10, (0.45, 0.05, 0.25, 0.85)),
        ]
        case .rain: [
            (0, (0.3, 0.5, 1.0, 0.0)), (0.005, (0.3, 0.6, 1.0, 0.35)), (0.05, (0.15, 0.40, 0.95, 0.6)),
            (0.15, (0.35, 0.20, 0.85, 0.7)), (0.4, (0.75, 0.10, 0.60, 0.8)),
        ]
        case .cloud: [(0, (1, 1, 1, 0)), (50, (0.95, 0.96, 0.98, 0.45)), (100, (0.85, 0.87, 0.90, 0.75))]
        case .visibility: [(0, (0.45, 0.47, 0.52, 0.8)), (0.5, (0.6, 0.62, 0.66, 0.65)), (1, (0.75, 0.77, 0.8, 0.45)),
                          (3, (0.9, 0.9, 0.92, 0.15)), (5, (1, 1, 1, 0))]
        case .air: [(10, (0.40, 0.20, 0.80, 0.7)), (30, (0.20, 0.45, 0.95, 0.7)), (45, (0.15, 0.75, 0.75, 0.7)),
                    (60, (0.55, 0.85, 0.25, 0.7)), (75, (0.98, 0.70, 0.15, 0.72)), (90, (0.90, 0.20, 0.15, 0.75))]
        case .seaTemp: [(32, (0.40, 0.20, 0.80, 0.7)), (40, (0.20, 0.45, 0.95, 0.7)), (50, (0.15, 0.75, 0.75, 0.7)),
                        (60, (0.55, 0.85, 0.25, 0.7)), (70, (0.98, 0.70, 0.15, 0.72))]
        }
    }

    /// Values marked on the legend.
    var ticks: [Double] {
        switch self {
        case .wind, .gust: [5, 10, 15, 20, 25, 30, 35, 40, 45, 50]
        case .waves: [1, 2, 3, 4, 6, 8, 10]
        case .rain: [0.01, 0.05, 0.15, 0.4]
        case .cloud: [25, 50, 75, 100]
        case .visibility: [0.25, 0.5, 1, 3, 5]
        case .air: [20, 40, 60, 80]
        case .seaTemp: [35, 45, 55, 65]
        }
    }

    func color(_ v: Double) -> (Double, Double, Double, Double) {
        let s = stops
        guard let first = s.first, let last = s.last else { return (0, 0, 0, 0) }
        if v <= first.0 { return first.1 }
        if v >= last.0 { return last.1 }
        for i in 1..<s.count where v <= s[i].0 {
            let (a, b) = (s[i - 1], s[i])
            let f = (v - a.0) / (b.0 - a.0)
            return (a.1.0 + (b.1.0 - a.1.0) * f, a.1.1 + (b.1.1 - a.1.1) * f,
                    a.1.2 + (b.1.2 - a.1.2) * f, a.1.3 + (b.1.3 - a.1.3) * f)
        }
        return last.1
    }

    var gradient: LinearGradient {
        let s = stops, lo = s.first!.0, hi = s.last!.0
        return LinearGradient(stops: s.map { v, c in
            .init(color: Color(red: c.0, green: c.1, blue: c.2).opacity(max(c.3, 0.85)), location: (v - lo) / (hi - lo))
        }, startPoint: .leading, endPoint: .trailing)
    }
}

/// A rendered forecast layer, ready to put on the map. Equal ids mean the same picture.
struct FieldImage: Equatable {
    let id: String
    /// 0 = regional (drawn first), 1 = detailed local grid on top.
    let slot: Int
    let image: UIImage
    let south: Double, north: Double, west: Double, east: Double

    static func == (a: FieldImage, b: FieldImage) -> Bool { a.id == b.id }

    /// Paints `layer` at `time` over the data's area. With `feather`, the edges fade out so a
    /// detailed grid blends into the coarse one beneath it.
    static func render(_ layer: FieldLayer, data: FieldData, time: Date, slot: Int, feather: Bool) -> FieldImage? {
        guard let south = data.lats.first, let north = data.lats.last,
              let west = data.lons.first, let east = data.lons.last else { return nil }
        let w = 340, h = 220
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        var any = false
        for y in 0..<h {
            // Mercator-correct row latitude so the picture lines up with the chart.
            let mercN = log(tan(.pi / 4 + north * .pi / 360)), mercS = log(tan(.pi / 4 + south * .pi / 360))
            let merc = mercN - (mercN - mercS) * (Double(y) + 0.5) / Double(h)
            let lat = (2 * atan(exp(merc)) - .pi / 2) * 180 / .pi
            for x in 0..<w {
                let lon = west + (east - west) * (Double(x) + 0.5) / Double(w)
                guard let v = data.value(layer.kind, at: LatLon(lat: lat, lon: lon), time: time) else { continue }
                var c = layer.color(v)
                if feather {
                    let edge = min(Double(x), Double(w - 1 - x), Double(y) * Double(w) / Double(h), Double(h - 1 - y) * Double(w) / Double(h))
                    c.3 *= min(1, edge / 24)
                }
                let i = (y * w + x) * 4
                // Premultiplied RGBA.
                pixels[i] = UInt8(c.0 * c.3 * 255); pixels[i + 1] = UInt8(c.1 * c.3 * 255)
                pixels[i + 2] = UInt8(c.2 * c.3 * 255); pixels[i + 3] = UInt8(c.3 * 255)
                any = true
            }
        }
        guard any,
              let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        let hour = Int(time.timeIntervalSince1970 / 600)
        return FieldImage(id: "\(slot)-\(layer.rawValue)-\(data.model.rawValue)-\(Int(data.downloaded.timeIntervalSince1970))-\(hour)",
                          slot: slot, image: UIImage(cgImage: cg), south: south, north: north, west: west, east: east)
    }

    /// Puts the pictures on the map just above the chart (regional under detailed), at
    /// `opacity`, or removes them.
    static func apply(_ fields: [FieldImage], opacity: Double, to style: MLNStyle) {
        for slot in 0...1 {
            let id = "forecast-field-\(slot)"
            guard let field = fields.first(where: { $0.slot == slot }) else {
                if let layer = style.layer(withIdentifier: "\(id)-layer") { style.removeLayer(layer) }
                if let source = style.source(withIdentifier: id) { style.removeSource(source) }
                continue
            }
            let quad = MLNCoordinateQuad(
                topLeft: .init(latitude: field.north, longitude: field.west),
                bottomLeft: .init(latitude: field.south, longitude: field.west),
                bottomRight: .init(latitude: field.south, longitude: field.east),
                topRight: .init(latitude: field.north, longitude: field.east))
            if let source = style.source(withIdentifier: id) as? MLNImageSource {
                source.coordinates = quad
                source.image = field.image
                (style.layer(withIdentifier: "\(id)-layer") as? MLNRasterStyleLayer)?.rasterOpacity =
                    NSExpression(forConstantValue: opacity)
                continue
            }
            let source = MLNImageSource(identifier: id, coordinateQuad: quad, image: field.image)
            style.addSource(source)
            let layer = MLNRasterStyleLayer(identifier: "\(id)-layer", source: source)
            layer.rasterFadeDuration = NSExpression(forConstantValue: 0)
            layer.rasterOpacity = NSExpression(forConstantValue: opacity)
            // Regional just above the chart; detailed just above regional.
            if slot == 1, let below = style.layer(withIdentifier: "forecast-field-0-layer") {
                style.insertLayer(layer, above: below)
            } else if let chart = style.layer(withIdentifier: "noaa-chart") {
                style.insertLayer(layer, above: chart)
            } else {
                style.addLayer(layer)
            }
        }
    }
}

/// Colour scale at the bottom of the map, like the knots bar in PredictWind.
struct FieldLegend: View {
    let layer: FieldLayer
    let model: ForecastModel
    var opacity: Double = 1

    var body: some View {
        let lo = layer.stops.first!.0, hi = layer.stops.last!.0
        HStack(spacing: 8) {
            Text(model.title).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(layer.gradient).opacity(0.35 + 0.65 * opacity)
                    ForEach(layer.ticks, id: \.self) { t in
                        Text(t < 1 ? String(format: "%g", t) : String(format: "%.0f", t))
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.6), radius: 1)
                            .position(x: geo.size.width * (t - lo) / (hi - lo), y: geo.size.height / 2)
                    }
                }
            }
            .frame(height: 20)
            Text(layer.unit).font(.caption2.weight(.bold))
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(.regularMaterial, in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(layer.title) scale in \(layer.unit), \(model.title) model")
    }
}
