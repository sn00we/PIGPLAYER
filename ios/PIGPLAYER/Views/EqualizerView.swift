import SwiftUI
import UIKit

/// 10-band pro graphic equalizer with instant FLAT reset, Pioneer-style LOUDNESS button,
/// user-saved Custom Presets, Bass Boost, and Anti-Clip limiter.
struct EqualizerView: View {
    @EnvironmentObject var audio: AudioEngineManager

    @State private var showSavePresetAlert = false
    @State private var newPresetName = ""

    var body: some View {
        let _ = audio.colorTheme

        NavigationStack {
            ZStack {
                PigTheme.bgCarbon.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        // Master Switch + Instant FLAT Button
                        HStack(spacing: 12) {
                            Toggle(isOn: $audio.eqEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Equalizador Ativo")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("Preset: \(audio.activePresetDisplayName)")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(PigTheme.amberGlow)
                                }
                            }
                            .tint(PigTheme.fireOrange)

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                audio.applyFlat()
                            } label: {
                                Text("FLAT")
                                    .font(.system(size: 12.5, weight: .black, design: .rounded))
                                    .foregroundColor(audio.selectedPreset == .flat && audio.activeCustomPresetID == nil ? .black : .white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(
                                                audio.selectedPreset == .flat && audio.activeCustomPresetID == nil
                                                ? AnyShapeStyle(PigTheme.fireGradient)
                                                : AnyShapeStyle(PigTheme.bgSurface)
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(panelBackground)

                        // Pioneer-Style LOUDNESS + Save Custom Preset Action Row
                        HStack(spacing: 10) {
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                audio.loudnessEnabled.toggle()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: audio.loudnessEnabled ? "bolt.fill" : "bolt")
                                        .font(.system(size: 14, weight: .black))
                                    Text(audio.loudnessEnabled ? "LOUDNESS: ON" : "LOUDNESS")
                                        .font(.system(size: 12.5, weight: .black, design: .rounded))
                                        .tracking(0.6)
                                }
                                .foregroundColor(audio.loudnessEnabled ? .black : .white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(
                                            audio.loudnessEnabled
                                            ? AnyShapeStyle(PigTheme.fireGradient)
                                            : AnyShapeStyle(PigTheme.bgElevated)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(audio.loudnessEnabled ? Color.clear : PigTheme.borderSubtle, lineWidth: 1)
                                        )
                                )
                                .shadow(color: audio.loudnessEnabled ? PigTheme.fireOrange.opacity(0.45) : .clear, radius: 10)
                            }
                            .buttonStyle(.plain)

                            Button {
                                newPresetName = ""
                                showSavePresetAlert = true
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 14, weight: .bold))
                                    Text("Salvar Preset")
                                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                }
                                .foregroundColor(PigTheme.amberGlow)
                                .padding(.horizontal, 14)
                                .frame(height: 42)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(PigTheme.bgElevated)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(PigTheme.fireOrange.opacity(0.4), lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        // Built-in + User Custom Preset Chips
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                // User-Saved Custom Presets first
                                ForEach(audio.customPresets) { custom in
                                    let active = audio.activeCustomPresetID == custom.id
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        audio.applyCustomPreset(custom)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "star.fill")
                                                .font(.system(size: 10))
                                            Text(custom.name)
                                                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                                        }
                                        .foregroundColor(active ? .black : PigTheme.amberGlow)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 9)
                                        .background(
                                            Capsule()
                                                .fill(
                                                    active
                                                    ? AnyShapeStyle(PigTheme.fireGradient)
                                                    : AnyShapeStyle(PigTheme.fireOrange.opacity(0.14))
                                                )
                                                .overlay(
                                                    Capsule()
                                                        .stroke(active ? Color.clear : PigTheme.fireOrange.opacity(0.45), lineWidth: 1)
                                                )
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            audio.deleteCustomPreset(custom)
                                        } label: {
                                            Label("Apagar Preset", systemImage: "trash")
                                        }
                                    }
                                }

                                // Built-in Presets
                                ForEach(EQPreset.allCases.filter { $0 != .custom }) { preset in
                                    let active = audio.selectedPreset == preset && audio.activeCustomPresetID == nil
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        audio.eqEnabled = true
                                        audio.applyPreset(preset)
                                    } label: {
                                        Text(preset.rawValue)
                                            .font(.system(size: 12.5, weight: .heavy, design: .rounded))
                                            .foregroundColor(active ? .black : .white.opacity(0.75))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                            .background(
                                                Capsule()
                                                    .fill(
                                                        active
                                                        ? AnyShapeStyle(PigTheme.fireGradient)
                                                        : AnyShapeStyle(PigTheme.bgElevated)
                                                    )
                                                    .overlay(
                                                        Capsule()
                                                            .stroke(active ? Color.clear : PigTheme.borderSubtle, lineWidth: 1)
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
                            .foregroundColor(PigTheme.textMuted)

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
                            .frame(height: 205)
                        }
                        .padding(14)
                        .background(panelBackground)
                        .opacity(audio.eqEnabled ? 1.0 : 0.45)

                        // Live Stage / Trio Elétrico Reverb Ambience Card
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("AMBIÊNCIA AO VIVO (TRIO ELÉTRICO)", systemImage: "music.mic")
                                    .font(.system(size: 12.5, weight: .black, design: .rounded))
                                    .foregroundColor(.white)
                                Spacer()
                                if audio.liveReverbMode != .off {
                                    Text("\(Int(round(audio.liveReverbMix)))%")
                                        .font(.system(size: 12, weight: .black, design: .monospaced))
                                        .foregroundColor(PigTheme.amberGlow)
                                }
                            }

                            HStack(spacing: 6) {
                                ForEach(LiveReverbMode.allCases) { mode in
                                    let active = audio.liveReverbMode == mode
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        audio.liveReverbMode = mode
                                    } label: {
                                        Text(mode.rawValue)
                                            .font(.system(size: 11, weight: .black, design: .rounded))
                                            .foregroundColor(active ? .black : .white.opacity(0.8))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 34)
                                            .background(
                                                RoundedRectangle(cornerRadius: 9)
                                                    .fill(
                                                        active
                                                        ? AnyShapeStyle(PigTheme.fireGradient)
                                                        : AnyShapeStyle(PigTheme.bgSurface)
                                                    )
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            if audio.liveReverbMode != .off {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Intensidade do Eco / Ambiência")
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundColor(PigTheme.textSecondary)
                                        Spacer()
                                        Text("Ideal: 20%–35%")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(PigTheme.textMuted)
                                    }
                                    Slider(value: $audio.liveReverbMix, in: 5...60, step: 1)
                                        .tint(PigTheme.fireOrange)
                                }
                            }
                        }
                        .padding(14)
                        .background(panelBackground)

                        // Bass Boost, Sub-sonic Filter & Anti-Clip Limiter
                        VStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Label("BASS BOOST (Grave Firme 60Hz)", systemImage: "speaker.wave.3.fill")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text("+\(Int(round(audio.bassBoostDB))) dB")
                                        .font(.system(size: 13, weight: .black, design: .monospaced))
                                        .foregroundColor(PigTheme.amberGlow)
                                }

                                Slider(value: $audio.bassBoostDB, in: 0...12, step: 1)
                                    .tint(PigTheme.fireOrange)
                                    .disabled(!audio.eqEnabled)
                            }

                            Divider().background(PigTheme.borderSubtle)

                            Toggle(isOn: $audio.subsonicFilterEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Filtro Sub-sônico (Corte 30 Hz)")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("Remove vibrações abaixo de 30 Hz para um grave mais limpo e sem sujar o falante.")
                                        .font(.system(size: 11))
                                        .foregroundColor(PigTheme.textSecondary)
                                }
                            }
                            .tint(PigTheme.fireOrange)

                            Divider().background(PigTheme.borderSubtle)

                            Toggle(isOn: $audio.antiClipEnabled) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Limiter Anti-Clip (Proteção Hi-Fi)")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("Ativa automaticamente ao reforçar bandas no EQ, mantendo dinâmica pura em FLAT.")
                                        .font(.system(size: 11))
                                        .foregroundColor(PigTheme.textSecondary)
                                }
                            }
                            .tint(PigTheme.fireOrange)
                        }
                        .padding(14)
                        .background(panelBackground)
                    }
                    .padding(14)
                }
            }
            .navigationTitle("Equalizador Pro")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Salvar Preset de EQ", isPresented: $showSavePresetAlert) {
                TextField("Ex: Meu Carro, Caixa Bob, Fone", text: $newPresetName)
                Button("Salvar") {
                    audio.saveCustomPreset(name: newPresetName)
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Salve o ajuste atual das 10 bandas, Bass Boost e Loudness. Segure em um preset salvo para apagar.")
            }
        }
        .tint(PigTheme.amberGlow)
    }

    private var panelBackground: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(PigTheme.bgElevated)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(PigTheme.borderSubtle, lineWidth: 1)
            )
    }
}

