import CoreLocation
import MapLibre
import UIKit

/// An arrow drawn on the chart (wind or current), pointing the way it flows.
struct MapArrow: Equatable {
    enum Kind: String { case wind, current }
    var at: LatLon
    /// Direction it's going toward, degrees true.
    var toward: Double
    /// Knots; sets the arrow's size.
    var knots: Double
    var kind: Kind
}

/// A shaded area on the chart (fog, rain, thunderstorms).
struct MapShade: Equatable {
    enum Kind: String, CaseIterable { case fog, rain, storm }
    var kind: Kind
    var ring: [LatLon]
    /// 0–1: how strongly to tint.
    var intensity: Double
}

/// Everything drawn over the chart apart from the recorded track.
struct MapOverlays: Equatable {
    var route: [LatLon] = []
    var selectedWaypoint: Int? = nil
    var plannedMarker: LatLon? = nil
    var predicted: [LatLon] = []
    var predictedMarker: LatLon? = nil
    var arrows: [MapArrow] = []
    var shades: [MapShade] = []
}

/// Draws `MapOverlays` with MapLibre layers. Shades go lowest, then arrows,
/// planned route (blue), predicted route (red), and markers on top.
enum OverlayLayers {
    private static func byZoom(_ stops: [Double: Double]) -> NSExpression {
        let dict = Dictionary(uniqueKeysWithValues: stops.map { (NSNumber(value: $0.key), NSNumber(value: $0.value)) })
        // Built directly: iOS now refuses this function inside NSExpression(format:).
        return NSExpression(forMLNInterpolating: .zoomLevelVariable, curveType: .linear,
                            parameters: nil, stops: NSExpression(forConstantValue: dict))
    }

    static func render(_ o: MapOverlays, on style: MLNStyle) {
        renderShades(o.shades, on: style)
        renderArrows(o.arrows, on: style)

        line("route", o.route, color: RouteColors.planned, dashed: false, on: style)
        points("route-waypoints", o.route, radius: 6, fill: .white, stroke: RouteColors.planned, on: style)
        points("route-selected", o.selectedWaypoint.flatMap { o.route.indices.contains($0) ? [o.route[$0]] : nil } ?? [],
               radius: 10, fill: RouteColors.planned, stroke: .white, on: style)
        points("planned-marker", o.plannedMarker.map { [$0] } ?? [], radius: 8, fill: .white,
               stroke: RouteColors.planned, on: style)

        line("predicted", o.predicted, color: RouteColors.predicted, dashed: true, on: style)
        points("predicted-marker", o.predictedMarker.map { [$0] } ?? [], radius: 8, fill: .white,
               stroke: RouteColors.predicted, on: style)
    }

    // MARK: - Lines and points

    private static func polyline(_ pts: [LatLon]) -> MLNShape? {
        guard pts.count > 1 else { return nil }
        let coords = pts.map(\.coordinate)
        return coords.withUnsafeBufferPointer { MLNPolylineFeature(coordinates: $0.baseAddress!, count: UInt($0.count)) }
    }

    private static func line(_ id: String, _ pts: [LatLon], color: UIColor, dashed: Bool, on style: MLNStyle) {
        let shape = polyline(pts)
        if let source = style.source(withIdentifier: id) as? MLNShapeSource { source.shape = shape; return }
        let source = MLNShapeSource(identifier: id, shape: shape, options: nil)
        style.addSource(source)
        let layer = MLNLineStyleLayer(identifier: "\(id)-line", source: source)
        layer.lineColor = NSExpression(forConstantValue: color)
        layer.lineWidth = byZoom([10: 2, 14: 3.5, 18: 6])
        layer.lineJoin = NSExpression(forConstantValue: "round")
        layer.lineCap = NSExpression(forConstantValue: "round")
        if dashed { layer.lineDashPattern = NSExpression(forConstantValue: [2, 1.5]) }
        style.addLayer(layer)
    }

    private static func points(_ id: String, _ pts: [LatLon], radius: Double, fill: UIColor, stroke: UIColor,
                               on style: MLNStyle) {
        let shape = MLNShapeCollectionFeature(shapes: pts.map {
            let p = MLNPointFeature()
            p.coordinate = $0.coordinate
            return p
        })
        if let source = style.source(withIdentifier: id) as? MLNShapeSource { source.shape = shape; return }
        let source = MLNShapeSource(identifier: id, shape: shape, options: nil)
        style.addSource(source)
        let layer = MLNCircleStyleLayer(identifier: "\(id)-dots", source: source)
        layer.circleRadius = NSExpression(forConstantValue: radius)
        layer.circleColor = NSExpression(forConstantValue: fill)
        layer.circleStrokeColor = NSExpression(forConstantValue: stroke)
        layer.circleStrokeWidth = NSExpression(forConstantValue: 3)
        style.addLayer(layer)
    }

