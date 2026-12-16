import SwiftUI
import UIKit

/// Original horizontal automotive Gain/dB Deck with MUTE toggle, glowing fire-orange track,
/// tactile brushed-metal horizontal slider, one-tap 0 dB reset, and an animated overdrive
/// warning banner ("🔥🔊 CUIDADO!!") whenever gain exceeds 0 dB.
struct ProFaderView: View {
    @Binding var valueDB: Float
    let isMuted: Bool
    let onToggleMute: () -> Void

    private let minDB: Float = -40.0
    private let maxDB: Float = 15.0
    private let thumbWidth: CGFloat = 28

    @State private var snappedZero = false
    @State private var wasOverZero = false
    @State private var warningPulse = false

    private var isOverdrive: Bool {
        !isMuted && valueDB > 0.0
    }

    private var isExtremeOverdrive: Bool {
        !isMuted && valueDB >= 8.0
    }

    var body: some View {
        VStack(spacing: 10) {
            // Animated Overdrive Warning Banner (> 0 dB)
            if isOverdrive {
                HStack(spacing: 8) {
                    Text("🔥🔊")
                        .font(.system(size: 16))
                        .scaleEffect(warningPulse ? 1.18 : 0.96)

                    Text(isExtremeOverdrive ? "CUIDADO!! GANHO EXTREMO" : "CUIDADO!! ACIMA DE 0 dB")
                        .font(.system(size: 11.5, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .foregroundColor(.white)

                    Text("🔊🔥")
                        .font(.system(size: 16))
                        .scaleEffect(warningPulse ? 1.18 : 0.96)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(
                            LinearGradient(
                                colors: isExtremeOverdrive
                                    ? [PigTheme.clipRed, PigTheme.fireOrange]
                                    : [PigTheme.fireOrange, PigTheme.amberGlow.opacity(0.9)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .opacity(warningPulse ? 1.0 : 0.72)
                )
                .shadow(
                    color: (isExtremeOverdrive ? PigTheme.clipRed : PigTheme.fireOrange).opacity(warningPulse ? 0.75 : 0.25),
                    radius: warningPulse ? 12 : 4
                )
                .transition(.move(edge: .top).combined(with: .opacity))
                .onAppear {
                    withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                        warningPulse = true
                    }
                }
                .onDisappear {
                    warningPulse = false
                }
            }

            // Header: Label + Live Digital dB Readout
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(isMuted ? PigTheme.clipRed : (isOverdrive ? PigTheme.clipRed : PigTheme.fireOrange))
                        .frame(width: 7, height: 7)
                        .shadow(color: (isMuted || isOverdrive ? PigTheme.clipRed : PigTheme.fireOrange).opacity(0.85), radius: 4)
                    Text("GANHO DE SAÍDA")
                        .font(.system(size: 10.5, weight: .heavy, design: .rounded))
                        .tracking(1.1)
                        .foregroundColor(PigTheme.textSecondary)
                }

                Spacer()

                if isMuted {
                    Text("SILENCIADO")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundColor(PigTheme.clipRed)
                } else {
                    let rounded = Int(round(valueDB))
                    let sign = rounded > 0 ? "+" : ""
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(sign)\(rounded)")
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .foregroundColor(isExtremeOverdrive ? PigTheme.clipRed : (rounded > 0 ? PigTheme.warmGold : .white))
                            .monospacedDigit()
                        Text("dB")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(PigTheme.textMuted)
                    }
                }
            }

            // Control Row: MUTE button | Horizontal Tactile Slider | 0 dB Reset
            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onToggleMute()
                } label: {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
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
                }
                .buttonStyle(.plain)

                horizontalSlider
                    .frame(height: 36)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeOut(duration: 0.2)) {
                        valueDB = 0.0
                        wasOverZero = false
                    }
                } label: {
                    Text("0 dB")
                        .font(.system(size: 10.5, weight: .black, design: .monospaced))
                        .foregroundColor(Int(round(valueDB)) == 0 ? PigTheme.amberGlow : PigTheme.textSecondary)
                        .frame(width: 42, height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(PigTheme.bgSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(
                                            Int(round(valueDB)) == 0
                                            ? PigTheme.fireOrange.opacity(0.55)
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
                        .stroke(
                            isOverdrive
                            ? (isExtremeOverdrive ? PigTheme.clipRed : PigTheme.fireOrange).opacity(warningPulse ? 0.95 : 0.45)
                            : PigTheme.borderSubtle,
                            lineWidth: isOverdrive ? 1.6 : 1
                        )
                )
                .shadow(
                    color: isOverdrive ? (isExtremeOverdrive ? PigTheme.clipRed : PigTheme.fireOrange).opacity(warningPulse ? 0.32 : 0.10) : .clear,
                    radius: 14
                )
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isOverdrive)
    }

    private var horizontalSlider: some View {
        GeometryReader { geo in
            let usableW = max(1, geo.size.width - thumbWidth)
            let norm = CGFloat((valueDB - minDB) / (maxDB - minDB))
            let thumbX = norm * usableW + (thumbWidth / 2)
            let zeroNorm = CGFloat((0.0 - minDB) / (maxDB - minDB))
            let zeroX = zeroNorm * usableW + (thumbWidth / 2)

            ZStack(alignment: .leading) {
                // Dark carbon slot
                Capsule()
                    .fill(Color.black.opacity(0.75))
                    .overlay(
                        Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
                    .frame(height: 8)

                // Active fill (turns fiery red-orange when above 0 dB)
                Capsule()
                    .fill(
                        isMuted
                        ? AnyShapeStyle(Color.white.opacity(0.18))
                        : (isExtremeOverdrive
                           ? AnyShapeStyle(LinearGradient(colors: [PigTheme.fireOrange, PigTheme.clipRed], startPoint: .leading, endPoint: .trailing))
                           : AnyShapeStyle(PigTheme.fireGradient))
                    )
                    .frame(width: max(8, thumbX), height: 8)
                    .shadow(color: isMuted ? .clear : (isOverdrive ? PigTheme.clipRed : PigTheme.fireOrange).opacity(0.55), radius: 6)

                // 0 dB reference tick
                Rectangle()
                    .fill(PigTheme.warmGold.opacity(0.9))
                    .frame(width: 2, height: 18)
                    .position(x: zeroX, y: geo.size.height / 2)

                // Brushed dark-titanium thumb
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.32, green: 0.32, blue: 0.37),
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
                            .stroke(isOverdrive ? PigTheme.clipRed.opacity(0.75) : Color.white.opacity(0.28), lineWidth: 1)
                    )
                    .overlay(
                        Capsule()
                            .fill(isMuted || isOverdrive ? PigTheme.clipRed : PigTheme.amberGlow)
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
                        var newDB = minDB + Float(pct) * (maxDB - minDB)
                        if abs(newDB) < 0.8 {
                            newDB = 0.0
                            if !snappedZero {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                snappedZero = true
                            }
                        } else {
                            snappedZero = false
                        }
                        let rounded = round(newDB)
                        if rounded > 0 && !wasOverZero {
                            UINotificationFeedbackGenerator().notificationOccurred(.warning)
                            wasOverZero = true
                        } else if rounded <= 0 {
                            wasOverZero = false
                        }
                        valueDB = rounded
                    }
            )
        }
    }
}
