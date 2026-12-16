import SwiftUI

/// Original PIGPLAYER horizontal dual-channel (L/R) LED VU meter inspired by
/// modern sports-car digital clusters and pro head units.
struct VUMeterView: View {
    let leftLevel: Float
    let rightLevel: Float
    let style: VUMeterStyle

    private let segmentCount = 26
    private let scaleMarks = ["-40", "-24", "-12", "-6", "0", "+5", "+10"]

    var body: some View {
        VStack(spacing: 6) {
            // Left Channel Row
            channelRow(label: "L", level: leftLevel)

            // Horizontal dB Scale
            HStack {
                Color.clear.frame(width: 14, height: 1)
                HStack(spacing: 0) {
                    ForEach(scaleMarks, id: \.self) { mark in
                        Text(mark)
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(mark == "0" ? PigTheme.amberGlow : PigTheme.textMuted)
                            .frame(maxWidth: .infinity)
                    }
                }
            }

            // Right Channel Row
            channelRow(label: "R", level: rightLevel)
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

    private func channelRow(label: String, level: Float) -> some View {
        let litCount = Int(round(max(0, min(1, level)) * Float(segmentCount)))

        return HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(PigTheme.amberGlow)
                .frame(width: 12, alignment: .leading)

            HStack(spacing: 2.5) {
                ForEach(0..<segmentCount, id: \.self) { index in
                    let isLit = index < litCount
                    let color = ledColor(index: index, isLit: isLit)

                    RoundedRectangle(cornerRadius: 2)
                        .fill(color)
                        .frame(height: 9)
                        .shadow(color: isLit ? color.opacity(0.75) : .clear, radius: isLit ? 4 : 0)
                }
            }
        }
    }

    private func ledColor(index: Int, isLit: Bool) -> Color {
        guard isLit else {
            return Color(red: 0.14, green: 0.14, blue: 0.17)
        }
        let ratio = Double(index) / Double(segmentCount - 1)
        switch style {
        case .fireAmber:
            if ratio > 0.88 {
                return PigTheme.clipRed
            } else if ratio > 0.68 {
                return PigTheme.amberGlow
            } else {
                return PigTheme.fireOrange
            }
        case .sportSpectrum:
            if ratio > 0.88 {
                return PigTheme.clipRed
            } else if ratio > 0.72 {
                return PigTheme.warmGold
            } else if ratio > 0.45 {
                return PigTheme.amberGlow
            } else {
                return PigTheme.fireOrange
            }
        }
    }
}
