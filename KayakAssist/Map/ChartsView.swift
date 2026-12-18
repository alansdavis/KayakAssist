import SwiftUI

/// Chart manager, first version: download the midcoast charts for offline use.
struct ChartsView: View {
    @State private var downloader = ChartDownloader()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ChartDownloader.midcoast.name).font(.headline)
                        if downloader.isDownloading || downloader.completed > 0 {
                            ProgressView(value: downloader.fraction)
                            Text("\(downloader.completed) of \(downloader.expected) tiles")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if let error = downloader.error {
                            Text(error).font(.caption).foregroundStyle(.red)
                        }
                        Button(downloader.isDownloading ? "Downloading…" : "Download for offline use") {
                            downloader.download()
                        }
                        .disabled(downloader.isDownloading)
                    }
                    .padding(.vertical, 4)
                } footer: {
                    Text("Official NOAA charts from the NOAA Chart Display Service. Download on Wi-Fi.")
                }
            }
            .navigationTitle("Charts")
        }
    }
}
