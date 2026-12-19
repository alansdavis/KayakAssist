import Foundation
import MapLibre
import UIKit

/// The base map under everything else.
enum MapStyle: String, CaseIterable, Identifiable {
    /// NOAA Chart Display Service: official ENC data drawn with paper-chart symbols.
    case chart
    /// USGS The National Map topo: contours, trails, roads, names, shaded relief. Public domain.
    case topo
    /// USGS topo lines and labels over aerial photos.
    case aerial

    var id: String { rawValue }

    /// The base map chosen in the map tools (remembered between launches).
    static var saved: MapStyle {
        get { MapStyle(rawValue: UserDefaults.standard.string(forKey: "mapStyle") ?? "") ?? .chart }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "mapStyle") }
    }

    var title: String {
        switch self {
        case .chart: "NOAA chart"
        case .topo: "USGS topo"
        case .aerial: "Topo + aerial"
        }
    }

    var symbol: String {
        switch self {
        case .chart: "map"
        case .topo: "mountain.2"
        case .aerial: "photo"
        }
    }

    var hint: String {
        switch self {
        case .chart: "Official NOAA nautical chart: depths, buoys, hazards."
        case .topo: "Land detail: contours, trails, roads and place names."
        case .aerial: "Aerial photos with topo lines and labels on top."
        }
    }

    /// Tile address MapLibre asks for.
    var tileURL: String {
        switch self {
        // Rewritten to NOAA's real tile address by NOAATileURLProtocol (zoom offset of 2).
        case .chart: "https://gis.charttools.noaa.gov/kayakassist-z/{z}/{y}/{x}"
        case .topo: "https://basemap.nationalmap.gov/arcgis/rest/services/USGSTopo/MapServer/tile/{z}/{y}/{x}"
        case .aerial: "https://basemap.nationalmap.gov/arcgis/rest/services/USGSImageryTopo/MapServer/tile/{z}/{y}/{x}"
        }
    }

    /// Deepest zoom the service draws; closer than this enlarges those tiles.
    var maxZoom: Double {
        switch self {
        case .chart: 18
        case .topo, .aerial: 16
        }
    }

    var attribution: String {
        switch self {
        case .chart: "NOAA Office of Coast Survey"
        case .topo, .aerial: "USGS The National Map"
        }
    }

    /// Colour shown before tiles arrive or where there are none.
    var background: String {
        switch self {
        case .chart: "#dcebf2"
        case .topo: "#f2f0e8"
        case .aerial: "#3b4a3f"
        }
    }

    /// Rough average size of one tile, for download estimates only.
    var estimatedBytesPerTile: Int {
        switch self {
        case .chart: 18_000
        case .topo: 22_000
        case .aerial: 35_000
        }
    }
}

/// Map style files and the base map layer.
enum ChartStyle {
    static func json(for map: MapStyle) -> String {
        """
        {
          "version": 8,
          "name": "\(map.title)",
          "sources": {
            "noaa": {
              "type": "raster",
              "tiles": ["\(map.tileURL)"],
              "tileSize": 256,
              "minzoom": 2,
              "maxzoom": \(Int(map.maxZoom)),
              "attribution": "\(map.attribution)"
            }
          },
          "layers": [
            { "id": "background", "type": "background", "paint": { "background-color": "\(map.background)" } },
            { "id": "noaa-chart", "type": "raster", "source": "noaa" }
          ]
        }
        """
    }

    /// Each base map is written to its own local file, so the map and offline downloads
    /// can refer to it without a network connection, and a downloaded area keeps the
    /// base map it was downloaded for. (The NOAA file keeps its original name so
    /// areas downloaded before map styles existed still work.)
    static func localURL(for map: MapStyle = .chart) throws -> URL {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: true)
        let name = map == .chart ? "noaa-chart-style.json" : "\(map.rawValue)-style.json"
        let url = dir.appendingPathComponent(name)
        let data = Data(json(for: map).utf8)
        if (try? Data(contentsOf: url)) != data {
            try data.write(to: url, options: .atomic)
        }
        return url
    }

    /// Replaces the base map source so tiles are drawn at the size that gives the
    /// chosen detail. The layer keeps the id "noaa-chart" (other layers stack above it)
    /// and goes right above the background.
    /// Offline, `maxZoom` is capped at the downloaded zoom so closer views enlarge
    /// those tiles instead of showing blank squares.
    static func apply(_ map: MapStyle, detail: ChartDetail, maxZoom: Double, to style: MLNStyle) {
        if let layer = style.layer(withIdentifier: "noaa-chart") { style.removeLayer(layer) }
        if let old = style.source(withIdentifier: "noaa") { style.removeSource(old) }
        let source = MLNRasterTileSource(
            identifier: "noaa",
            tileURLTemplates: [map.tileURL],
            options: [
                .tileSize: NSNumber(value: detail.tileSize),
                .minimumZoomLevel: NSNumber(value: 2),
                .maximumZoomLevel: NSNumber(value: maxZoom),
                .attributionInfos: [MLNAttributionInfo(title: NSAttributedString(string: map.attribution), url: nil)],
            ]
        )
        style.addSource(source)
        let layer = MLNRasterStyleLayer(identifier: "noaa-chart", source: source)
        if let background = style.layer(withIdentifier: "background") as? MLNBackgroundStyleLayer {
            background.backgroundColor = NSExpression(forConstantValue: UIColor(hex: map.background))
            style.insertLayer(layer, above: background)
        } else {
            style.addLayer(layer)
        }
    }
}

private extension UIColor {
    convenience init(hex: String) {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
        self.init(red: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
                  blue: CGFloat(v & 0xff) / 255, alpha: 1)
    }
}
