import AppKit
import CodexDockPetCore
import SwiftUI

@MainActor
final class DockOverlayPresentation: ObservableObject {
    @Published var petImage: NSImage?
    @Published var petHeight: CGFloat = 120
    @Published var hoverScale: CGFloat = 0.6
    @Published var notification: DockStatusNotification?
}

struct DockStatusNotification: Equatable {
    let kind: String
    let symbol: String
    let title: String
    let subtitle: String
    let tint: Color
}

struct DockHoverPetView: View {
    @ObservedObject var presentation: DockOverlayPresentation
    let openCodex: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let image = presentation.petImage {
                Button(action: openCodex) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(height: presentation.petHeight)
                        .scaleEffect(presentation.hoverScale, anchor: .bottom)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open Codex")
                .accessibilityLabel("Open Codex")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: presentation.hoverScale)
    }
}

struct DockNotificationView: View {
    @ObservedObject var presentation: DockOverlayPresentation
    let openCodex: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let notification = presentation.notification {
                Button(action: openCodex) { glassStatus(notification) }
                    .id(notification.kind)
                    .buttonStyle(.plain)
                    .help("Open Codex")
                    .accessibilityLabel("\(notification.title). \(notification.subtitle). Open Codex")
                    .transition(
                        .move(edge: .bottom)
                            .combined(with: .scale(scale: 0.92, anchor: .bottom))
                            .combined(with: .opacity)
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: presentation.notification)
    }

    @ViewBuilder
    private func glassStatus(_ notification: DockStatusNotification) -> some View {
        let content = HStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(notification.tint.opacity(0.12))
                    .frame(width: 32, height: 32)
                Image(systemName: notification.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(notification.tint)
                    .symbolRenderingMode(.hierarchical)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(notification.title)
                    .font(.system(size: 13, weight: .semibold, design: .default))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(notification.subtitle)
                    .font(.system(size: 11, weight: .regular, design: .default))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Image(systemName: "arrow.up.forward.app.fill")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(width: 332)

        if #available(macOS 26.0, *) {
            content
                .glassEffect(
                    .clear.tint(notification.tint.opacity(0.08)).interactive(),
                    in: .rect(cornerRadius: 18)
                )
                .glassEffectTransition(.materialize)
                .shadow(color: .black.opacity(0.11), radius: 8, y: 3)
        } else {
            content
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(notification.tint.opacity(0.045))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(.primary.opacity(0.08), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.11), radius: 8, y: 3)
        }
    }
}
