import SwiftUI

/// Isolated live container observing ONLY AudioMeterStore so MainPlayerView never re-renders at 30fps.
struct LiveVUMeterContainer: View {
    @ObservedObject var meterStore: AudioMeterStore
    let style: VUMeterStyle
    var customLow: Color = Color(hex: "#00E5FF")
    var customMid: Color = Color(hex: "#9D4EDD")
    var customHigh: Color = Color(hex: "#FF2A6D")

    var body: some View {
        let s = meterStore.snapshot
        VUMeterView(
            leftLevel: s.leftLevel,
            rightLevel: s.rightLevel,
            leftPeak: s.leftPeak,
            rightPeak: s.rightPeak,
            style: style,
            customLow: customLow,
            customMid: customMid,
            customHigh: customHigh
        )
    }
}

/// Hardware-accelerated Canvas horizontal dual-channel (L/R) LED VU meter with Peak Hold,
/// Studio Classic, Static Rainbow RGB, Animated Rainbow Flow, and 3-Color Custom palettes.
/// Draws all 52 LEDs in a single GPU pass (zero SwiftUI view diffing or offscreen shadow lag).
struct VUMeterView: View {
    let leftLevel: Float
    let rightLevel: Float
    let leftPeak: Float
    let rightPeak: Float
    let style: VUMeterStyle
    var customLow: Color = Color(hex: "#00E5FF")
    var customMid: Color = Color(hex: "#9D4EDD")
    var customHigh: Color = Color(hex: "#FF2A6D")

    private let segmentCount = 26
    private let scaleMarks = ["-40", "-30", "-20", "-12", "-6", "-3", "0 dB"]

    var body: some View {
        Group {
            if style == .rainbowFlow {
                TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                    let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.0) / 3.0
                    meterContent(phase: phase)
                }
            } else {
                meterContent(phase: 0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.black.opacity(0.45))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(PigTheme.borderSubtle, lineWidth: 1)
                )
        )
    }

    private func meterContent(phase: Double) -> some View {
        VStack(spacing: 6) {
            channelRow(label: "L", level: leftLevel, peak: leftPeak, phase: phase)

            HStack {
                Color.clear.frame(width: 14, height: 1)
                HStack(spacing: 0) {
                    ForEach(scaleMarks, id: \.self) { mark in
                        Text(mark)
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(mark == "0 dB" ? PigTheme.amberGlow : PigTheme.textMuted)
                            .frame(maxWidth: .infinity)
                    }
                }
            }

            channelRow(label: "R", level: rightLevel, peak: rightPeak, phase: phase)
        }
    }

    private func channelRow(label: String, level: Float, peak: Float, phase: Double) -> some View {
        let litCount = Int(round(max(0, min(1, level)) * Float(segmentCount)))
        let peakIndex = peak > 0.03
            ? min(segmentCount - 1, max(0, Int(round(max(0, min(1, peak)) * Float(segmentCount))) - 1))
            : -1

        return HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(PigTheme.amberGlow)
                .frame(width: 12, alignment: .leading)

            Canvas { context, size in
                let gap: CGFloat = 2.5
                let totalGaps = gap * CGFloat(segmentCount - 1)
                let segW = max(1, (size.width - totalGaps) / CGFloat(segmentCount))
                let segH = size.height

                for index in 0..<segmentCount {
                    let isLit = index < litCount
                    let isPeakLED = (index == peakIndex && index >= litCount)
                    let color = ledColor(index: index, isLit: isLit, isPeakLED: isPeakLED, phase: phase)
                    let x = CGFloat(index) * (segW + gap)
                    let rect = CGRect(x: x, y: 0, width: segW, height: segH)
                    context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
                }
            }
            .frame(height: 9)
        }
    }

    private func ledColor(index: Int, isLit: Bool, isPeakLED: Bool, phase: Double) -> Color {
        let ratio = Double(index) / Double(segmentCount - 1)

        if isPeakLED {
            return ratio > 0.85 ? PigTheme.clipRed : Color.white
        }

        guard isLit else {
            return Color(red: 0.14, green: 0.14, blue: 0.17)
        }

        switch style {
        case .fireAmber:
            if ratio > 0.88 { return PigTheme.clipRed }
            if ratio > 0.68 { return PigTheme.amberGlow }
            return PigTheme.fireOrange

        case .sportSpectrum:
            if ratio > 0.88 { return PigTheme.clipRed }
            if ratio > 0.72 { return PigTheme.warmGold }
            if ratio > 0.45 { return PigTheme.amberGlow }
            return PigTheme.fireOrange

        case .studioClassic:
            if ratio > 0.85 { return PigTheme.clipRed }
            if ratio > 0.62 { return Color(red: 1.0, green: 0.84, blue: 0.08) }
            return Color(red: 0.10, green: 0.90, blue: 0.36)

        case .rainbowStatic:
            let hue = (0.62 - ratio * 0.62 + 1.0).truncatingRemainder(dividingBy: 1.0)
            return Color(hue: hue, saturation: 0.95, brightness: 1.0)

        case .rainbowFlow:
            let hue = (ratio * 0.85 - phase + 1.0).truncatingRemainder(dividingBy: 1.0)
            return Color(hue: hue, saturation: 0.95, brightness: 1.0)

        case .customColors:
            if ratio < 0.5 {
                return Color.interpolate(from: customLow, to: customMid, t: ratio * 2.0)
            } else {
                return Color.interpolate(from: customMid, to: customHigh, t: (ratio - 0.5) * 2.0)
            }
        }
    }
}