private struct EQBandColumn: View {
    let label: String
    @Binding var gain: Float
    let enabled: Bool

    var body: some View {
        VStack(spacing: 6) {
            Text(String(format: "%+.0f", gain))
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(gain == 0 ? PigTheme.textMuted : PigTheme.amberGlow)

            GeometryReader { geo in
                let h = max(1, geo.size.height - 16)
                let norm = CGFloat((gain + 12.0) / 24.0)
                let thumbY = (1.0 - norm) * h + 8
                let centerY = geo.size.height / 2

                ZStack {
                    Capsule()
                        .fill(Color.black.opacity(0.75))
                        .frame(width: 5)

                    Rectangle()
                        .fill(Color.white.opacity(0.18))
                        .frame(width: 14, height: 1)
                        .position(x: geo.size.width / 2, y: centerY)

                    let fillHeight = abs(thumbY - centerY)
                    let fillMidY = (thumbY + centerY) / 2
                    Capsule()
                        .fill(PigTheme.fireVerticalGradient)
                        .frame(width: 5, height: max(2, fillHeight))
                        .position(x: geo.size.width / 2, y: fillMidY)

                    RoundedRectangle(cornerRadius: 4)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.36, green: 0.36, blue: 0.40), Color(red: 0.16, green: 0.16, blue: 0.20)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 18, height: 12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(PigTheme.amberGlow.opacity(0.75), lineWidth: 1)
                        )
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
                .foregroundColor(PigTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }
}
