import AppKit
import SwiftUI

struct OnboardingPetPreview: View {
    let petImage: NSImage?
    let scale: Double

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.tint.opacity(0.055))

            Capsule()
                .fill(.regularMaterial)
                .overlay {
                    Capsule()
                        .stroke(.primary.opacity(0.1), lineWidth: 0.5)
                }
                .frame(height: 28)
                .padding(.horizontal, 13)
                .padding(.bottom, 10)

            pet
                .frame(width: 72, height: 78, alignment: .bottom)
                .scaleEffect(CGFloat(scale), anchor: .bottom)
                .offset(y: -16)
                .zIndex(2)
        }
        .frame(width: 110, height: 116)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Selected Dock pet")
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
                .padding(12)
        }
    }
}
