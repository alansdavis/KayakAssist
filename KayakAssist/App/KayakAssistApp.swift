import SwiftUI

@main
struct KayakAssistApp: App {
    @State private var timeCursor = TimeCursor()
    @State private var location = LocationService()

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
