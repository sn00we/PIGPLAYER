import SwiftUI
import UIKit

/// Original horizontal pro-console mixer deck: combines the stereo L/R LED VU meter,
/// full horizontal dB scale (-40 to +15 dB), sculpted 3D brushed-silver horizontal fader knob,
/// live digital dB readout, MUTE / 0 dB controls, and animated "🔥🔊 CUIDADO!!" overdrive alert.
struct ProFaderView: View {
    @Binding var valueDB: Float
    let leftLevel: Float
    let rightLevel: Float
    let vuStyle: VUMeterStyle
    let isMuted: Bool
    let onToggleMute: () -> Void

    private let minDB: Float = -40.0
    private let maxDB: Float = 15.0
    private let knobWidth: CGFloat = 54
    private let knobHeight: CGFloat = 38
    private let segmentCount = 28
    private let scaleMarks = ["-40", "-30", "-20", "-15", "-10", "-5", "0", "+5", "+10", "+15"]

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
                        .scaleEffect(warningPulse ? 1.2 : 0.95)

                    Text(isExtremeOverdrive ? "CUIDADO!! GANHO EXTREMO" : "CUIDADO!! ACIMA DE 0 dB")
                        .font(.system(size: 11.5, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .foregroundColor(.white)

                    Text("🔊🔥")
                        .font(.system(size: 16))
                        .scaleEffect(warningPulse ? 1.2 : 0.95)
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
                                    : [PigTheme.fireOrange, PigTheme.amberGlow.opacity(0.92)],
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

            // Top Row: Big Console dB Readout + MUTE + 0 dB Reset
            HStack(alignment: .center, spacing: 8) {
                // Big Console dB Display
                if isMuted {
                    Text("MUTE")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundColor(PigTheme.clipRed)
                } else {
                    let rounded = Int(round(valueDB))
                    let sign = rounded > 0 ? "+" : ""
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(sign)\(rounded)")
                            .font(.system(size: 28, weight: .black, design: .rounded))
                            .foregroundColor(isExtremeOverdrive ? PigTheme.clipRed : (rounded > 0 ? PigTheme.warmGold : .white))
                            .monospacedDigit()
                        Text("dB")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(PigTheme.textSecondary)
                    }
                }

                Spacer()

                // Quick 0 dB Reset Button
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeOut(duration: 0.2)) {
                        valueDB = 0.0
                        wasOverZero = false
                    }
                } label: {
                    Text("0 dB")
                        .font(.system(size: 11, weight: .black, design: .monospaced))
                        .foregroundColor(Int(round(valueDB)) == 0 ? PigTheme.amberGlow : PigTheme.textSecondary)
                        .padding(.horizontal, 11)
                        .frame(height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(PigTheme.bgSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(
                                            Int(round(valueDB)) == 0 ? PigTheme.fireOrange.opacity(0.6) : PigTheme.borderSubtle,
                                            lineWidth: 1
                                        )
                                )
                        )
                }
                .buttonStyle(.plain)

