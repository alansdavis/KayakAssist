import SwiftUI

/// Plan tab: your routes (tap to edit, choose which shows on the map) and saved tracks.
struct PlanView: View {
    @Environment(RouteStore.self) private var routes
    @Environment(TrackService.self) private var tracker
    @State private var editing: PlannedRoute?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if routes.routes.isEmpty {
                        Text("No routes yet. Tap + and tap the chart to drop waypoints.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(routes.routes) { route in
                        Button { editing = route } label: { RouteRow(route: route, isActive: route.id == routes.activeID) }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Delete", role: .destructive) { routes.delete(route) }
                                Button("Show") { routes.activeID = route.id }.tint(.blue)
                            }
                    }
                } header: {
                    Text("Routes")
                } footer: {
                    Text("The route marked On map is drawn in blue and used for planned and predicted progress. Swipe a route to show it or delete it.")
                }

                SavedTracksSection()
            }
            .navigationTitle("Plan")
            .toolbar {
                Button { editing = PlannedRoute(name: "Route \(routes.routes.count + 1)") } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New route")
            }
            .fullScreenCover(item: $editing) { route in
                RouteEditorView(route: route)
            }
        }
    }
}

private struct RouteRow: View {
    let route: PlannedRoute
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(route.name).font(.headline)
                Spacer()
                if isActive {
                    Text("On map").font(.caption.weight(.bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color(RouteColors.planned).opacity(0.15), in: .capsule)
                        .foregroundStyle(Color(RouteColors.planned))
                }
            }
            Text(String(format: "%.1f nm · %d waypoints · ", route.totalNM, route.waypoints.count)
                 + Duration.seconds(route.duration).formatted(.time(pattern: .hourMinute))
                 + String(format: " at %.1f kt", route.speedKnots))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
    }
}
