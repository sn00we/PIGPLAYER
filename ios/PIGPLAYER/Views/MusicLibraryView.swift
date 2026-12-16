import SwiftUI

/// Folder-first music browser: pick the iPhone root folder once, browse all nested CD/album folders,
/// and tap any folder to see and play all tracks inside.
struct MusicLibraryView: View {
    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager
    @Environment(\.dismiss) private var dismiss

    @State private var showFolderPicker = false
    @State private var searchText = ""

    private var filteredFolders: [MusicFolder] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return library.folders }
        return library.folders.filter { folder in
            folder.name.localizedCaseInsensitiveContains(query)
            || folder.tracks.contains(where: {
                $0.title.localizedCaseInsensitiveContains(query)
                || $0.artist.localizedCaseInsensitiveContains(query)
            })
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea()

                VStack(spacing: 0) {
                    // Active Root Folder Banner
                    folderHeaderBanner

                    if library.isScanning {
                        Spacer()
                        ProgressView("Escaneando pastas e músicas...")
                            .tint(Color(red: 0.22, green: 0.56, blue: 1.0))
                            .foregroundColor(.white.opacity(0.75))
                        Spacer()
                    } else if filteredFolders.isEmpty {
                        emptyStateView
                    } else {
                        List {
                            ForEach(filteredFolders) { folder in
                                NavigationLink {
                                    FolderTracksView(folder: folder, dismissLibrary: { dismiss() })
                                } label: {
                                    folderRow(folder)
                                }
                                .listRowBackground(Color(red: 0.08, green: 0.095, blue: 0.145))
                                .listRowSeparatorTint(Color.white.opacity(0.08))
                            }
                        }
                        .listStyle(.insetGrouped)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle("Pastas de Músicas")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Buscar pasta ou música...")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        library.scanAllSources()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(Color(red: 0.28, green: 0.62, blue: 1.0))
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fechar") { dismiss() }
                        .foregroundColor(.white)
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                FolderPicker { url in
                    library.selectRootFolder(url: url)
                }
            }
        }
    }

    private var folderHeaderBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.badge.gearshape")
                .font(.system(size: 22))
                .foregroundColor(Color(red: 0.24, green: 0.58, blue: 1.0))

            VStack(alignment: .leading, spacing: 2) {
                Text(library.rootFolderName ?? "Nenhuma pasta selecionada")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("\(library.folders.count) pasta(s) • \(library.totalTrackCount) música(s)")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.55))
            }

            Spacer()

            Button {
                showFolderPicker = true
            } label: {
                Text(library.rootFolderName == nil ? "Selecionar Pasta" : "Trocar")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(red: 0.15, green: 0.45, blue: 0.98))
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(Color(red: 0.08, green: 0.10, blue: 0.16))
        .overlay(
            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(height: 1),
            alignment: .bottom
        )
    }

    private func folderRow(_ folder: MusicFolder) -> some View {
        let isPlayingFromFolder = folder.tracks.contains(where: { $0.id == audio.currentTrack?.id })

        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11)
                    .fill(
                        isPlayingFromFolder
                        ? Color(red: 0.14, green: 0.45, blue: 1.0).opacity(0.28)
                        : Color(red: 0.15, green: 0.21, blue: 0.36).opacity(0.55)
                    )
                    .frame(width: 44, height: 44)

                Image(systemName: isPlayingFromFolder ? "folder.fill.badge.person.crop" : "folder.fill")
                    .font(.system(size: 20))
                    .foregroundColor(
                        isPlayingFromFolder
                        ? Color(red: 0.28, green: 0.64, blue: 1.0)
                        : Color(red: 0.42, green: 0.60, blue: 0.92)
                    )
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(folder.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(isPlayingFromFolder ? Color(red: 0.35, green: 0.68, blue: 1.0) : .white)
                    .lineLimit(1)

                Text("\(folder.trackCount) música\(folder.trackCount == 1 ? "" : "s")")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.52))
            }

            Spacer()

            if isPlayingFromFolder {
                Image(systemName: "waveform")
                    .foregroundColor(Color(red: 0.24, green: 0.60, blue: 1.0))
            }
        }
        .padding(.vertical, 4)
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 54))
                .foregroundColor(Color(red: 0.22, green: 0.56, blue: 1.0))

            Text("Selecione sua pasta de músicas")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)

            Text("Escolha a pasta onde o Sua Música / Safari salva seus CDs no iPhone (ex: Downloads). O PIGPLAYER vai listar todas as pastas e músicas automaticamente.")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.62))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                showFolderPicker = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                    Text("Selecionar Pasta no iPhone")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color(red: 0.14, green: 0.45, blue: 0.98))
                )
            }
            .buttonStyle(.plain)

            if let msg = library.statusMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundColor(.orange)
                    .padding(.horizontal, 24)
            }
            Spacer()
        }
    }
}

/// Lists all tracks inside a chosen music folder.
struct FolderTracksView: View {
    let folder: MusicFolder
    let dismissLibrary: () -> Void

    @EnvironmentObject var audio: AudioEngineManager
    @State private var searchText = ""

    private var filteredTracks: [Track] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return folder.tracks }
        return folder.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(query)
            || $0.artist.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.05, blue: 0.08).ignoresSafeArea()

            List {
                Section {
                    Button {
                        if let first = folder.tracks.first {
                            audio.play(track: first, inQueue: folder.tracks)
                            dismissLibrary()
                        }
                    } label: {
                        HStack {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 24))
                                .foregroundColor(Color(red: 0.24, green: 0.58, blue: 1.0))
                            Text("Tocar toda a pasta (\(folder.trackCount) faixas)")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(Color(red: 0.10, green: 0.15, blue: 0.26))
                }

                Section {
                    ForEach(Array(filteredTracks.enumerated()), id: \.element.id) { index, track in
                        let isCurrent = audio.currentTrack?.id == track.id
                        Button {
                            audio.play(track: track, inQueue: folder.tracks)
                            dismissLibrary()
                        } label: {
                            HStack(spacing: 12) {
                                Text(String(format: "%02d", index + 1))
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundColor(isCurrent ? Color(red: 0.25, green: 0.62, blue: 1.0) : .white.opacity(0.4))
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(track.title)
                                        .font(.system(size: 15, weight: isCurrent ? .bold : .semibold))
                                        .foregroundColor(isCurrent ? Color(red: 0.35, green: 0.68, blue: 1.0) : .white)
                                        .lineLimit(1)

                                    Text(track.artist.isEmpty ? folder.name : track.artist)
                                        .font(.system(size: 12))
                                        .foregroundColor(.white.opacity(0.5))
                                        .lineLimit(1)
                                }

                                Spacer()

                                if isCurrent {
                                    Image(systemName: audio.isPlaying ? "waveform" : "pause.fill")
                                        .foregroundColor(Color(red: 0.24, green: 0.60, blue: 1.0))
                                } else if track.duration > 0 {
                                    Text(TimeFormatterHelper.format(track.duration))
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(.white.opacity(0.42))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(
                            isCurrent
                            ? Color(red: 0.10, green: 0.16, blue: 0.28)
                            : Color(red: 0.08, green: 0.095, blue: 0.145)
                        )
                        .listRowSeparatorTint(Color.white.opacity(0.07))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
        .navigationTitle(folder.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Filtrar músicas nesta pasta...")
    }
}
