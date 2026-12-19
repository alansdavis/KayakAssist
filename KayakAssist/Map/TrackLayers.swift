import CoreLocation
import MapLibre
import UIKit

/// Line colours for the three kinds of route on the chart.
enum RouteColors {
    /// Your recorded track: bright fuchsia.
    static let track = UIColor(red: 1.0, green: 0.0, blue: 0.8, alpha: 1)
    /// Your planned route (route planner, coming next): blue.
    static let planned = UIColor(red: 0.0, green: 0.42, blue: 1.0, alpha: 1)
    /// Predicted route from your current position and speed: red.
    static let predicted = UIColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1)
}

extension Array where Element == TrackPoint {
    /// Where you were at `date`, interpolated between points. Before the track starts: nil.
    /// After the last point: the last point (where you are now).
    func position(at date: Date) -> CLLocationCoordinate2D? {
        guard let first, let last, date >= first.time else { return nil }
        if date >= last.time { return last.coordinate }
        guard let next = firstIndex(where: { $0.time >= date }), next > 0 else { return first.coordinate }
        let a = self[next - 1], b = self[next]
        let span = b.time.timeIntervalSince(a.time)
        let t = span > 0 ? date.timeIntervalSince(a.time) / span : 0
        return CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t,
                                      longitude: a.longitude + (b.longitude - a.longitude) * t)
    }
}

/// Draws the recorded track above the chart.
///
/// With no time selected, the whole track is bright. With a time selected (timeline on),
/// the part paddled by then is bright, the rest faded, and a marker shows where you were.
/// The line thickens as you zoom in; from zoom 15 each recorded point shows as a dot.
enum TrackLayers {
    private static func byZoom(_ stops: [Double: Double]) -> NSExpression {
        let dict = Dictionary(uniqueKeysWithValues: stops.map { (NSNumber(value: $0.key), NSNumber(value: $0.value)) })
        // Built directly: iOS now refuses this function inside NSExpression(format:).
        return NSExpression(forMLNInterpolating: .zoomLevelVariable, curveType: .linear,
                            parameters: nil, stops: NSExpression(forConstantValue: dict))
    }

    private static let lineWidth = byZoom([10: 2, 13: 3.5, 15: 5, 17: 7.5, 18: 9])

    static func render(_ points: [TrackPoint], upTo time: Date?, on style: MLNStyle) {
        let all = points.map(\.coordinate)
        var done = all
        var marker: CLLocationCoordinate2D?
        if let time {
            done = points.filter { $0.time <= time }.map(\.coordinate)
            marker = points.position(at: time)
            if let marker, let last = points.last, time < last.time { done.append(marker) }
        }

        // Full track, faded, only when part of it is in the future of the selected time.
        setLine("track-all", coordinates: time == nil ? [] : all, opacity: 0.35, on: style)
        setLine("track-done", coordinates: done, opacity: 1, on: style)
        setDots(time == nil ? all : done, on: style)
        setMarker(marker, on: style)
    }

    private static func polyline(_ coords: [CLLocationCoordinate2D]) -> MLNShape? {
        guard coords.count > 1 else { return nil }
        return coords.withUnsafeBufferPointer {
            MLNPolylineFeature(coordinates: $0.baseAddress!, count: UInt($0.count))
        }
    }

    private static func setLine(_ id: String, coordinates: [CLLocationCoordinate2D], opacity: Double, on style: MLNStyle) {
        let shape = polyline(coordinates)
        if let source = style.source(withIdentifier: id) as? MLNShapeSource {
            source.shape = shape
            return
        }
        let source = MLNShapeSource(identifier: id, shape: shape, options: nil)
        style.addSource(source)
        let layer = MLNLineStyleLayer(identifier: "\(id)-line", source: source)
        layer.lineColor = NSExpression(forConstantValue: RouteColors.track)
        layer.lineOpacity = NSExpression(forConstantValue: opacity)
        layer.lineWidth = lineWidth
        layer.lineJoin = NSExpression(forConstantValue: "round")
        layer.lineCap = NSExpression(forConstantValue: "round")
        style.addLayer(layer)
    }

    private static func setDots(_ coords: [CLLocationCoordinate2D], on style: MLNStyle) {
        let features: [MLNPointFeature] = coords.map {
            let point = MLNPointFeature()
            point.coordinate = $0
            return point
        }
        let shape = MLNShapeCollectionFeature(shapes: features)
        if let source = style.source(withIdentifier: "track-points") as? MLNShapeSource {
            source.shape = shape
            return
        }
        let source = MLNShapeSource(identifier: "track-points", shape: shape, options: nil)
        style.addSource(source)
        let dots = MLNCircleStyleLayer(identifier: "track-points-dots", source: source)
        dots.minimumZoomLevel = 15
        dots.circleRadius = byZoom([15: 2.5, 18: 5])
        dots.circleColor = NSExpression(forConstantValue: RouteColors.track)
        dots.circleStrokeColor = NSExpression(forConstantValue: UIColor.white)
        dots.circleStrokeWidth = NSExpression(forConstantValue: 1)
        style.addLayer(dots)
    }

    private static func setMarker(_ coordinate: CLLocationCoordinate2D?, on style: MLNStyle) {
        var shape: MLNPointFeature?
        if let coordinate {
            shape = MLNPointFeature()
            shape?.coordinate = coordinate
        }
        if let source = style.source(withIdentifier: "track-marker") as? MLNShapeSource {
            source.shape = shape
            return
        }
        let source = MLNShapeSource(identifier: "track-marker", shape: shape, options: nil)
        style.addSource(source)
        let dot = MLNCircleStyleLayer(identifier: "track-marker-dot", source: source)
        dot.circleRadius = NSExpression(forConstantValue: 8)
        dot.circleColor = NSExpression(forConstantValue: UIColor.white)
        dot.circleStrokeColor = NSExpression(forConstantValue: RouteColors.track)
        dot.circleStrokeWidth = NSExpression(forConstantValue: 3.5)
        style.addLayer(dot)
    }
}
