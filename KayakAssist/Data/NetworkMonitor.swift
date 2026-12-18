import Foundation
import Network
import Observation

/// Whether we have a connection, and whether it's Wi-Fi (not cellular or Low Data Mode).
/// Chart downloads and updates run only on Wi-Fi; the chart caps zoom when offline.
@Observable
final class NetworkMonitor {
    private(set) var isOnline = true
    private(set) var isWiFi = false

    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isOnline = path.status == .satisfied
                self?.isWiFi = path.status == .satisfied && !path.isExpensive && !path.isConstrained
            }
        }
        monitor.start(queue: DispatchQueue(label: "KayakAssist.network"))
    }

    deinit { monitor.cancel() }
}
