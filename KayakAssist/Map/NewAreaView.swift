import SwiftUI
import MapLibre

/// Pick a new chart area to download: pan and zoom until the frame covers it.
/// Shows the tile count and estimated size before anything downloads.
struct NewAreaView: View {
    @Environment(ChartAreaStore.self) private var store
    @Environment(NetworkMonitor.self) private var network
    @Environment(\.dismiss) private var dismiss

    @State private var controller = MapController()
    @State private var name = ""
    @State private var bounds: MLNCoordinateBounds?
    @State private var mapStyle = MapStyle.saved

    private static let maxTiles = 40_000

    private var tiles: Int { bounds.map(ChartAreaStore.tileCount(for:)) ?? 0 }
    private var estimatedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(tiles * mapStyle.estimatedBytesPerTile),
                                  countStyle: .file)
    }
    private var tooBig: Bool { tiles > Self.maxTiles }
    private var canDownload: Bool {
        bounds != nil && !tooBig && network.isOnline && !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ChartMapView(controller: controller, mapStyle: mapStyle, online: network.isOnline, showsUserLocation: false,
                             onRegionChange: { newBounds, _ in bounds = newBounds },
                             zoom: 10.5)
                    .overlay {
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                            .padding(2)
                            .allowsHitTesting(false)
                    }

                VStack(alignment: .leading, spacing: 10) {
                    Picker("Map", selection: $mapStyle) {
                        ForEach(MapStyle.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text("Everything inside the frame downloads, at every zoom from 8 to 16. Download each map style you want offline.")
                        .font(.footnote).foregroundStyle(.secondary)
                    TextField("Area name, e.g. Penobscot Bay", text: $name)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Text("\(tiles.formatted()) tiles · about \(estimatedSize)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                    }
                    if tooBig {
                        Text("Too large. Zoom in to a smaller area.").font(.footnote).foregroundStyle(.red)
                    } else if !network.isOnline {
                        Text("No connection. Connect to download.").font(.footnote).foregroundStyle(.red)
                    } else if !network.isWiFi {
                        Text("Not on Wi-Fi. This will use cellular data.").font(.footnote).foregroundStyle(.orange)
                    }
                }
                .padding()
                .background(.bar)
            }
            .navigationTitle("New offline area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Download") {
                        if let bounds { store.add(name: name.trimmingCharacters(in: .whitespaces), bounds: bounds, mapStyle: mapStyle) }
                        dismiss()
                    }
                    .disabled(!canDownload)
                }
            }
        }
    }
}
