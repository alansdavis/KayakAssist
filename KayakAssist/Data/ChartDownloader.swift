import Foundation
import CoreLocation
import MapLibre
import Observation

/// Downloads NOAA chart tiles for an area into MapLibre's offline store,
/// so the chart works with no signal.
@Observable
final class ChartDownloader {
    struct Area {
        let name: String
        let southWest: CLLocationCoordinate2D
        let northEast: CLLocationCoordinate2D
        let minZoom: Double
        let maxZoom: Double
    }

    /// Port Clyde to Pemaquid, Muscongus Bay and the inner islands.
    static let midcoast = Area(
        name: "Midcoast: Muscongus Bay",
        southWest: CLLocationCoordinate2D(latitude: 43.80, longitude: -69.60),
        northEast: CLLocationCoordinate2D(latitude: 44.10, longitude: -69.15),
        minZoom: 8, maxZoom: 16 // 16 so "More detail" works offline at zoom 15
    )

    private(set) var completed: UInt64 = 0
    private(set) var expected: UInt64 = 0
    private(set) var isDownloading = false
    private(set) var error: String?

    var fraction: Double { expected == 0 ? 0 : Double(completed) / Double(expected) }

    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .MLNOfflinePackProgressChanged, object: nil, queue: .main
        ) { [weak self] note in
            guard let pack = note.object as? MLNOfflinePack else { return }
            self?.update(from: pack)
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func download(_ area: Area = ChartDownloader.midcoast) {
        guard !isDownloading else { return }
        do {
            let region = MLNTilePyramidOfflineRegion(
                styleURL: try ChartStyle.localURL(),
                bounds: MLNCoordinateBounds(sw: area.southWest, ne: area.northEast),
                fromZoomLevel: area.minZoom,
                toZoomLevel: area.maxZoom
            )
            let context = Data(area.name.utf8)
            isDownloading = true
            error = nil
            MLNOfflineStorage.shared.addPack(for: region, withContext: context) { [weak self] pack, err in
                DispatchQueue.main.async {
                    if let err {
                        self?.error = err.localizedDescription
                        self?.isDownloading = false
                    } else {
                        pack?.resume()
                    }
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func update(from pack: MLNOfflinePack) {
        completed = pack.progress.countOfResourcesCompleted
        expected = pack.progress.countOfResourcesExpected
        if pack.state == .complete { isDownloading = false }
    }
}
