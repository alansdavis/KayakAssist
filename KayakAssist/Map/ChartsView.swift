import SwiftUI

/// Chart manager: downloaded areas, their progress and age, updates, and new areas.
struct ChartsView: View {
    @Environment(ChartAreaStore.self) private var store
    @Environment(NetworkMonitor.self) private var network
    @State private var showNewArea = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                if store.areas.isEmpty {
                    Section {
                        Text("No charts saved yet. Add an area to use the chart with no signal.")
                            .foregroundStyle(.secondary)
                        Button("Add an area") { showNewArea = true }
                    }
                } else {
                    Section("On this phone") {
                        ForEach(store.areas) { area in
                            AreaRow(area: area) { store.update(area) }
                                .swipeActions {
                                    Button("Delete", role: .destructive) { store.delete(area) }
                                }
                        }
                    }
                }

                Section {
                    Toggle("Update weekly on Wi-Fi", isOn: $store.autoUpdateOnWiFi)
                } footer: {
                    Text("NOAA updates its charts weekly. Unfinished downloads also carry on automatically on Wi-Fi.")
                }

                if let error = store.lastError {
                    Section { Text(error).font(.footnote).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Offline maps")
            .toolbar {
                Button { showNewArea = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("New chart area")
            }
            .sheet(isPresented: $showNewArea) { NewAreaView() }
        }
    }
}

private struct AreaRow: View {
    let area: ChartAreaStore.Area
    let onUpdate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(area.info.name, systemImage: area.info.style.symbol).font(.headline)
                Spacer()
                if area.needsUpdate {
                    Button("Update", action: onUpdate)
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.bordered)
                        .tint(.orange)
                }
            }
            if area.isComplete {
                HStack(spacing: 4) {
                    Text(area.info.style.title + " ·")
                    Text(ByteCountFormatter.string(fromByteCount: Int64(area.bytes), countStyle: .file))
                    if let updated = area.info.updated {
                        Text("· updated")
                        Text(updated, format: .relative(presentation: .named))
                    }
                }
                .font(.footnote).foregroundStyle(.secondary)
            } else {
                ProgressView(value: area.fraction)
                Text(area.isDownloading
                     ? "\(area.completed.formatted()) of \(area.expected.formatted()) tiles"
                     : "Paused. Continues on Wi-Fi.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
