import Foundation

/// NOAA's chart tile cache numbers its levels two lower than standard web-map
/// zoom (its level 0 is standard zoom 2), while rows and columns follow the
/// standard grid. MapLibre can't subtract in a tile URL, so the style asks for
///   https://gis.charttools.noaa.gov/kayakassist-z/{z}/{y}/{x}
/// and this rewrites each request to NOAA's real `tile/{z-2}/{y}/{x}` address.
/// Offline downloads go through the same path, so they store the right tiles.
final class NOAATileURLProtocol: URLProtocol {
    static let host = "gis.charttools.noaa.gov"
    static let marker = "kayakassist-z"
    static let tileBase =
        "https://gis.charttools.noaa.gov/arcgis/rest/services/MarineChart_Services/NOAACharts/MapServer/tile"

    private var forwardTask: URLSessionDataTask?

    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url else { return false }
        return url.host == host && url.pathComponents.dropFirst().first == marker
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    static func realURL(for url: URL) -> URL? {
        // pathComponents: ["/", "kayakassist-z", z, y, x]
        let parts = url.pathComponents
        guard parts.count == 5, let z = Int(parts[2]), z >= 2,
              let y = Int(parts[3]), let x = Int(parts[4]) else { return nil }
        return URL(string: "\(tileBase)/\(z - 2)/\(y)/\(x)")
    }

    /// A gentle session for NOAA: at most two requests at a time, and an honest
    /// User-Agent, so bulk offline downloads don't get refused.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpMaximumConnectionsPerHost = 2
        config.httpAdditionalHeaders = ["User-Agent": "KayakAssist/0.1 (iOS; personal offline chart cache)"]
        config.timeoutIntervalForRequest = 30
        return URLSession(configuration: config)
    }()

    /// Status codes that mean "slow down": retried after a pause.
    private static let retryable: Set<Int> = [403, 429, 502, 503, 504]
    private static let maxAttempts = 4
    private var stopped = false

    override func startLoading() {
        guard let url = request.url, let real = Self.realURL(for: url) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        fetch(real, attempt: 1)
    }

    private func fetch(_ url: URL, attempt: Int) {
        guard !stopped else { return }
        let forwarded = URLRequest(url: url, cachePolicy: request.cachePolicy,
                                   timeoutInterval: request.timeoutInterval)
        forwardTask = Self.session.dataTask(with: forwarded) { [weak self] data, response, error in
            guard let self, !self.stopped else { return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if error == nil, Self.retryable.contains(status), attempt < Self.maxAttempts {
                // Back off 2 s, 4 s, 8 s before trying again.
                let delay = pow(2.0, Double(attempt))
                DispatchQueue.global().asyncAfter(deadline: .now() + delay) {
                    self.fetch(url, attempt: attempt + 1)
                }
                return
            }
            if let error {
                self.client?.urlProtocol(self, didFailWithError: error)
                return
            }
            if let response {
                self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            }
            if let data { self.client?.urlProtocol(self, didLoad: data) }
            self.client?.urlProtocolDidFinishLoading(self)
        }
        forwardTask?.resume()
    }

    override func stopLoading() {
        stopped = true
        forwardTask?.cancel()
    }
}
