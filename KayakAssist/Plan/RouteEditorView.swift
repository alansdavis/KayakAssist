import CoreLocation
import SwiftUI

/// Build or change a route on the chart.
/// Tap the chart to add a waypoint at the end. Tap a waypoint to select it; then tap
/// the chart to move it there, or delete it.
struct RouteEditorView: View {
    @Environment(RouteStore.self) private var store
    @Environment(NetworkMonitor.self) private var network
    @Environment(\.dismiss) private var dismiss

    @State var route: PlannedRoute
    @State private var controller = MapController()
    @State private var selected: Int?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ChartMapView(controller: controller, online: network.isOnline,
                             overlays: MapOverlays(route: route.points, selectedWaypoint: selected),
                             onMapTap: tapChart, onWaypointTap: { selected = selected == $0 ? nil : $0 },
                             center: route.points.first?.coordinate ?? ChartMapView.defaultCenter)
                    .overlay(alignment: .top) { hint }

                panel
            }
            .navigationTitle(route.name.isEmpty ? "Route" : route.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.save(route)
                        dismiss()
                    }
                    .disabled(route.waypoints.count < 2)
                }
            }
        }
    }

    private var hint: some View {
        Text(selected.map { "Waypoint \($0 + 1) selected: tap the chart to move it" }
             ?? "Tap the chart to add waypoint \(route.waypoints.count + 1)")
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.regularMaterial, in: .capsule)
            .padding(.top, 8)
    }

    private func tapChart(_ coordinate: CLLocationCoordinate2D) {
        if let selected {
            route.waypoints[selected].position = LatLon(coordinate)
            self.selected = nil
        } else {
            route.waypoints.append(Waypoint(position: LatLon(coordinate)))
        }
    }

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Route name", text: $route.name)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Text(String(format: "%.2f nm", route.totalNM)).font(.title3.bold())
                    Text("· " + Duration.seconds(route.duration).formatted(.time(pattern: .hourMinute)))
                        .font(.title3)
                    Spacer()
                    Text("finish \(route.finish.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }

                HStack {
                    DatePicker("Start", selection: $route.start)
                        .labelsHidden()
                    Spacer()
                    Stepper(String(format: "%.2f kt", route.speedKnots), value: $route.speedKnots,
                            in: 1.0...6.0, step: 0.25)
                        .fixedSize()
                }

                HStack(spacing: 8) {
                    Button("Undo last") { if !route.waypoints.isEmpty { route.waypoints.removeLast(); selected = nil } }
                        .disabled(route.waypoints.isEmpty)
                    Button("Delete selected", role: .destructive) {
                        if let selected { route.waypoints.remove(at: selected); self.selected = nil }
                    }
                    .disabled(selected == nil)
                    Spacer()
                    if route.waypoints.count > 1 {
                        ShareLink(item: store.gpxFile(for: route)) { Label("GPX", systemImage: "square.and.arrow.up") }
                    }
                }
                .buttonStyle(.bordered)
                .font(.subheadline)

                if !route.legs.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Legs").font(.headline)
                        ForEach(route.legs) { leg in
                            HStack {
                                Text("\(leg.index + 1) → \(leg.index + 2)").font(.subheadline.weight(.semibold))
                                    .frame(width: 56, alignment: .leading)
                                Text(String(format: "%.2f nm", leg.nm)).monospacedDigit()
                                Spacer()
                                Text(Nav.bearingText(leg.bearingTrue)).monospacedDigit()
                            }
                            .font(.subheadline)
                        }
                        Text("Magnetic bearings use 15° W variation for midcoast Maine.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
        }
        .frame(maxHeight: 320)
        .background(.bar)
    }
}