                // MUTE Button
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onToggleMute()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text("MUTE")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .tracking(0.6)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isMuted ? PigTheme.clipRed : PigTheme.bgSurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(isMuted ? Color.white.opacity(0.4) : PigTheme.borderSubtle, lineWidth: 1)
                            )
                    )
                    .shadow(color: isMuted ? PigTheme.clipRed.opacity(0.5) : .clear, radius: 8)
                }
                .buttonStyle(.plain)
            }

            // Dual Horizontal Stereo LED VU Meter (L / R)
            VStack(spacing: 4) {
                vuChannelRow(label: "L", level: leftLevel)
                vuChannelRow(label: "R", level: rightLevel)
            }

            // Horizontal dB Scale Aligned Above the Metallic Fader Rail
            HStack(spacing: 0) {
                ForEach(scaleMarks, id: \.self) { mark in
                    Text(mark)
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(
                            mark == "0"
                            ? PigTheme.amberGlow
                            : (mark.hasPrefix("+") ? PigTheme.fireOrange.opacity(0.85) : PigTheme.textMuted)
                        )
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 4)

            // Sculpted 3D Brushed-Silver Horizontal Console Fader
            horizontalMetallicFader
                .frame(height: 44)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(PigTheme.carbonCardGradient)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(
                            isOverdrive
                            ? (isExtremeOverdrive ? PigTheme.clipRed : PigTheme.fireOrange).opacity(warningPulse ? 0.95 : 0.45)
                            : PigTheme.borderSubtle,
                            lineWidth: isOverdrive ? 1.8 : 1
                        )
                )
                .shadow(
                    color: isOverdrive
                        ? (isExtremeOverdrive ? PigTheme.clipRed : PigTheme.fireOrange).opacity(warningPulse ? 0.35 : 0.12)
                        : .black.opacity(0.5),
                    radius: 14,
                    y: 4
                )
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isOverdrive)
    }

    // MARK: - Stereo LED VU Strip
    private func vuChannelRow(label: String, level: Float) -> some View {
        let litCount = Int(round(max(0, min(1, level)) * Float(segmentCount)))
        return HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                .foregroundColor(PigTheme.amberGlow)
                .frame(width: 11, alignment: .leading)

            HStack(spacing: 2.2) {
                ForEach(0..<segmentCount, id: \.self) { index in
                    let isLit = index < litCount
                    let color = ledColor(index: index, isLit: isLit)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(color)
                        .frame(height: 8)
                        .shadow(color: isLit ? color.opacity(0.75) : .clear, radius: isLit ? 3.5 : 0)
                }
            }
        }
    }

    private func ledColor(index: Int, isLit: Bool) -> Color {
        guard isLit else {
            return Color(red: 0.14, green: 0.14, blue: 0.17)
        }
        let ratio = Double(index) / Double(segmentCount - 1)
        switch vuStyle {
        case .fireAmber:
            if ratio > 0.85 { return PigTheme.clipRed }
            if ratio > 0.65 { return PigTheme.amberGlow }
            return PigTheme.fireOrange
        case .sportSpectrum:
            if ratio > 0.85 { return PigTheme.clipRed }
            if ratio > 0.70 { return PigTheme.warmGold }
            if ratio > 0.45 { return PigTheme.amberGlow }
            return PigTheme.fireOrange
        }
    }

    // MARK: - Horizontal 3D Metallic Console Fader
    private var horizontalMetallicFader: some View {
        GeometryReader { geo in
            let usableW = max(1, geo.size.width - knobWidth)
            let norm = CGFloat((valueDB - minDB) / (maxDB - minDB))
            let knobCenterX = norm * usableW + (knobWidth / 2)

            let zeroNorm = CGFloat((0.0 - minDB) / (maxDB - minDB))
            let zeroX = zeroNorm * usableW + (knobWidth / 2)

            ZStack(alignment: .leading) {
                // Deep recessed console slot groove
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.black.opacity(0.95), Color(red: 0.08, green: 0.08, blue: 0.11)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        Capsule().stroke(Color.white.opacity(0.09), lineWidth: 1)
                    )
                    .frame(height: 8)
                    .padding(.horizontal, 6)

                // Glowing active trace inside slot
                Capsule()
                    .fill(
                        isMuted
                        ? AnyShapeStyle(Color.white.opacity(0.14))
                        : (isExtremeOverdrive
                           ? AnyShapeStyle(LinearGradient(colors: [PigTheme.fireOrange, PigTheme.clipRed], startPoint: .leading, endPoint: .trailing))
                           : AnyShapeStyle(PigTheme.fireGradient))
                    )
                    .frame(width: max(8, knobCenterX - 6), height: 4)
                    .padding(.leading, 6)
                    .shadow(color: isMuted ? .clear : (isOverdrive ? PigTheme.clipRed : PigTheme.fireOrange).opacity(0.65), radius: 5)

                // Prominent 0 dB reference line behind the knob
                Rectangle()
                    .fill(PigTheme.amberGlow.opacity(0.8))
                    .frame(width: 2, height: 28)
                    .position(x: zeroX, y: geo.size.height / 2)

                // Sculpted 3D Brushed-Silver Metallic Horizontal Fader Cap
                metallicHorizontalKnob
                    .position(x: knobCenterX, y: geo.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let clampedX = max(knobWidth / 2, min(geo.size.width - knobWidth / 2, gesture.location.x))
                        let pct = (clampedX - knobWidth / 2) / usableW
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
            .onTapGesture(count: 2) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                valueDB = 0.0
                wasOverZero = false
            }
        }
    }

    private var metallicHorizontalKnob: some View {
        ZStack {
            // Horizontal brushed silver/steel console cap (beveled left-to-right)
            RoundedRectangle(cornerRadius: 7)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.86, green: 0.89, blue: 0.94),
                            Color(red: 0.36, green: 0.40, blue: 0.48),
                            Color(red: 0.68, green: 0.72, blue: 0.80),
                            Color(red: 0.90, green: 0.93, blue: 0.98),
                            Color(red: 0.28, green: 0.31, blue: 0.38)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: knobWidth, height: knobHeight)
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(
                            isOverdrive ? PigTheme.clipRed.opacity(0.85) : Color.white.opacity(0.55),
                            lineWidth: isOverdrive ? 1.4 : 0.9
                        )
                )
                .shadow(color: .black.opacity(0.88), radius: 8, y: 5)

            // Concave left & right bevel shading
            HStack(spacing: 0) {
                LinearGradient(
                    colors: [Color.black.opacity(0.32), Color.clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 15)
                Spacer()
                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.38)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 15)
            }
            .frame(width: knobWidth - 4, height: knobHeight - 4)
            .clipShape(RoundedRectangle(cornerRadius: 5))

            // Vertical center indicator groove (rotated 90° from vertical fader!)
            Rectangle()
                .fill(isOverdrive ? PigTheme.clipRed : Color(red: 0.08, green: 0.09, blue: 0.13))
                .frame(width: 3, height: knobHeight - 7)
                .overlay(
                    Rectangle()
                        .fill(Color.white.opacity(0.4))
                        .frame(width: 0.8)
                        .offset(x: 1.8)
                )
        }
    }
}
