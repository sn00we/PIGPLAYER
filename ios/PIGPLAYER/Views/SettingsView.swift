import SwiftUI
import UIKit

/// Settings tab with Folder management, Color Themes, optional visual modules (FFT / Mini-Player),
/// Sleep Timer, Audio protection, and Wi-Fi Transfer.
struct SettingsView: View {
    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager
    @EnvironmentObject var wifiServer: WiFiTransferServer

    @State private var showFolderPicker = false
    private let timerPresets = [0, 15, 30, 45, 60]

    var body: some View {
        let _ = audio.colorTheme

        NavigationStack {
            ZStack {
                PigTheme.bgCarbon.ignoresSafeArea()

                Form {
                    // MARK: - Folder Management
                    Section("Pasta de Músicas (iPhone)") {
                        HStack {
                            Label("Pasta Raiz", systemImage: "folder.fill")
                            Spacer()
                            Text(library.rootFolderName ?? "Não definida")
                                .foregroundColor(PigTheme.textSecondary)
                                .lineLimit(1)
                        }

                        Button {
                            showFolderPicker = true
                        } label: {
                            Label("Selecionar / Trocar Pasta de Músicas", systemImage: "folder.badge.plus")
                                .foregroundColor(PigTheme.amberGlow)
                        }

                        Button {
                            library.refreshSavedRootFolder(showSummary: true)
                        } label: {
                            Label("Atualizar Pastas e Músicas", systemImage: "arrow.clockwise")
                                .foregroundColor(.white)
                        }

                        Picker("Ordenar Pastas por", selection: $library.sortMode) {
                            ForEach(FolderSortMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    // MARK: - Visuals & Color Theme (Clean by default, toggle extras here!)
                    Section {
                        // Dashboard LED Theme Swatches
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Cor do Painel (LED)")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)

                            HStack(spacing: 12) {
                                ForEach(AppColorTheme.allCases) { theme in
                                    let selected = audio.colorTheme == theme
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        audio.colorTheme = theme
                                    } label: {
                                        ZStack {
                                            Circle()
                                                .fill(theme.gradient)
                                                .frame(width: 34, height: 34)
                                                .shadow(color: selected ? theme.primary.opacity(0.7) : .clear, radius: 7)
                                            if selected {
                                                Circle()
                                                    .stroke(Color.white, lineWidth: 2.5)
                                                    .frame(width: 40, height: 40)
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Text(audio.colorTheme.displayName)
                                .font(.caption)
                                .foregroundColor(PigTheme.amberGlow)
                        }
                        .padding(.vertical, 4)

                        Toggle("Espectro FFT ao Vivo (20 barras)", isOn: $audio.showSpectrumFFT)
                            .tint(PigTheme.fireOrange)

                        if audio.showSpectrumFFT {
                            Picker("Cores do Espectro FFT", selection: $audio.spectrumColorStyle) {
                                ForEach(VUMeterStyle.allCases) { style in
                                    Text(style.displayName).tag(style)
                                }
                            }

                            if audio.spectrumColorStyle == .customColors {
                                ColorPicker("FFT Grave (Esquerda)", selection: $audio.fftCustomLowColor, supportsOpacity: false)
                                ColorPicker("FFT Médio (Centro)", selection: $audio.fftCustomMidColor, supportsOpacity: false)
                                ColorPicker("FFT Agudo (Direita)", selection: $audio.fftCustomHighColor, supportsOpacity: false)
                            }
                        }

                        Toggle("Mini-Player nas abas Pastas/EQ/Config", isOn: $audio.showMiniPlayer)
                            .tint(PigTheme.fireOrange)

                        Picker("Estilo do VU Meter", selection: $audio.vuMeterStyle) {
                            ForEach(VUMeterStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }

                        // Live miniature VU preview right inside Settings
                        VUMeterView(
                            leftLevel: 0.86,
                            rightLevel: 0.78,
                            leftPeak: 0.96,
                            rightPeak: 0.88,
                            style: audio.vuMeterStyle,
                            customLow: audio.vuCustomLowColor,
                            customMid: audio.vuCustomMidColor,
                            customHigh: audio.vuCustomHighColor
                        )
                        .padding(.vertical, 4)

                        // Custom 3-Color Pickers shown when "Personalizado (3 Cores)" is selected
                        if audio.vuMeterStyle == .customColors {
                            ColorPicker("Cor Inicial (Suave / -40 dB)", selection: $audio.vuCustomLowColor, supportsOpacity: false)
                            ColorPicker("Cor Média (Centro / -12 dB)", selection: $audio.vuCustomMidColor, supportsOpacity: false)
                            ColorPicker("Cor de Pico (Forte / 0 dB)", selection: $audio.vuCustomHighColor, supportsOpacity: false)
                        }
                    } header: {
                        Text("Visual e Personalização")
                    } footer: {
                        Text("Espectro FFT e Mini-Player vêm desligados por padrão para manter a tela principal limpa — ative quando quiser.")
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    // MARK: - Sleep Timer
                    Section {
                        HStack(spacing: 8) {
                            ForEach(timerPresets, id: \.self) { mins in
                                let active = (mins == 0 && audio.sleepTimerRemaining == 0)
                                    || (mins > 0 && audio.sleepTimerRemaining > 0 && Int(ceil(audio.sleepTimerRemaining / 60.0)) == mins)
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    audio.setSleepTimer(minutes: mins)
                                } label: {
                                    Text(mins == 0 ? "OFF" : "\(mins)m")
                                        .font(.system(size: 12, weight: .black, design: .rounded))
                                        .foregroundColor(active ? .black : .white)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 34)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9)
                                                .fill(active ? AnyShapeStyle(PigTheme.fireGradient) : AnyShapeStyle(PigTheme.bgSurface))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)

                        if audio.sleepTimerRemaining > 0 {
                            HStack {
                                Label("Desligando em", systemImage: "moon.zzz.fill")
                                    .foregroundColor(PigTheme.amberGlow)
                                Spacer()
                                Text(TimeFormatterHelper.format(audio.sleepTimerRemaining))
                                    .font(.system(size: 14, weight: .black, design: .monospaced))
                                    .foregroundColor(.white)
                            }
                        }
                    } header: {
                        Text("Timer de Desligamento (Sleep Timer)")
                    } footer: {
                        Text("Abaixa o som suavemente nos últimos 3 segundos e pausa a música automaticamente.")
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    // MARK: - Audio & Screen
                    Section {
                        Toggle("Tocar junto com Câmera / Vídeos", isOn: $audio.mixWithCameraAndApps)
                            .tint(PigTheme.fireOrange)

                        Toggle("Limiter Anti-Clip (Proteção do EQ)", isOn: $audio.antiClipEnabled)
                            .tint(PigTheme.fireOrange)

                        Toggle("Manter Tela Sempre Ligada", isOn: $audio.keepScreenAwake)
                            .tint(PigTheme.fireOrange)
                    } header: {
                        Text("Áudio e Tela")
                    } footer: {
                        Text("Para gravar vídeos na Câmera do iPhone sem parar a música, ative também nos Ajustes do iPhone: Câmera -> Gravar Som -> Permitir Reprodução de Áudio. (Obs.: no iOS, o modo Mix oculta os botões da tela bloqueada enquanto ativo).")
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    // MARK: - Wi-Fi Transfer
                    Section {
                        Toggle(
                            "Ativar Envio via Wi-Fi (PC -> iPhone)",
                            isOn: Binding(
                                get: { wifiServer.isRunning },
                                set: { enabled in
                                    if enabled {
                                        wifiServer.start()
                                    } else {
                                        wifiServer.stop()
                                    }
                                }
                            )
                        )
                        .tint(PigTheme.fireOrange)

                        if wifiServer.isRunning && !wifiServer.serverURL.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Abra este endereço no navegador do seu PC (no mesmo Wi-Fi):")
                                    .font(.caption)
                                    .foregroundColor(PigTheme.textSecondary)
                                Text(wifiServer.serverURL)
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundColor(PigTheme.amberGlow)
                                    .textSelection(.enabled)
                                if !wifiServer.lastReceivedFile.isEmpty {
                                    Text("Último recebido: \(wifiServer.lastReceivedFile)")
                                        .font(.caption2)
                                        .foregroundColor(.green)
                                }
                            }
                            .padding(.vertical, 4)
                        }

                        if let err = wifiServer.errorMessage {
                            Text(err)
                                .font(.caption)
                                .foregroundColor(PigTheme.amberGlow)
                        }
                    } header: {
                        Text("Transferência Wi-Fi")
                    } footer: {
                        Text("As músicas enviadas aparecem automaticamente na pasta \"Recebidas\" dentro da aba Pastas.")
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    // MARK: - About
                    Section("Sobre") {
                        HStack {
                            Text("PIGPLAYER iOS")
                            Spacer()
                            Text("v2.2 — Pro Edition")
                                .foregroundColor(PigTheme.textSecondary)
                        }
                        HStack {
                            Text("Tela Bloqueada & Bluetooth")
                            Spacer()
                            Text("Ativo")
                                .foregroundColor(.green)
                        }
                    }
                    .listRowBackground(PigTheme.bgElevated)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Configurações")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showFolderPicker) {
                FolderPicker { url in
                    library.selectRootFolder(url: url)
                }
            }
        }
        .tint(PigTheme.amberGlow)
    }
}
