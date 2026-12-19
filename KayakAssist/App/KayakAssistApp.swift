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
    @State private var fields = FieldStore()
    @State private var tab = AppTab.map
    @State private var showSOS = false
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
            TabView(selection: Binding(
                get: { tab },
                set: { picked in
                    // The SOS tab opens the emergency screen over whatever you were looking at.
                    if picked == .sos { showSOS = true } else { tab = picked }
                }
            )) {
                MapHomeView()
                    .tabItem { Label("Map", systemImage: "map") }.tag(AppTab.map)
                ForecastView()
                    .tabItem { Label("Forecast", systemImage: "wind") }.tag(AppTab.forecast)
                TidesView()
                    .tabItem { Label("Tides", systemImage: "water.waves") }.tag(AppTab.tides)
                PlanView()
                    .tabItem { Label("Plan", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }.tag(AppTab.plan)
                Color.clear
                    .tabItem { Label("SOS", systemImage: "sos.circle.fill") }.tag(AppTab.sos)
            }
            .fullScreenCover(isPresented: $showSOS) { EmergencyView() }
            .environment(timeCursor)
            .environment(location)
            .environment(tracker)
            .environment(routes)
            .environment(tides)
            .environment(weather)
            .environment(fields)
            .environment(network)
            .environment(charts)
            .onAppear { location.start() }
            .task {
                if network.isOnline {
                    await fields.syncIfNeeded()
                    await weather.syncIfNeeded()
                    await tides.syncIfNeeded()
                }
            }
            .onChange(of: network.isWiFi) { _, onWiFi in
                if onWiFi {
                    charts.maintain()
                    Task {
                        await fields.syncIfNeeded()
                        await weather.syncIfNeeded()
                        await tides.syncIfNeeded()
                    }
                }
            }
        }
    }
}

enum AppTab: Hashable { case map, forecast, tides, plan, sos }
