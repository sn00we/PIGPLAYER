import SwiftUI

/// 10-band pro graphic equalizer with instant FLAT reset, automotive presets,
/// dedicated Bass Boost, and Anti-Clip peak limiter toggle.
struct EqualizerView: View {
    @EnvironmentObject var audio: AudioEngineManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.035, green: 0.043, blue: 0.072).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        // Top Master Switch + Quick FLAT Button
                        HStack(spacing: 12) {
                            Toggle(isOn: $audio.eqEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Equalizador Ativo")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("Preset: \(audio.selectedPreset.rawValue)")
                                        .font(.system(size: 12))
                                        .foregroundColor(Color(red: 0.35, green: 0.68, blue: 1.0))
                                }
                            }
                            .tint(Color(red: 0.16, green: 0.50, blue: 1.0))

                            Button {
                                audio.applyFlat()
                            } label: {
                                Text("FLAT")
                                    .font(.system(size: 13, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(
                                                audio.selectedPreset == .flat
                                                ? Color(red: 0.16, green: 0.48, blue: 1.0)
                                                : Color(red: 0.15, green: 0.18, blue: 0.27)
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(panelBackground)

                        // Preset Chips
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(EQPreset.allCases.filter { $0 != .custom }) { preset in
                                    let active = audio.selectedPreset == preset
                                    Button {
                                        audio.eqEnabled = true
                                        audio.applyPreset(preset)
                                    } label: {
                                        Text(preset.rawValue)
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(active ? .white : .white.opacity(0.7))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                            .background(
                                                Capsule()
                                                    .fill(
                                                        active
                                                        ? Color(red: 0.14, green: 0.46, blue: 1.0)
                                                        : Color(red: 0.10, green: 0.12, blue: 0.18)
                                                    )
                                                    .overlay(
                                                        Capsule()
                                                            .stroke(Color.white.opacity(active ? 0.3 : 0.08), lineWidth: 1)
                                                    )
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 2)
                        }

                        // 10-Band Vertical Sliders Deck
                        VStack(spacing: 10) {
                            HStack {
                                Text("+12 dB")
                                Spacer()
                                Text("0 dB (FLAT)")
                                Spacer()
                                Text("-12 dB")
                            }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.45))

                            HStack(spacing: 6) {
                                ForEach(0..<10, id: \.self) { index in
                                    EQBandColumn(
                                        label: EQPreset.labels[index],
                                        gain: Binding(
                                            get: { audio.bandGains[index] },
                                            set: { audio.setBandGain(index: index, gain: $0) }
                                        ),
                                        enabled: audio.eqEnabled
                                    )
                                }
                            }
                            .frame(height: 220)
                        }
                        .padding(14)
                        .background(panelBackground)
                        .opacity(audio.eqEnabled ? 1.0 : 0.48)

                        // Sub-Bass Boost & Anti-Clip Limiter Card
                        VStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Label("BASS BOOST (Subgrave 70Hz)", systemImage: "speaker.wave.3.fill")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text("+\(Int(round(audio.bassBoostDB))) dB")
                                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                                        .foregroundColor(Color(red: 0.28, green: 0.64, blue: 1.0))
                                }

                                Slider(value: $audio.bassBoostDB, in: 0...12, step: 1)
                                    .tint(Color(red: 0.18, green: 0.52, blue: 1.0))
                                    .disabled(!audio.eqEnabled)
                            }

                            Divider().background(Color.white.opacity(0.10))

                            Toggle(isOn: $audio.antiClipEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Limiter Anti-Clip (Proteção)")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("Evita distorção pesada quando o fader passa de 0 dB.")
                                        .font(.system(size: 11))
                                        .foregroundColor(.white.opacity(0.55))
                                }
                            }
                            .tint(Color(red: 0.16, green: 0.50, blue: 1.0))
                        }
                        .padding(14)
                        .background(panelBackground)
                    }
                    .padding(14)
                }
            }
            .navigationTitle("Equalizador Pro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("OK") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundColor(Color(red: 0.30, green: 0.64, blue: 1.0))
                }
            }
        }
    }

    private var panelBackground: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(Color(red: 0.08, green: 0.095, blue: 0.145))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            )
    }
}

/// Individual vertical fader column for one graphic EQ frequency band.
private struct EQBandColumn: View {
    let label: String
    @Binding var gain: Float
    let enabled: Bool

    var body: some View {
        VStack(spacing: 6) {
            Text(String(format: "%+.0f", gain))
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(gain == 0 ? .white.opacity(0.45) : Color(red: 0.35, green: 0.68, blue: 1.0))

            GeometryReader { geo in
                let h = max(1, geo.size.height - 16)
                let norm = CGFloat((gain + 12.0) / 24.0)
                let thumbY = (1.0 - norm) * h + 8
                let centerY = geo.size.height / 2

                ZStack {
                    Capsule()
                        .fill(Color.black.opacity(0.7))
                        .frame(width: 5)

                    // Center 0 dB marker
                    Rectangle()
                        .fill(Color.white.opacity(0.18))
                        .frame(width: 14, height: 1)
                        .position(x: geo.size.width / 2, y: centerY)

                    // Active fill from center (0 dB) to current thumb position
                    let fillHeight = abs(thumbY - centerY)
                    let fillMidY = (thumbY + centerY) / 2
                    Capsule()
                        .fill(Color(red: 0.16, green: 0.50, blue: 1.0))
                        .frame(width: 5, height: max(2, fillHeight))
                        .position(x: geo.size.width / 2, y: fillMidY)

                    // Thumb cap
                    RoundedRectangle(cornerRadius: 4)
                        .fill(
                            LinearGradient(
                                colors: [.white, Color(red: 0.65, green: 0.72, blue: 0.85)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 18, height: 12)
                        .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
                        .position(x: geo.size.width / 2, y: thumbY)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard enabled else { return }
                            let clamped = max(8, min(geo.size.height - 8, value.location.y))
                            let pct = 1.0 - ((clamped - 8) / h)
                            let rawGain = -12.0 + Float(pct) * 24.0
                            gain = abs(rawGain) < 0.6 ? 0.0 : round(rawGain)
                        }
                )
            }

            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.62))
        }
        .frame(maxWidth: .infinity)
    }
}
