import Foundation
import MapLibre

/// Map style for the NOAA Chart Display Service (official ENC data drawn with
/// paper-chart symbols). Tiles are Web Mercator, 256 px PNG, standard zoom 2–18.
enum ChartStyle {
    /// Rewritten to NOAA's real tile address by NOAATileURLProtocol (zoom offset of 2).
    static let noaaTileURL = "https://gis.charttools.noaa.gov/kayakassist-z/{z}/{y}/{x}"

    static let json = """
    {
      "version": 8,
      "name": "NOAA Charts",
      "sources": {
        "noaa": {
          "type": "raster",
          "tiles": ["\(noaaTileURL)"],
          "tileSize": 256,
          "minzoom": 2,
          "maxzoom": 18,
          "attribution": "NOAA Office of Coast Survey"
        }
      },
      "layers": [
        { "id": "background", "type": "background", "paint": { "background-color": "#dcebf2" } },
        { "id": "noaa-chart", "type": "raster", "source": "noaa" }
      ]
    }
    """

    /// The style is written to a local file so the map and offline packs can refer
    /// to it by URL without a network connection.
    static func localURL() throws -> URL {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: true)
        let url = dir.appendingPathComponent("noaa-chart-style.json")
        let data = Data(json.utf8)
        if (try? Data(contentsOf: url)) != data {
            try data.write(to: url, options: .atomic)
        }
        return url
    }

    /// Replaces the chart source so NOAA tiles are drawn at the size that gives
    /// the chosen detail. The chart layer goes right above the background.
    /// Offline, `maxZoom` is capped at the downloaded zoom so closer views enlarge
    /// those tiles instead of showing blank squares.
    static func apply(_ detail: ChartDetail, maxZoom: Double = 18, to style: MLNStyle) {
        if let layer = style.layer(withIdentifier: "noaa-chart") { style.removeLayer(layer) }
        if let old = style.source(withIdentifier: "noaa") { style.removeSource(old) }
        let source = MLNRasterTileSource(
            identifier: "noaa",
            tileURLTemplates: [noaaTileURL],
            options: [
                .tileSize: NSNumber(value: detail.tileSize),
                .minimumZoomLevel: NSNumber(value: 2),
                .maximumZoomLevel: NSNumber(value: maxZoom),
            ]
        )
        style.addSource(source)
        let layer = MLNRasterStyleLayer(identifier: "noaa-chart", source: source)
        if let background = style.layer(withIdentifier: "background") {
            style.insertLayer(layer, above: background)
        } else {
            style.addLayer(layer)
        }
    }
}
