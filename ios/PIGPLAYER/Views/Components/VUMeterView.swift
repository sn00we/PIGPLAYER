import SwiftUI

/// Dual-channel (L/R) segmented LED VU meter with aligned dB scale markings,
/// modeled after pro automotive/DJ console displays.
struct VUMeterView: View {
    let leftLevel: Float
    let rightLevel: Float
    let style: VUMeterStyle

    private let segmentCount = 30
    private let scaleLabels = ["+10", "+5", "0", "-5", "-10", "-15", "-20", "-25", "-30", "-35", "-40"]

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            // Left & Right LED Columns
            VStack(spacing: 5) {
                HStack(spacing: 4) {
                    ledColumn(level: leftLevel)
                    ledColumn(level: rightLevel)
                }

                HStack(spacing: 0) {
                    Text("L")
                        .frame(maxWidth: .infinity)
                    Text("R")
                        .frame(maxWidth: .infinity)
                }
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(Color.white.opacity(0.45))
            }
            .frame(width: 34)

            // Aligned dB Scale Column
            VStack(spacing: 0) {
                Text("dB")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundColor(Color.white.opacity(0.42))
                    .padding(.bottom, 2)

                VStack(spacing: 0) {
                    ForEach(scaleLabels, id: \.self) { label in
                        Text(label)
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundColor(label == "0" ? Color(red: 0.45, green: 0.72, blue: 1.0) : Color.white.opacity(0.45))
                            .frame(maxHeight: .infinity)
                    }
                }
                .padding(.bottom, 14)
            }
            .frame(width: 24)
        }
    }

    private func ledColumn(level: Float) -> some View {
        let litCount = Int(round(max(0, min(1, level)) * Float(segmentCount)))

        return VStack(spacing: 2.5) {
            ForEach(0..<segmentCount, id: \.self) { topIndex in
                // Invert index so segment 0 is at the bottom and segmentCount - 1 is at the top.
                let bottomIndex = (segmentCount - 1) - topIndex
                let isLit = bottomIndex < litCount
                let color = segmentColor(bottomIndex: bottomIndex, isLit: isLit)

                RoundedRectangle(cornerRadius: 1.5)
                    .fill(color)
                    .frame(height: 5)
                    .shadow(
                        color: isLit ? color.opacity(0.75) : .clear,
                        radius: isLit ? 3.5 : 0
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func segmentColor(bottomIndex: Int, isLit: Bool) -> Color {
        guard isLit else {
            return Color(red: 0.14, green: 0.17, blue: 0.24)
        }

        let ratio = Double(bottomIndex) / Double(segmentCount - 1)
        switch style {
        case .classicBlue:
            if ratio > 0.84 {
                return Color(red: 0.30, green: 0.68, blue: 1.0)
            }
            return Color(red: 0.10, green: 0.44, blue: 1.0)
        case .proGradient:
            if ratio > 0.88 {
                return Color(red: 1.0, green: 0.24, blue: 0.32)
            } else if ratio > 0.72 {
                return Color(red: 0.18, green: 0.82, blue: 1.0)
            } else {
                return Color(red: 0.10, green: 0.44, blue: 1.0)
            }
        }
    }
}
