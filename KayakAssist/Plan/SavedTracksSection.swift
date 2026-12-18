import SwiftUI

/// Saved tracks, newest first: share as GPX or swipe to delete.
struct SavedTracksSection: View {
    @Environment(TrackService.self) private var tracker

    var body: some View {
        Section {
            if tracker.savedTracks.isEmpty {
                Text("No saved tracks yet. Stop a track and tap Save… in the map's long-press tools.")
                    .foregroundStyle(.secondary)
            }
            ForEach(tracker.savedTracks) { track in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.name).font(.headline)
                        Text(String(format: "%.2f nm · ", track.distanceNM)
                             + track.startedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let file = tracker.gpxFile(for: track) {
                        ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel("Share \(track.name) as GPX")
                    }
                }
                .swipeActions {
                    Button("Delete", role: .destructive) { tracker.deleteSaved(track) }
                }
            }
        } header: {
            Text("Saved tracks")
        }
    }
}
