import SwiftUI

/// Settings tab styled in the Carbon Black & Fire Orange PIGPLAYER theme.
struct SettingsView: View {
    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager
    @EnvironmentObject var wifiServer: WiFiTransferServer

    @State private var showFolderPicker = false

    var body: some View {
        NavigationStack {
            ZStack {
                PigTheme.bgCarbon.ignoresSafeArea()

                Form {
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
                            library.scanAllSources()
                        } label: {
                            Label("Atualizar Pastas e Músicas", systemImage: "arrow.clockwise")
                                .foregroundColor(.white)
                        }
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    Section("Áudio e Painel") {
                        Picker("Estilo do VU Meter", selection: $audio.vuMeterStyle) {
                            ForEach(VUMeterStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }

                        Toggle("Limiter Anti-Clip (Ganho +10 dB)", isOn: $audio.antiClipEnabled)
                            .tint(PigTheme.fireOrange)

                        Toggle("Manter Tela Sempre Ligada", isOn: $audio.keepScreenAwake)
                            .tint(PigTheme.fireOrange)
                    }
                    .listRowBackground(PigTheme.bgElevated)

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

                    Section("Sobre") {
                        HStack {
                            Text("PIGPLAYER iOS")
                            Spacer()
                            Text("v2.0 — Original Edition")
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
