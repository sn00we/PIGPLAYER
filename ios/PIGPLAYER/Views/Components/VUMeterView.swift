import SwiftUI

/// Original PIGPLAYER horizontal dual-channel (L/R) LED VU meter with Peak Hold,
/// Studio Classic, Static Rainbow RGB, Animated Rainbow Flow, and 3-Color Custom palettes.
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
                // Only runs a lightweight 30fps animation timeline when Rainbow Flow is active
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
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

            HStack(spacing: 2.5) {
                ForEach(0..<segmentCount, id: \.self) { index in
                    let isLit = index < litCount
                    let isPeakLED = (index == peakIndex && index >= litCount)
                    let color = ledColor(index: index, isLit: isLit, isPeakLED: isPeakLED, phase: phase)

                    RoundedRectangle(cornerRadius: 2)
                        .fill(color)
                        .frame(height: 9)
                        .shadow(
                            color: (isLit || isPeakLED) ? color.opacity(isPeakLED ? 0.95 : 0.72) : .clear,
                            radius: isPeakLED ? 5 : (isLit ? 4 : 0)
                        )
                }
            }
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
            // Smooth full RGB rainbow across the 26 LEDs (cyan/blue -> green -> yellow -> orange -> red)
            let hue = (0.62 - ratio * 0.62 + 1.0).truncatingRemainder(dividingBy: 1.0)
            return Color(hue: hue, saturation: 0.95, brightness: 1.0)

        case .rainbowFlow:
            // Continuously flowing animated rainbow spectrum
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
