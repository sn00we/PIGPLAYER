import SwiftUI
import UIKit

/// Professional 0% – 100% (max 0 dB) Master Volume Deck with animated LED segment bar,
/// rolling numeric percentage readout, instant 0ms MUTE button, and one-tap 100% (0 dB) button.
struct ProFaderView: View {
    @Binding var volumePercent: Float
    let volumeDB: Float
    let isMuted: Bool
    let onToggleMute: () -> Void

    private let thumbWidth: CGFloat = 28
    private let ledSegments = 20
    @State private var lastMilestone: Int = -1

    private var displayedPercent: Int {
        isMuted ? 0 : Int(round(volumePercent))
    }

    private var dbText: String {
        if isMuted || volumePercent <= 0.5 {
            return "-∞ dB"
        }
        let roundedDB = Int(round(volumeDB))
        return roundedDB >= 0 ? "0 dB" : "\(roundedDB) dB"
    }

    var body: some View {
        VStack(spacing: 10) {
            // Header: VOLUME label + clean dB badge + animated 0%...100% readout
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(isMuted ? PigTheme.clipRed : PigTheme.fireOrange)
                        .frame(width: 7, height: 7)
                        .shadow(color: (isMuted ? PigTheme.clipRed : PigTheme.fireOrange).opacity(0.85), radius: 4)
                    Text("VOLUME")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .tracking(1.2)
                        .foregroundColor(PigTheme.textSecondary)

                    Text(dbText)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(PigTheme.textMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(Color.black.opacity(0.4))
                        )
                }

                Spacer()

                if isMuted {
                    Text("SILENCIADO")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundColor(PigTheme.clipRed)
                        .transaction { $0.animation = nil }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text("\(displayedPercent)")
                            .font(.system(size: 22, weight: .black, design: .rounded))
                            .foregroundStyle(displayedPercent >= 95 ? AnyShapeStyle(PigTheme.fireGradient) : AnyShapeStyle(Color.white))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .animation(.easeOut(duration: 0.12), value: displayedPercent)
                        Text("%")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(PigTheme.amberGlow)
                    }
                }
            }

            // Animated Micro-LED Volume Meter Strip (0% -> 100%)
            volumeLEDIndicatorStrip

            // Control Row: Instant MUTE | Smooth Horizontal Volume Slider | 100% (0 dB) Button
            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    var tx = Transaction()
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        onToggleMute()
                    }
                } label: {
                    Image(systemName: isMuted ? "speaker.slash.fill" : volumeSymbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(isMuted ? .white : PigTheme.textPrimary)
                        .frame(width: 40, height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(isMuted ? PigTheme.clipRed : PigTheme.bgSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(isMuted ? Color.white.opacity(0.35) : PigTheme.borderSubtle, lineWidth: 1)
                                )
                        )
                        .shadow(color: isMuted ? PigTheme.clipRed.opacity(0.45) : .clear, radius: 8)
                        .transaction { $0.animation = nil }
                }
                .buttonStyle(.plain)

                horizontalVolumeSlider
                    .frame(height: 36)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                        volumePercent = 100.0
                    }
                } label: {
                    Text("100%")
                        .font(.system(size: 10.5, weight: .black, design: .monospaced))
                        .foregroundColor(!isMuted && displayedPercent == 100 ? PigTheme.amberGlow : PigTheme.textSecondary)
                        .frame(width: 44, height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(PigTheme.bgSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(
                                            !isMuted && displayedPercent == 100
                                            ? PigTheme.fireOrange.opacity(0.6)
                                            : PigTheme.borderSubtle,
                                            lineWidth: 1
                                        )
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(PigTheme.carbonCardGradient)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(PigTheme.borderSubtle, lineWidth: 1)
                )
        )
    }

    private var volumeSymbol: String {
        if volumePercent <= 1 { return "speaker.fill" }
        if volumePercent < 40 { return "speaker.wave.1.fill" }
        if volumePercent < 75 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private var volumeLEDIndicatorStrip: some View {
        let litCount = isMuted ? 0 : Int(round((volumePercent / 100.0) * Float(ledSegments)))
        return HStack(spacing: 3) {
            ForEach(0..<ledSegments, id: \.self) { idx in
                let isLit = idx < litCount
                let ratio = Double(idx) / Double(ledSegments - 1)
                let segColor = Color.interpolate(from: PigTheme.fireOrange, to: PigTheme.warmGold, t: ratio)

                RoundedRectangle(cornerRadius: 1.5)
                    .fill(isLit ? segColor : Color.white.opacity(0.08))
                    .frame(height: isLit ? 4.5 : 3)
                    .shadow(color: isLit ? segColor.opacity(0.65) : .clear, radius: isLit ? 3 : 0)
                    .animation(.easeOut(duration: 0.10), value: litCount)
            }
        }
        .frame(height: 5)
    }

    private var horizontalVolumeSlider: some View {
        GeometryReader { geo in
            let usableW = max(1, geo.size.width - thumbWidth)
            let norm = CGFloat(volumePercent / 100.0)
            let thumbX = norm * usableW + (thumbWidth / 2)

            ZStack(alignment: .leading) {
                // Dark recessed carbon rail
                Capsule()
                    .fill(Color.black.opacity(0.75))
                    .overlay(
                        Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
                    .frame(height: 8)

                // Progressive glowing fill (0% -> 100%)
                Capsule()
                    .fill(isMuted ? AnyShapeStyle(Color.white.opacity(0.16)) : AnyShapeStyle(PigTheme.fireGradient))
                    .frame(width: max(8, thumbX), height: 8)
                    .shadow(
                        color: isMuted ? .clear : PigTheme.fireOrange.opacity(0.25 + Double(norm) * 0.45),
                        radius: 4 + norm * 6
                    )

                // Brushed dark-titanium tactile thumb
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.34, green: 0.34, blue: 0.39),
                                Color(red: 0.16, green: 0.16, blue: 0.20),
                                Color(red: 0.26, green: 0.26, blue: 0.31)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: thumbWidth, height: 30)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.white.opacity(0.28), lineWidth: 1)
                    )
                    .overlay(
                        Capsule()
                            .fill(isMuted ? PigTheme.clipRed : PigTheme.amberGlow)
                            .frame(width: 3, height: 16)
                    )
                    .shadow(color: .black.opacity(0.8), radius: 6, y: 3)
                    .position(x: thumbX, y: geo.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let clampedX = max(thumbWidth / 2, min(geo.size.width - thumbWidth / 2, gesture.location.x))
                        let pct = (clampedX - thumbWidth / 2) / usableW
                        let newVal = round(Float(pct) * 100.0)
                        let intVal = Int(newVal)
                        if (intVal == 0 || intVal == 50 || intVal == 100) && lastMilestone != intVal {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            lastMilestone = intVal
                        } else if intVal != 0 && intVal != 50 && intVal != 100 {
                            lastMilestone = -1
                        }
                        volumePercent = newVal
                    }
            )
        }
    }
}
