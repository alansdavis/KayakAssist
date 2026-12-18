import SwiftUI
import MapLibre

@main
struct KayakAssistApp: App {
    @State private var timeCursor = TimeCursor()
    @State private var location = LocationService()
    @State private var tracker = TrackService()
    @State private var routes = RouteStore()
    @State private var tides = TideStore()
    @State private var weather = WeatherStore()
    @State private var network: NetworkMonitor
    @State private var charts: ChartAreaStore

    init() {
        // Route NOAA chart requests through the zoom-fixing protocol before any map
        // or offline download starts.
        let config = URLSessionConfiguration.default
        config.protocolClasses = [NOAATileURLProtocol.self] + (config.protocolClasses ?? [])
        MLNNetworkConfiguration.sharedManager.sessionConfiguration = config

        let network = NetworkMonitor()
        _network = State(initialValue: network)
        _charts = State(initialValue: ChartAreaStore(network: network))
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                MapHomeView()
                    .tabItem { Label("Map", systemImage: "map") }
                ForecastView()
                    .tabItem { Label("Forecast", systemImage: "wind") }
                TidesView()
                    .tabItem { Label("Tides", systemImage: "water.waves") }
                PlanView()
                    .tabItem { Label("Plan", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                ChartsView()
                    .tabItem { Label("Charts", systemImage: "square.stack.3d.up") }
            }
            .environment(timeCursor)
            .environment(location)
            .environment(tracker)
            .environment(routes)
            .environment(tides)
            .environment(weather)
            .environment(network)
            .environment(charts)
            .onAppear { location.start() }
            .task {
                if network.isOnline {
                    await weather.syncIfNeeded()
                    await tides.syncIfNeeded()
                }
            }
            .onChange(of: network.isWiFi) { _, onWiFi in
                if onWiFi {
                    charts.maintain()
                    Task {
                        await weather.syncIfNeeded()
                        await tides.syncIfNeeded()
                    }
                }
            }
        }
    }
}
