import SwiftUI
import UIKit

/// Vertical metallic 3D console fader controlling dB gain from -40 dB to +10 dB.
struct ProFaderView: View {
    @Binding var valueDB: Float
    let minDB: Float = -40.0
    let maxDB: Float = 10.0

    @State private var lastDetentZero = false
    private let knobHeight: CGFloat = 54
    private let knobWidth: CGFloat = 38

    var body: some View {
        GeometryReader { geo in
            let usableHeight = max(1, geo.size.height - knobHeight)
            let normalized = CGFloat((valueDB - minDB) / (maxDB - minDB))
            let knobCenterY = (1.0 - normalized) * usableHeight + (knobHeight / 2)

            ZStack {
                // Recessed fader rail track
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.black.opacity(0.95), Color(red: 0.08, green: 0.10, blue: 0.15)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
                    .frame(width: 7, height: max(20, geo.size.height - 22))

                // Subtle 0 dB tick line behind the track
                let zeroNorm = CGFloat((0.0 - minDB) / (maxDB - minDB))
                let zeroY = (1.0 - zeroNorm) * usableHeight + (knobHeight / 2)
                Rectangle()
                    .fill(Color(red: 0.25, green: 0.62, blue: 1.0).opacity(0.55))
                    .frame(width: 24, height: 1.5)
                    .position(x: geo.size.width / 2, y: zeroY)

                // Sculptural metallic 3D fader knob
                faderKnob
                    .position(x: geo.size.width / 2, y: knobCenterY)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let clampedY = max(knobHeight / 2, min(geo.size.height - knobHeight / 2, gesture.location.y))
                        let progress = 1.0 - ((clampedY - knobHeight / 2) / usableHeight)
                        var newDB = minDB + Float(progress) * (maxDB - minDB)

                        // Gentle magnetic snap near 0 dB for pro feel
                        if abs(newDB) < 0.7 {
                            newDB = 0.0
                            if !lastDetentZero {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                lastDetentZero = true
                            }
                        } else {
                            lastDetentZero = false
                        }
                        valueDB = round(newDB)
                    }
            )
            .onTapGesture(count: 2) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                valueDB = 0.0
            }
        }
        .frame(width: 48)
    }

    private var faderKnob: some View {
        ZStack {
            // Outer dark metallic housing
            RoundedRectangle(cornerRadius: 7)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.85, green: 0.89, blue: 0.96),
                            Color(red: 0.36, green: 0.42, blue: 0.54),
                            Color(red: 0.62, green: 0.68, blue: 0.80),
                            Color(red: 0.88, green: 0.92, blue: 0.98),
                            Color(red: 0.26, green: 0.31, blue: 0.42)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: knobWidth, height: knobHeight)
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(Color.white.opacity(0.45), lineWidth: 0.8)
                )
                .shadow(color: Color.black.opacity(0.85), radius: 8, x: 0, y: 6)

            // Concave top & bottom bevel shadows
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.black.opacity(0.35), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 16)

                Spacer()

                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.42)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 16)
            }
            .frame(width: knobWidth - 4, height: knobHeight - 4)
            .clipShape(RoundedRectangle(cornerRadius: 5))

            // Center precision indicator groove
            Rectangle()
                .fill(Color(red: 0.08, green: 0.11, blue: 0.18))
                .frame(width: knobWidth - 6, height: 2.5)
                .overlay(
                    Rectangle()
                        .fill(Color.white.opacity(0.35))
                        .frame(height: 0.8)
                        .offset(y: 1.5)
                )
        }
    }
}
