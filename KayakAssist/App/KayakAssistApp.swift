import SwiftUI
import MapLibre

@main
struct KayakAssistApp: App {
    @State private var timeCursor = TimeCursor()
    @State private var location = LocationService()

    init() {
        // Route NOAA chart requests through the zoom-fixing protocol before any map loads.
        let config = URLSessionConfiguration.default
        config.protocolClasses = [NOAATileURLProtocol.self] + (config.protocolClasses ?? [])
        MLNNetworkConfiguration.sharedManager.sessionConfiguration = config
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                MapHomeView()
                    .tabItem { Label("Map", systemImage: "map") }
                Text("Forecast")
                    .tabItem { Label("Forecast", systemImage: "wind") }
                Text("Tides")
                    .tabItem { Label("Tides", systemImage: "water.waves") }
                Text("Plan")
                    .tabItem { Label("Plan", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                ChartsView()
                    .tabItem { Label("Charts", systemImage: "square.stack.3d.up") }
            }
            .environment(timeCursor)
            .environment(location)
            .onAppear { location.start() }
        }
    }
}
