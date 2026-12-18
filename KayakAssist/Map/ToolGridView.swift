import SwiftUI

/// Home-screen-style grid opened by a long press on the map.
/// Each tile turns a map element on or off; lit tiles are on.
struct ToolGridView: View {
    @Bindable var settings: MapSettings
    var onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 18), count: 4)

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityLabel("Close tools")
                .accessibilityAddTraits(.isButton)

            VStack(spacing: 24) {
                Text("Map tools").font(.title2.bold())

                LazyVGrid(columns: columns, spacing: 22) {
                    tile("Timeline", symbol: "clock", isOn: settings.showTimeline) {
                        settings.showTimeline.toggle()
                    }
                    tile("Zoom", symbol: "plus.magnifyingglass", isOn: settings.showZoomButtons) {
                        settings.showZoomButtons.toggle()
                    }
                    ForEach(Overlay.allCases) { overlay in
                        tile(overlay.title, symbol: overlay.symbol, isOn: settings.overlays.contains(overlay)) {
                            settings.toggle(overlay)
                        }
                    }
                }
                .padding(.horizontal, 24)

                Button("Done", action: onClose)
                    .font(.headline)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .scaleEffect(appeared || reduceMotion ? 1 : 0.85)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.75)) { appeared = true }
        }
    }

    private func tile(_ title: String, symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 26, weight: .semibold))
                    .frame(width: 64, height: 64)
                    .foregroundStyle(isOn ? Color.white : Color.primary)
                    .background(isOn ? Color.accentColor : Color(.secondarySystemBackground),
                                in: .rect(cornerRadius: 16))
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}
