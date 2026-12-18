import Foundation

/// Map style for the NOAA Chart Display Service (official ENC data drawn with
/// paper-chart symbols). Tiles are Web Mercator, 256 px PNG, zoom 0–16.
enum ChartStyle {
    /// WMTS endpoint, GoogleMapsCompatible tile matrix set (standard z/y/x Web Mercator).
    static let noaaTileURL =
        "https://gis.charttools.noaa.gov/arcgis/rest/services/MarineChart_Services/NOAACharts/MapServer/WMTS/tile/1.0.0/"
        + "MarineChart_Services_NOAACharts/default/GoogleMapsCompatible/{z}/{y}/{x}.png"

    static let json = """
    {
      "version": 8,
      "name": "NOAA Charts",
      "sources": {
        "noaa": {
          "type": "raster",
          "tiles": ["\(noaaTileURL)"],
          "tileSize": 256,
          "minzoom": 0,
          "maxzoom": 16,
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
}
