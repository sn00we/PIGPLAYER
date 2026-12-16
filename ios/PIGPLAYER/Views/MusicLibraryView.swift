import SwiftUI
import UIKit

/// Folder-first music browser styled in the original Carbon & Fire Orange theme.
/// Pick the iPhone root folder once, browse all nested CD/album folders, and tap any track to play.
struct MusicLibraryView: View {
    var onTrackSelected: () -> Void = {}

    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager

    @State private var showFolderPicker = false
    @State private var searchText = ""
    @State private var showNewPlaylistAlert = false
    @State private var newPlaylistName = ""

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
        let _ = audio.colorTheme

        NavigationStack {
            ZStack {
                PigTheme.bgCarbon.ignoresSafeArea()

                VStack(spacing: 0) {
                    folderHeaderBanner

                    if let summary = library.lastRefreshSummary {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.black)
                            Text(summary)
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundColor(.black)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .padding(.horizontal, 12)
                        .background(PigTheme.fireGradient)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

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

                            // Custom Playlists Section
                            if searchText.isEmpty {
                                Section {
                                    Button {
                                        newPlaylistName = ""
                                        showNewPlaylistAlert = true
                                    } label: {
                                        HStack(spacing: 12) {
                                            ZStack {
                                                RoundedRectangle(cornerRadius: 11)
                                                    .fill(PigTheme.fireOrange.opacity(0.20))
                                                    .frame(width: 40, height: 40)
                                                Image(systemName: "plus")
                                                    .font(.system(size: 18, weight: .black))
                                                    .foregroundColor(PigTheme.amberGlow)
                                            }
                                            Text("Nova Playlist")
                                                .font(.system(size: 14.5, weight: .heavy))
                                                .foregroundColor(PigTheme.amberGlow)
                                            Spacer()
                                        }
                                        .padding(.vertical, 2)
                                    }
                                    .listRowBackground(PigTheme.bgElevated)

                                    ForEach(library.playlists) { playlist in
                                        let resolvedTracks = library.tracks(for: playlist)
                                        NavigationLink {
                                            PlaylistTracksView(playlistID: playlist.id, onTrackSelected: onTrackSelected)
                                        } label: {
                                            HStack(spacing: 12) {
                                                ZStack {
                                                    RoundedRectangle(cornerRadius: 11)
                                                        .fill(PigTheme.bgSurface)
                                                        .frame(width: 40, height: 40)
                                                    Image(systemName: "music.note.list")
                                                        .font(.system(size: 17, weight: .bold))
                                                        .foregroundColor(PigTheme.amberGlow)
                                                }
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(playlist.name)
                                                        .font(.system(size: 15, weight: .bold))
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)
                                                    Text("\(resolvedTracks.count) música\(resolvedTracks.count == 1 ? "" : "s")")
                                                        .font(.system(size: 12))
                                                        .foregroundColor(PigTheme.textSecondary)
                                                }
                                                Spacer()
                                            }
                                            .padding(.vertical, 2)
                                        }
                                        .listRowBackground(PigTheme.bgElevated)
                                        .listRowSeparatorTint(PigTheme.borderSubtle)
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                library.deletePlaylist(playlist)
                                            } label: {
                                                Label("Apagar Playlist", systemImage: "trash")
                                            }
                                        }
                                    }
                                } header: {
                                    Text("Minhas Playlists")
                                        .foregroundColor(PigTheme.textSecondary)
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
                            } header: {
                                Text("Pastas no iPhone")
                                    .foregroundColor(PigTheme.textSecondary)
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
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(FolderSortMode.allCases) { mode in
                            Button {
                                library.sortMode = mode
                            } label: {
                                Label(
                                    mode.displayName,
                                    systemImage: library.sortMode == mode ? "checkmark" : "arrow.up.arrow.down"
                                )
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 12, weight: .bold))
                            Text(library.sortMode == .recentFirst ? "Recentes" : "A–Z")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundColor(PigTheme.amberGlow)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        library.refreshSavedRootFolder(showSummary: true)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(PigTheme.amberGlow)
                            .rotationEffect(.degrees(library.isRefreshing ? 360 : 0))
                            .animation(
                                library.isRefreshing
                                    ? .linear(duration: 0.7).repeatForever(autoreverses: false)
                                    : .default,
                                value: library.isRefreshing
                            )
                    }
                    .disabled(library.isRefreshing)
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                FolderPicker { url in
                    library.selectRootFolder(url: url)
                }
            }
            .alert("Nova Playlist", isPresented: $showNewPlaylistAlert) {
                TextField("Ex: Churrasco, Viagem, Paredão", text: $newPlaylistName)
                Button("Criar") {
                    library.createPlaylist(name: newPlaylistName)
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Crie uma playlist para misturar músicas de várias pastas diferentes.")
            }
        }
        .tint(PigTheme.amberGlow)
    }

    private var folderHeaderBanner: some View {
        VStack(spacing: 10) {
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

                if library.rootFolderName == nil {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Text("Selecionar")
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
            }

            // Dedicated 1-tap Refresh + Change Root Folder buttons once a root folder is set
            if library.rootFolderName != nil {
                HStack(spacing: 8) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        library.refreshSavedRootFolder(showSummary: true)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .black))
                                .rotationEffect(.degrees(library.isRefreshing ? 360 : 0))
                                .animation(
                                    library.isRefreshing
                                        ? .linear(duration: 0.7).repeatForever(autoreverses: false)
                                        : .default,
                                    value: library.isRefreshing
                                )
                            Text(library.isRefreshing ? "Atualizando..." : "Atualizar Pastas")
                                .font(.system(size: 12.5, weight: .black, design: .rounded))
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(PigTheme.fireGradient)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(library.isRefreshing)

                    Button {
                        showFolderPicker = true
                    } label: {
                        Text("Trocar Pasta")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(PigTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(PigTheme.bgSurface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(PigTheme.borderSubtle, lineWidth: 1)
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(PigTheme.bgElevated)
        .overlay(
            Rectangle().fill(PigTheme.borderSubtle).frame(height: 1),
            alignment: .bottom
        )
        .animation(.easeInOut(duration: 0.2), value: library.lastRefreshSummary)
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
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var trackForPlaylistSheet: Track?

    private var filteredTracks: [Track] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return folder.tracks }
        return folder.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(query)
            || $0.artist.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        let _ = audio.colorTheme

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
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    trackForPlaylistSheet = track
                                } label: {
                                    Image(systemName: "text.badge.plus")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(PigTheme.textSecondary)
                                        .padding(.leading, 4)
                                }
                                .buttonStyle(.plain)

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
                        .contextMenu {
                            Button {
                                audio.playNextInQueue(track)
                            } label: {
                                Label("Tocar a Seguir", systemImage: "text.insert")
                            }
                            Button {
                                trackForPlaylistSheet = track
                            } label: {
                                Label("Adicionar à Playlist", systemImage: "text.badge.plus")
                            }
                            Button {
                                library.toggleFavorite(track)
                            } label: {
                                Label(
                                    library.isFavorite(track) ? "Remover das Favoritas" : "Adicionar às Favoritas",
                                    systemImage: library.isFavorite(track) ? "heart.slash" : "heart.fill"
                                )
                            }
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
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dismiss()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .black))
                        Text("Pastas")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(PigTheme.fireOrange.opacity(0.24))
                            .overlay(
                                Capsule().stroke(PigTheme.fireOrange.opacity(0.6), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .searchable(text: $searchText, prompt: "Filtrar músicas nesta pasta...")
        .sheet(item: $trackForPlaylistSheet) { chosenTrack in
            AddToPlaylistSheet(track: chosenTrack)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }
}

/// Detail screen for a user-created custom playlist, supporting playback and removing tracks.
struct PlaylistTracksView: View {
    let playlistID: String
    let onTrackSelected: () -> Void

    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager
    @Environment(\.dismiss) private var dismiss

    private var playlist: UserPlaylist? {
        library.playlists.first(where: { $0.id == playlistID })
    }

    var body: some View {
        let _ = audio.colorTheme
        let resolvedTracks = playlist.map { library.tracks(for: $0) } ?? []

        ZStack {
            PigTheme.bgCarbon.ignoresSafeArea()

            if resolvedTracks.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 44))
                        .foregroundColor(PigTheme.textMuted)
                    Text("Playlist vazia")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    Text("Abra qualquer pasta de músicas e toque no botão + ao lado da faixa para adicionar aqui.")
                        .font(.caption)
                        .foregroundColor(PigTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }
            } else {
                List {
                    Section {
                        Button {
                            if let first = resolvedTracks.first {
                                audio.play(track: first, inQueue: resolvedTracks)
                                onTrackSelected()
                            }
                        } label: {
                            HStack {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 24))
                                    .foregroundStyle(PigTheme.fireGradient)
                                Text("Tocar Playlist (\(resolvedTracks.count) faixas)")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(PigTheme.fireOrange.opacity(0.16))
                    }

                    Section {
                        ForEach(Array(resolvedTracks.enumerated()), id: \.element.id) { index, track in
                            let isCurrent = audio.currentTrack?.id == track.id
                            Button {
                                audio.play(track: track, inQueue: resolvedTracks)
                                onTrackSelected()
                            } label: {
                                HStack(spacing: 12) {
                                    Text(String(format: "%02d", index + 1))
                                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                                        .foregroundColor(isCurrent ? PigTheme.amberGlow : PigTheme.textMuted)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(track.title)
                                            .font(.system(size: 15, weight: isCurrent ? .bold : .semibold))
                                            .foregroundColor(isCurrent ? PigTheme.amberGlow : .white)
                                            .lineLimit(1)
                                        Text(track.folderName)
                                            .font(.system(size: 11.5))
                                            .foregroundColor(PigTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if isCurrent {
                                        Image(systemName: audio.isPlaying ? "waveform" : "pause.fill")
                                            .foregroundColor(PigTheme.amberGlow)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(isCurrent ? PigTheme.fireOrange.opacity(0.16) : PigTheme.bgElevated)
                            .listRowSeparatorTint(PigTheme.borderSubtle)
                        }
                        .onDelete { offsets in
                            for i in offsets where i < resolvedTracks.count {
                                library.removeTrack(resolvedTracks[i], from: playlistID)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle(playlist?.name ?? "Playlist")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dismiss()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .black))
                        Text("Pastas")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(PigTheme.fireOrange.opacity(0.24))
                            .overlay(
                                Capsule().stroke(PigTheme.fireOrange.opacity(0.6), lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Quick picker sheet to add any track to an existing or newly created custom playlist.
struct AddToPlaylistSheet: View {
    let track: Track

    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager
    @Environment(\.dismiss) private var dismiss

    @State private var newName = ""

    var body: some View {
        let _ = audio.colorTheme
        NavigationStack {
            ZStack {
                PigTheme.bgCarbon.ignoresSafeArea()

                List {
                    Section("Criar nova playlist com esta música") {
                        HStack {
                            TextField("Ex: Churrasco, Viagem...", text: $newName)
                                .foregroundColor(.white)
                            Button("Criar") {
                                let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return }
                                library.createPlaylist(name: trimmed, initialTrack: track)
                                dismiss()
                            }
                            .fontWeight(.bold)
                            .foregroundColor(PigTheme.amberGlow)
                        }
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    if !library.playlists.isEmpty {
                        Section("Adicionar em playlist existente") {
                            ForEach(library.playlists) { pl in
                                let alreadyIn = pl.trackIDs.contains(track.id)
                                Button {
                                    _ = library.addTrack(track, to: pl.id)
                                    dismiss()
                                } label: {
                                    HStack {
                                        Image(systemName: "music.note.list")
                                            .foregroundColor(PigTheme.amberGlow)
                                        Text(pl.name)
                                            .foregroundColor(.white)
                                        Spacer()
                                        if alreadyIn {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(.green)
                                        } else {
                                            Text("\(pl.trackIDs.count)")
                                                .foregroundColor(PigTheme.textSecondary)
                                        }
                                    }
                                }
                                .listRowBackground(PigTheme.bgElevated)
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Adicionar à Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fechar") { dismiss() }
                        .foregroundColor(PigTheme.amberGlow)
                }
            }
        }
        .tint(PigTheme.amberGlow)
    }
}