    // MARK: - Arrows

    private static func renderArrows(_ arrows: [MapArrow], on style: MLNStyle) {
        let features: [MLNPointFeature] = arrows.map { a in
            let p = MLNPointFeature()
            p.coordinate = a.at.coordinate
            p.attributes = ["icon": "arrow-\(a.kind.rawValue)", "rotation": a.toward,
                            "scale": max(0.5, min(1.6, 0.5 + a.knots / 15))]
            return p
        }
        let shape = MLNShapeCollectionFeature(shapes: features)
        if let source = style.source(withIdentifier: "arrows") as? MLNShapeSource { source.shape = shape; return }
        style.setImage(arrowImage(color: UIColor(red: 0.76, green: 0.25, blue: 0.05, alpha: 1)), forName: "arrow-wind")
        style.setImage(arrowImage(color: UIColor(red: 0.04, green: 0.37, blue: 0.47, alpha: 1)), forName: "arrow-current")
        let source = MLNShapeSource(identifier: "arrows", shape: shape, options: nil)
        style.addSource(source)
        let layer = MLNSymbolStyleLayer(identifier: "arrows-symbols", source: source)
        layer.iconImageName = NSExpression(forKeyPath: "icon")
        layer.iconRotation = NSExpression(forKeyPath: "rotation")
        layer.iconScale = NSExpression(forKeyPath: "scale")
        layer.iconRotationAlignment = NSExpression(forConstantValue: "map")
        layer.iconAllowsOverlap = NSExpression(forConstantValue: true)
        layer.iconIgnoresPlacement = NSExpression(forConstantValue: true)
        style.addLayer(layer)
    }

    /// An arrow pointing up (north), rotated per feature.
    private static func arrowImage(color: UIColor) -> UIImage {
        let size = CGSize(width: 24, height: 40)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 12, y: 2))
            path.addLine(to: CGPoint(x: 22, y: 16))
            path.addLine(to: CGPoint(x: 15, y: 16))
            path.addLine(to: CGPoint(x: 15, y: 38))
            path.addLine(to: CGPoint(x: 9, y: 38))
            path.addLine(to: CGPoint(x: 9, y: 16))
            path.addLine(to: CGPoint(x: 2, y: 16))
            path.close()
            UIColor.white.setStroke()
            path.lineWidth = 2.5
            path.stroke()
            color.setFill()
            path.fill()
        }
    }

    // MARK: - Shaded areas

    private static func renderShades(_ shades: [MapShade], on style: MLNStyle) {
        let colors: [MapShade.Kind: UIColor] = [
            .fog: UIColor(white: 0.55, alpha: 1),
            .rain: UIColor(red: 0.15, green: 0.4, blue: 0.85, alpha: 1),
            .storm: UIColor(red: 0.6, green: 0.1, blue: 0.6, alpha: 1),
        ]
        for kind in MapShade.Kind.allCases {
            let id = "shade-\(kind.rawValue)"
            let features: [MLNPolygonFeature] = shades.filter { $0.kind == kind && $0.ring.count > 2 }.map { s in
                let coords = s.ring.map(\.coordinate)
                let polygon = coords.withUnsafeBufferPointer {
                    MLNPolygonFeature(coordinates: $0.baseAddress!, count: UInt($0.count))
                }
                polygon.attributes = ["opacity": 0.12 + 0.33 * max(0, min(1, s.intensity))]
                return polygon
            }
            let shape = MLNShapeCollectionFeature(shapes: features)
            if let source = style.source(withIdentifier: id) as? MLNShapeSource { source.shape = shape; continue }
            let source = MLNShapeSource(identifier: id, shape: shape, options: nil)
            style.addSource(source)
            let layer = MLNFillStyleLayer(identifier: "\(id)-fill", source: source)
            layer.fillColor = NSExpression(forConstantValue: colors[kind])
            layer.fillOpacity = NSExpression(forKeyPath: "opacity")
            layer.fillOutlineColor = NSExpression(forConstantValue: UIColor.clear)
            if let chart = style.layer(withIdentifier: "noaa-chart") {
                style.insertLayer(layer, above: chart)
            } else {
                style.addLayer(layer)
            }
        }
    }
}
