import SwiftUI

/// Home screen: NOAA chart at your position, overlay toggles, time scrubber.
/// The chart view (MapLibre + local NOAA MBTiles) is wired up in the next step.
struct MapHomeView: View {
    @Environment(TimeCursor.self) private var time
    @State private var enabled: Set<Overlay> = [.wind, .current, .tide, .route, .course]
    @State private var showLayers = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(white: 0.97).ignoresSafeArea() // placeholder for the chart

            VStack(spacing: 8) {
                HStack {
                    Button { time.step(hours: -1) } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(.bordered)
                    Spacer()
                    Text(time.selected, format: .dateTime.weekday().hour())
                        .font(.title3.bold())
                    Spacer()
                    Button { time.step(hours: 1) } label: { Image(systemName: "chevron.right") }
                        .buttonStyle(.bordered)
                }
                Button("Jump to now") { time.jumpToNow() }
                    .font(.footnote)
            }
            .padding()
            .background(.regularMaterial, in: .rect(cornerRadius: 18))
            .padding(.horizontal, 8)
        }
        .overlay(alignment: .topTrailing) {
            Button { showLayers.toggle() } label: {
                Image(systemName: "square.3.layers.3d")
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Layers")
            .padding()
            .popover(isPresented: $showLayers) {
                List(Overlay.allCases) { overlay in
                    Toggle(overlay.title, isOn: Binding(
                        get: { enabled.contains(overlay) },
                        set: { on in
                            if on { enabled.insert(overlay) } else { enabled.remove(overlay) }
                        }
                    ))
                }
                .presentationCompactAdaptation(.popover)
                .frame(minWidth: 220, minHeight: 280)
            }
        }
    }
}
