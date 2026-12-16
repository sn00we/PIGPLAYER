import SwiftUI

/// Folder-first music browser styled in the original Carbon & Fire Orange theme.
/// Pick the iPhone root folder once, browse all nested CD/album folders, and tap any track to play.
struct MusicLibraryView: View {
    var onTrackSelected: () -> Void = {}

    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager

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
                PigTheme.bgCarbon.ignoresSafeArea()

                VStack(spacing: 0) {
                    folderHeaderBanner

                    if library.isScanning {
                        Spacer()
                        ProgressView("Escaneando pastas e músicas...")
                            .tint(PigTheme.fireOrange)
                            .foregroundColor(PigTheme.textSecondary)
                        Spacer()
                    } else if filteredFolders.isEmpty {
                        emptyStateView
                    } else {
                        List {
                            // Dedicated Favorites Collection at Top
                            if let favFolder = library.favoritesFolder, searchText.isEmpty {
                                Section {
                                    NavigationLink {
                                        FolderTracksView(folder: favFolder, onTrackSelected: onTrackSelected)
                                    } label: {
                                        HStack(spacing: 12) {
                                            ZStack {
                                                RoundedRectangle(cornerRadius: 11)
                                                    .fill(PigTheme.fireGradient)
                                                    .frame(width: 44, height: 44)
                                                Image(systemName: "heart.fill")
                                                    .font(.system(size: 20, weight: .bold))
                                                    .foregroundColor(.black)
                                            }
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text("Músicas Favoritas")
                                                    .font(.system(size: 15, weight: .heavy))
                                                    .foregroundColor(PigTheme.amberGlow)
                                                Text("\(favFolder.trackCount) favorita\(favFolder.trackCount == 1 ? "" : "s")")
                                                    .font(.system(size: 12, weight: .medium))
                                                    .foregroundColor(PigTheme.textSecondary)
                                            }
                                            Spacer()
                                        }
                                        .padding(.vertical, 4)
                                    }
                                    .listRowBackground(PigTheme.fireOrange.opacity(0.14))
                                }
                            }

                            Section {
                                ForEach(filteredFolders) { folder in
                                    NavigationLink {
                                        FolderTracksView(folder: folder, onTrackSelected: onTrackSelected)
                                    } label: {
                                        folderRow(folder)
                                    }
                                    .listRowBackground(PigTheme.bgElevated)
                                    .listRowSeparatorTint(PigTheme.borderSubtle)
                                }
                            }
                        }
                        .listStyle(.insetGrouped)
                        .scrollContentBackground(.hidden)
                        .refreshable {
                            await library.refreshAsync()
                        }
                    }
                }
            }
            .navigationTitle("Pastas de Músicas")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Buscar pasta ou música...")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        library.scanAllSources()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(PigTheme.amberGlow)
                    }
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                FolderPicker { url in
                    library.selectRootFolder(url: url)
                }
            }
        }
        .tint(PigTheme.amberGlow)
    }

    private var folderHeaderBanner: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(PigTheme.fireOrange.opacity(0.18))
                    .frame(width: 40, height: 40)
                Image(systemName: "folder.badge.gearshape")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(PigTheme.amberGlow)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(library.rootFolderName ?? "Nenhuma pasta selecionada")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("\(library.folders.count) pasta(s) • \(library.totalTrackCount) música(s)")
                    .font(.system(size: 12))
                    .foregroundColor(PigTheme.textSecondary)
            }

            Spacer()

            Button {
                showFolderPicker = true
            } label: {
                Text(library.rootFolderName == nil ? "Selecionar" : "Trocar")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .foregroundColor(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(PigTheme.fireGradient)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(PigTheme.bgElevated)
        .overlay(
            Rectangle().fill(PigTheme.borderSubtle).frame(height: 1),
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
                        ? PigTheme.fireOrange.opacity(0.24)
                        : PigTheme.bgSurface
                    )
                    .frame(width: 44, height: 44)

                Image(systemName: "folder.fill")
                    .font(.system(size: 20))
                    .foregroundColor(isPlayingFromFolder ? PigTheme.amberGlow : PigTheme.fireOrange.opacity(0.82))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(folder.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(isPlayingFromFolder ? PigTheme.amberGlow : .white)
                    .lineLimit(1)

                Text("\(folder.trackCount) música\(folder.trackCount == 1 ? "" : "s")")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(PigTheme.textSecondary)
            }

            Spacer()

            if isPlayingFromFolder {
                Image(systemName: "waveform")
                    .foregroundColor(PigTheme.amberGlow)
            }
        }
        .padding(.vertical, 4)
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                Circle()
                    .fill(PigTheme.fireOrange.opacity(0.14))
                    .frame(width: 96, height: 96)
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 42))
                    .foregroundStyle(PigTheme.fireGradient)
            }

            Text("Selecione sua pasta de músicas")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundColor(.white)

            Text("Escolha a pasta onde seus CDs/músicas baixadas do Sua Música ficam no iPhone. O PIGPLAYER lista todas as pastas e músicas automaticamente.")
                .font(.system(size: 13))
                .foregroundColor(PigTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                showFolderPicker = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                    Text("Selecionar Pasta no iPhone")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                }
                .foregroundColor(.black)
                .padding(.horizontal, 22)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(PigTheme.fireGradient)
                )
            }
            .buttonStyle(.plain)

            if let msg = library.statusMessage {
                Text(msg)
                    .font(.caption)
                    .foregroundColor(PigTheme.amberGlow)
                    .padding(.horizontal, 24)
            }
            Spacer()
        }
    }
}

