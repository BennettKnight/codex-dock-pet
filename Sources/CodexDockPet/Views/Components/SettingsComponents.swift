import AppKit
import CodexDockPetCore
import SwiftUI

struct AppLogoView: View {
    var size: CGFloat = 52

    var body: some View {
        logoContent
            .aspectRatio(1, contentMode: .fit)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var logoContent: some View {
            if let image = Self.logoImage {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .fill(Color.accentColor)
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
    }

    private static let logoImage: NSImage? = {
        let candidates = [
            Bundle.main.url(forResource: "CodexDockPetIcon", withExtension: "png"),
            Bundle.main.resourceURL?.appendingPathComponent("CodexDockPetIcon.png"),
        ]
        return candidates.compactMap { $0 }.lazy.compactMap(NSImage.init(contentsOf:)).first
    }()
}

struct GlassCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    @ViewBuilder
    var body: some View {
        if #available(macOS 26.0, *) {
            content
                .padding(16)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
        } else {
            content
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(.primary.opacity(0.08), lineWidth: 0.5)
                }
        }
    }
}

struct SettingsSectionHeader: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.tint.opacity(0.12))
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.tint)
                    .symbolRenderingMode(.hierarchical)
            }
            .frame(width: 42, height: 42)

            Text(title)
                .font(.title2.weight(.semibold))
        }
    }
}

struct SettingsControlLabel: View {
    let symbol: String
    let title: String
    var detail: String? = nil
    var tint: Color = .accentColor

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.11))
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct SettingsStatusBadge: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(tint.opacity(0.11), in: Capsule())
    }
}

struct StepInstruction: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tint)
                .frame(width: 24, height: 24)
                .background(.tint.opacity(0.12), in: Circle())
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct DockHoverPreview: View {
    let petImage: NSImage?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 9) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.tint.opacity(0.055))

                Capsule()
                    .fill(.regularMaterial)
                    .overlay {
                        Capsule()
                            .stroke(.primary.opacity(0.1), lineWidth: 0.5)
                    }
                    .frame(height: 31)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 9)

                pet
                    .frame(width: 48, height: 52, alignment: .bottom)
                    .scaleEffect(isHovered ? 1.45 : 1, anchor: .bottom)
                    .offset(y: -14)
                    .shadow(color: .black.opacity(isHovered ? 0.2 : 0.1), radius: isHovered ? 8 : 3, y: 3)
                    .zIndex(2)
            }
            .frame(height: 104)
            .contentShape(Rectangle())
            .onHover { hovering in
                if reduceMotion {
                    isHovered = hovering
                } else {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        isHovered = hovering
                    }
                }
            }

            HStack(spacing: 8) {
                Label("Hover preview", systemImage: "cursorarrow")
                    .font(.caption.weight(.medium))
                Spacer()
                Text(isHovered ? "Enhanced size" : "Move the pointer over your pet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Enhanced Dock hover preview")
        .accessibilityValue(isHovered ? "Pet enlarged" : "Pet at Dock size")
    }

    @ViewBuilder
    private var pet: some View {
        if let petImage {
            Image(nsImage: petImage)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
        } else {
            Image(systemName: "pawprint.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.tint)
                .padding(8)
        }
    }
}

extension CodexDockPetCore.AnimationState {
    var settingsSymbol: String {
        switch self {
        case .idle: "moon.zzz"
        case .runningRight: "arrow.right"
        case .runningLeft: "arrow.left"
        case .waving: "hand.wave.fill"
        case .jumping: "arrow.up"
        case .failed: "exclamationmark.triangle.fill"
        case .waiting: "person.crop.circle.badge.questionmark"
        case .running: "sparkles"
        case .review: "checkmark.bubble.fill"
        }
    }
}
