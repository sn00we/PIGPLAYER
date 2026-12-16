import SwiftUI

/// Settings sheet for folder management, VU Meter visuals, audio protection,
/// screen-awake mode, and Wi-Fi Transfer from a Windows PC.
struct SettingsView: View {
    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager
    @EnvironmentObject var wifiServer: WiFiTransferServer
    @Environment(\.dismiss) private var dismiss

    @State private var showFolderPicker = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.035, green: 0.043, blue: 0.072).ignoresSafeArea()

                Form {
                    // MARK: - Folder Library
                    Section("Pasta de Músicas (iPhone)") {
                        HStack {
                            Label("Pasta Raiz", systemImage: "folder.fill")
                            Spacer()
                            Text(library.rootFolderName ?? "Não definida")
                                .foregroundColor(.white.opacity(0.6))
                                .lineLimit(1)
                        }

                        Button {
                            showFolderPicker = true
                        } label: {
                            Label("Selecionar / Trocar Pasta de Músicas", systemImage: "folder.badge.plus")
                                .foregroundColor(Color(red: 0.28, green: 0.64, blue: 1.0))
                        }

                        Button {
                            library.scanAllSources()
                        } label: {
                            Label("Atualizar Pastas e Músicas", systemImage: "arrow.clockwise")
                                .foregroundColor(.white)
                        }
                    }
                    .listRowBackground(Color(red: 0.08, green: 0.095, blue: 0.145))

                    // MARK: - Audio & Visual Preferences
                    Section("Áudio e Visual") {
                        Picker("Estilo do VU Meter", selection: $audio.vuMeterStyle) {
                            ForEach(VUMeterStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }

                        Toggle("Limiter Anti-Clip (Fader +10 dB)", isOn: $audio.antiClipEnabled)
                            .tint(Color(red: 0.16, green: 0.50, blue: 1.0))

                        Toggle("Manter Tela Sempre Ligada", isOn: $audio.keepScreenAwake)
                            .tint(Color(red: 0.16, green: 0.50, blue: 1.0))
                    }
                    .listRowBackground(Color(red: 0.08, green: 0.095, blue: 0.145))

                    // MARK: - Wi-Fi Transfer from PC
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
                        .tint(Color(red: 0.16, green: 0.50, blue: 1.0))

                        if wifiServer.isRunning && !wifiServer.serverURL.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Abra este endereço no navegador do seu PC (no mesmo Wi-Fi):")
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.6))
                                Text(wifiServer.serverURL)
                                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(red: 0.30, green: 0.66, blue: 1.0))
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
                                .foregroundColor(.orange)
                        }
                    } header: {
                        Text("Transferência Wi-Fi")
                    } footer: {
                        Text("As músicas enviadas aparecem automaticamente na pasta \"Recebidas\" dentro de MÚSICAS.")
                    }
                    .listRowBackground(Color(red: 0.08, green: 0.095, blue: 0.145))

                    // MARK: - About
                    Section("Sobre") {
                        HStack {
                            Text("PIGPLAYER iOS")
                            Spacer()
                            Text("v1.0.0")
                                .foregroundColor(.white.opacity(0.5))
                        }
                        HStack {
                            Text("Controles Tela Bloqueada / Bluetooth")
                            Spacer()
                            Text("Ativo")
                                .foregroundColor(.green)
                        }
                    }
                    .listRowBackground(Color(red: 0.08, green: 0.095, blue: 0.145))
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Configurações")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fechar") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundColor(Color(red: 0.30, green: 0.64, blue: 1.0))
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                FolderPicker { url in
                    library.selectRootFolder(url: url)
                }
            }
        }
    }
}