/// Lists all tracks inside a chosen music folder.
struct FolderTracksView: View {
    let folder: MusicFolder
    let onTrackSelected: () -> Void

    @EnvironmentObject var library: FolderLibraryManager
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
            PigTheme.bgCarbon.ignoresSafeArea()

            List {
                Section {
                    Button {
                        if let first = folder.tracks.first {
                            audio.play(track: first, inQueue: folder.tracks)
                            onTrackSelected()
                        }
                    } label: {
                        HStack {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(PigTheme.fireGradient)
                            Text("Tocar toda a pasta (\(folder.trackCount) faixas)")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(PigTheme.fireOrange.opacity(0.16))
                }

                Section {
                    ForEach(Array(filteredTracks.enumerated()), id: \.element.id) { index, track in
                        let isCurrent = audio.currentTrack?.id == track.id
                        Button {
                            audio.play(track: track, inQueue: folder.tracks)
                            onTrackSelected()
                        } label: {
                            HStack(spacing: 12) {
                                Text(String(format: "%02d", index + 1))
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundColor(isCurrent ? PigTheme.amberGlow : PigTheme.textMuted)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(track.title)
                                        .font(.system(size: 15, weight: isCurrent ? .bold : .semibold))
                                        .foregroundColor(isCurrent ? PigTheme.amberGlow : .white)
                                        .lineLimit(1)

                                    Text(track.artist.isEmpty ? folder.name : track.artist)
                                        .font(.system(size: 12))
                                        .foregroundColor(PigTheme.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                if isCurrent {
                                    Image(systemName: audio.isPlaying ? "waveform" : "pause.fill")
                                        .foregroundColor(PigTheme.amberGlow)
                                } else if track.duration > 0 {
                                    Text(TimeFormatterHelper.format(track.duration))
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(PigTheme.textMuted)
                                }

                                Button {
                                    library.toggleFavorite(track)
                                } label: {
                                    Image(systemName: library.isFavorite(track) ? "heart.fill" : "heart")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(library.isFavorite(track) ? PigTheme.fireOrange : PigTheme.textMuted)
                                        .padding(.leading, 6)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(isCurrent ? PigTheme.fireOrange.opacity(0.16) : PigTheme.bgElevated)
                        .listRowSeparatorTint(PigTheme.borderSubtle)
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
