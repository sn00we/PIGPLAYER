import SwiftUI
import UIKit

/// Smart Playlist detail & management screen:
/// - Play / Shuffle / "+ Adicionar Músicas" (browse folders with multi-select)
/// - Move any track directly to 1st place (Top), Last place (Bottom), Up/Down, or Drag & Drop
/// - Rename, shuffle saved order, remove tracks, or delete playlist
struct PlaylistTracksView: View {
    let playlistID: String
    let backTitle: String
    let onTrackSelected: () -> Void

    init(playlistID: String, backTitle: String = "Pastas", onTrackSelected: @escaping () -> Void) {
        self.playlistID = playlistID
        self.backTitle = backTitle
        self.onTrackSelected = onTrackSelected
    }

    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager
    @Environment(\.dismiss) private var dismiss

    @State private var showFolderPickerSheet = false
    @State private var showRenameAlert = false
    @State private var renameText = ""
    @State private var editMode: EditMode = .inactive

    private var playlist: UserPlaylist? {
        library.playlists.first(where: { $0.id == playlistID })
    }

    var body: some View {
        let _ = audio.colorTheme
        let resolvedTracks = playlist.map { library.tracks(for: $0) } ?? []

        ZStack {
            PigTheme.bgCarbon.ignoresSafeArea()

            VStack(spacing: 0) {
                // Smart Top Action Deck (Play, Shuffle, + Adicionar por Pasta)
                headerActionDeck(tracks: resolvedTracks)

                if resolvedTracks.isEmpty {
                    emptyPlaylistState
                } else {
                    List {
                        Section {
                            ForEach(Array(resolvedTracks.enumerated()), id: \.element.id) { index, track in
                                playlistTrackRow(
                                    track: track,
                                    index: index,
                                    total: resolvedTracks.count,
                                    allTracks: resolvedTracks
                                )
                            }
                            .onDelete { offsets in
                                for i in offsets where i < resolvedTracks.count {
                                    library.removeTrack(resolvedTracks[i], from: playlistID)
                                }
                            }
                            .onMove { source, destination in
                                library.reorderPlaylistTracks(in: playlistID, from: source, to: destination)
                            }
                        } header: {
                            HStack {
                                Text("\(resolvedTracks.count) MÚSICA\(resolvedTracks.count == 1 ? "" : "S")")
                                Spacer()
                                if editMode == .active {
                                    Text("ARRASTE PARA REORDENAR")
                                        .foregroundColor(PigTheme.amberGlow)
                                } else {
                                    Text("TOQUE EM ⋯ PARA MOVER")
                                }
                            }
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(PigTheme.textMuted)
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .environment(\.editMode, $editMode)
                }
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
                        Text(backTitle)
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

            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 8) {
                    if !resolvedTracks.isEmpty {
                        Button {
                            withAnimation {
                                editMode = (editMode == .active) ? .inactive : .active
                            }
                        } label: {
                            Text(editMode == .active ? "Pronto" : "Ordenar")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(PigTheme.amberGlow)
                        }
                    }

                    Menu {
                        Button {
                            showFolderPickerSheet = true
                        } label: {
                            Label("Adicionar Músicas por Pasta", systemImage: "folder.badge.plus")
                        }

                        Button {
                            renameText = playlist?.name ?? ""
                            showRenameAlert = true
                        } label: {
                            Label("Renomear Playlist", systemImage: "pencil")
                        }

                        if resolvedTracks.count > 1 {
                            Button {
                                library.shufflePlaylistOrder(in: playlistID)
                            } label: {
                                Label("Embaralhar Ordem Salva", systemImage: "shuffle")
                            }
                        }

                        Divider()

                        Button(role: .destructive) {
                            library.deletePlaylist(id: playlistID)
                            dismiss()
                        } label: {
                            Label("Apagar Playlist", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle.fill")
                            .font(.system(size: 19))
                            .foregroundColor(PigTheme.amberGlow)
                    }
                }
            }
        }
        .sheet(isPresented: $showFolderPickerSheet) {
            PlaylistFolderPickerSheet(playlistID: playlistID)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .alert("Renomear Playlist", isPresented: $showRenameAlert) {
            TextField("Novo nome", text: $renameText)
            Button("Salvar") {
                library.renamePlaylist(playlistID, newName: renameText)
            }
            Button("Cancelar", role: .cancel) {}
        }
    }

    private func headerActionDeck(tracks: [Track]) -> some View {
        HStack(spacing: 8) {
            Button {
                guard let first = tracks.first else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                audio.play(track: first, inQueue: tracks)
                onTrackSelected()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .black))
                    Text("Tocar")
                        .font(.system(size: 12.5, weight: .black, design: .rounded))
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 11)
                        .fill(PigTheme.fireGradient)
                )
            }
            .buttonStyle(.plain)
            .disabled(tracks.isEmpty)
            .opacity(tracks.isEmpty ? 0.45 : 1.0)

            Button {
                guard !tracks.isEmpty else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                let shuffled = tracks.shuffled()
                if let first = shuffled.first {
                    audio.play(track: first, inQueue: shuffled)
                    onTrackSelected()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "shuffle")
                        .font(.system(size: 12, weight: .bold))
                    Text("Aleatório")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 11)
                        .fill(PigTheme.bgSurface)
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(PigTheme.borderSubtle, lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
            .disabled(tracks.isEmpty)
            .opacity(tracks.isEmpty ? 0.45 : 1.0)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showFolderPickerSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 13, weight: .bold))
                    Text("Adicionar")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                }
                .foregroundColor(PigTheme.amberGlow)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 11)
                        .fill(PigTheme.fireOrange.opacity(0.16))
                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(PigTheme.fireOrange.opacity(0.45), lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(PigTheme.bgElevated)
        .overlay(
            Rectangle().fill(PigTheme.borderSubtle).frame(height: 1),
            alignment: .bottom
        )
    }

    private func playlistTrackRow(track: Track, index: Int, total: Int, allTracks: [Track]) -> some View {
        let isCurrent = audio.currentTrack?.id == track.id
        return HStack(spacing: 10) {
            Button {
                audio.play(track: track, inQueue: allTracks)
                onTrackSelected()
            } label: {
                HStack(spacing: 10) {
                    Text(String(format: "%02d", index + 1))
                        .font(.system(size: 12, weight: .black, design: .monospaced))
                        .foregroundColor(index == 0 ? PigTheme.amberGlow : (isCurrent ? PigTheme.amberGlow : PigTheme.textMuted))
                        .frame(width: 24)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 14.5, weight: isCurrent ? .bold : .semibold))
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
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Quick Smart Ordering Menu per track (1st place, Last place, Up/Down, Play Next, Remove)
            if editMode == .inactive {
                Menu {
                    if index > 0 {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation {
                                library.moveTrackToTop(track.id, in: playlistID)
                            }
                        } label: {
                            Label("Mover para 1º lugar", systemImage: "arrow.up.to.line")
                        }

                        Button {
                            withAnimation {
                                library.moveTrack(track.id, offset: -1, in: playlistID)
                            }
                        } label: {
                            Label("Subir 1 posição", systemImage: "arrow.up")
                        }
                    }

                    if index < total - 1 {
                        Button {
                            withAnimation {
                                library.moveTrack(track.id, offset: 1, in: playlistID)
                            }
                        } label: {
                            Label("Descer 1 posição", systemImage: "arrow.down")
                        }

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation {
                                library.moveTrackToBottom(track.id, in: playlistID)
                            }
                        } label: {
                            Label("Mover para último lugar", systemImage: "arrow.down.to.line")
                        }
                    }

                    Divider()

                    Button {
                        audio.playNextInQueue(track)
                    } label: {
                        Label("Tocar a Seguir", systemImage: "text.insert")
                    }

                    Button {
                        library.toggleFavorite(track)
                    } label: {
                        Label(
                            library.isFavorite(track) ? "Remover das Favoritas" : "Favoritar",
                            systemImage: library.isFavorite(track) ? "heart.slash" : "heart.fill"
                        )
                    }

                    Divider()

                    Button(role: .destructive) {
                        withAnimation {
                            library.removeTrack(track, from: playlistID)
                        }
                    } label: {
                        Label("Remover da Playlist", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(PigTheme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.white.opacity(0.06)))
                }
            }
        }
        .padding(.vertical, 3)
        .listRowBackground(isCurrent ? PigTheme.fireOrange.opacity(0.16) : PigTheme.bgElevated)
        .listRowSeparatorTint(PigTheme.borderSubtle)
    }

    private var emptyPlaylistState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "music.note.list")
                .font(.system(size: 46))
                .foregroundStyle(PigTheme.fireGradient)
            Text("Playlist vazia")
                .font(.system(size: 17, weight: .heavy))
                .foregroundColor(.white)
            Text("Toque no botão abaixo para procurar suas pastas e escolher quantas músicas quiser adicionar aqui.")
                .font(.system(size: 13))
                .foregroundColor(PigTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            Button {
                showFolderPickerSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder.badge.plus")
                    Text("Procurar Pastas e Adicionar Músicas")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                }
                .foregroundColor(.black)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 13).fill(PigTheme.fireGradient))
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }
}

/// Smart "Adicionar à Playlist" sheet:
/// - Tap the right pill (`+ Add` / `✓`) to toggle the current track in/out immediately
/// - Tap the playlist itself to ENTER it and view/reorder/add more tracks from folders!
struct AddToPlaylistSheet: View {
    let track: Track
    var onTrackPlayed: () -> Void = {}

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
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "music.note")
                                .foregroundColor(PigTheme.amberGlow)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(track.folderName)
                                    .font(.system(size: 11.5))
                                    .foregroundColor(PigTheme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                    } header: {
                        Text("Música Selecionada")
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    Section("Criar nova playlist") {
                        HStack {
                            TextField("Ex: Churrasco, Viagem, Paredão...", text: $newName)
                                .foregroundColor(.white)
                            Button("Criar") {
                                let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return }
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                library.createPlaylist(name: trimmed, initialTrack: track)
                                newName = ""
                            }
                            .fontWeight(.black)
                            .foregroundColor(PigTheme.amberGlow)
                        }
                    }
                    .listRowBackground(PigTheme.bgElevated)

                    if !library.playlists.isEmpty {
                        Section {
                            ForEach(library.playlists) { pl in
                                let alreadyIn = pl.trackIDs.contains(track.id)
                                let count = library.tracks(for: pl).count

                                HStack(spacing: 10) {
                                    // Tapping the playlist opens it so the user can view/reorder/add more songs!
                                    NavigationLink {
                                        PlaylistTracksView(
                                            playlistID: pl.id,
                                            backTitle: "Playlists",
                                            onTrackSelected: {
                                                onTrackPlayed()
                                                dismiss()
                                            }
                                        )
                                    } label: {
                                        HStack(spacing: 10) {
                                            ZStack {
                                                RoundedRectangle(cornerRadius: 9)
                                                    .fill(PigTheme.fireOrange.opacity(0.18))
                                                    .frame(width: 36, height: 36)
                                                Image(systemName: "music.note.list")
                                                    .font(.system(size: 15, weight: .bold))
                                                    .foregroundColor(PigTheme.amberGlow)
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(pl.name)
                                                    .font(.system(size: 14.5, weight: .bold))
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                Text("\(count) música\(count == 1 ? "" : "s") • Toque para abrir")
                                                    .font(.system(size: 11))
                                                    .foregroundColor(PigTheme.textSecondary)
                                            }
                                        }
                                    }

                                    // Independent quick toggle button (+ Add / ✓ Added)
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        if alreadyIn {
                                            library.removeTrack(track, from: pl.id)
                                        } else {
                                            library.addTrack(track, to: pl.id)
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: alreadyIn ? "checkmark" : "plus")
                                                .font(.system(size: 11, weight: .black))
                                            Text(alreadyIn ? "Adicionada" : "Add")
                                                .font(.system(size: 11, weight: .black, design: .rounded))
                                        }
                                        .foregroundColor(alreadyIn ? .black : PigTheme.amberGlow)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(
                                            Capsule()
                                                .fill(alreadyIn ? AnyShapeStyle(PigTheme.fireGradient) : AnyShapeStyle(PigTheme.bgSurface))
                                                .overlay(
                                                    Capsule().stroke(alreadyIn ? Color.clear : PigTheme.fireOrange.opacity(0.5), lineWidth: 1)
                                                )
                                        )
                                    }
                                    .buttonStyle(.borderless)
                                }
                                .padding(.vertical, 2)
                                .listRowBackground(PigTheme.bgElevated)
                                .listRowSeparatorTint(PigTheme.borderSubtle)
                            }
                        } header: {
                            Text("Suas Playlists (toque na playlist para entrar)")
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Playlists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fechar") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundColor(PigTheme.amberGlow)
                }
            }
        }
        .tint(PigTheme.amberGlow)
    }
}

/// Smart Folder Browser with multi-select checkboxes so the user can browse any folder
/// on the iPhone and batch-add tracks directly into a playlist.
struct PlaylistFolderPickerSheet: View {
    let playlistID: String

    @EnvironmentObject var library: FolderLibraryManager
    @EnvironmentObject var audio: AudioEngineManager
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var selectedTrackIDs: Set<String> = []

    private var existingIDs: Set<String> {
        guard let pl = library.playlists.first(where: { $0.id == playlistID }) else { return [] }
        return Set(pl.trackIDs)
    }

    private var filteredFolders: [MusicFolder] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return library.folders }
        return library.folders.filter { folder in
            folder.name.localizedCaseInsensitiveContains(q)
            || folder.tracks.contains(where: { $0.title.localizedCaseInsensitiveContains(q) })
        }
    }

    var body: some View {
        let _ = audio.colorTheme

        NavigationStack {
            ZStack(alignment: .bottom) {
                PigTheme.bgCarbon.ignoresSafeArea()

                List {
                    ForEach(filteredFolders) { folder in
                        let selectedInFolder = folder.tracks.filter { selectedTrackIDs.contains($0.id) }.count
                        NavigationLink {
                            FolderMultiSelectTracksView(
                                folder: folder,
                                existingIDs: existingIDs,
                                selectedTrackIDs: $selectedTrackIDs,
                                onConfirmAdd: { commitSelectedTracks() }
                            )
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(PigTheme.bgSurface)
                                        .frame(width: 40, height: 40)
                                    Image(systemName: "folder.fill")
                                        .font(.system(size: 18))
                                        .foregroundColor(PigTheme.amberGlow)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(folder.name)
                                        .font(.system(size: 14.5, weight: .bold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text("\(folder.trackCount) música\(folder.trackCount == 1 ? "" : "s")")
                                        .font(.system(size: 12))
                                        .foregroundColor(PigTheme.textSecondary)
                                }
                                Spacer()
                                if selectedInFolder > 0 {
                                    Text("+\(selectedInFolder)")
                                        .font(.system(size: 11, weight: .black, design: .rounded))
                                        .foregroundColor(.black)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(PigTheme.fireGradient))
                                }
                            }
                            .padding(.vertical, 3)
                        }
                        .listRowBackground(PigTheme.bgElevated)
                        .listRowSeparatorTint(PigTheme.borderSubtle)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .padding(.bottom, selectedTrackIDs.isEmpty ? 0 : 72)

                // Floating Confirm Bar
                if !selectedTrackIDs.isEmpty {
                    confirmSelectionBar
                }
            }
            .navigationTitle("Escolher Pasta")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Buscar pasta ou música...")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fechar") { dismiss() }
                        .foregroundColor(PigTheme.amberGlow)
                }
            }
        }
        .tint(PigTheme.amberGlow)
    }

    private func commitSelectedTracks() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        var toAdd: [Track] = []
        for folder in library.folders {
            for track in folder.tracks where selectedTrackIDs.contains(track.id) {
                toAdd.append(track)
            }
        }
        _ = library.addTracks(toAdd, to: playlistID)
        dismiss()
    }

    private var confirmSelectionBar: some View {
        Button {
            commitSelectedTracks()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 17, weight: .black))
                Text("Adicionar \(selectedTrackIDs.count) música\(selectedTrackIDs.count == 1 ? "" : "s")")
                    .font(.system(size: 15, weight: .black, design: .rounded))
            }
            .foregroundColor(.black)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 15)
                    .fill(PigTheme.fireGradient)
                    .shadow(color: PigTheme.fireOrange.opacity(0.55), radius: 12, y: 4)
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
        .buttonStyle(.plain)
    }
}

/// Inside a folder while picking songs to add to a playlist: multi-select checkboxes + "Selecionar Todas".
private struct FolderMultiSelectTracksView: View {
    let folder: MusicFolder
    let existingIDs: Set<String>
    @Binding var selectedTrackIDs: Set<String>
    let onConfirmAdd: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    private var filteredTracks: [Track] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return folder.tracks }
        return folder.tracks.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    private var selectableIDs: [String] {
        filteredTracks.map(\.id).filter { !existingIDs.contains($0) }
    }

    private var allSelected: Bool {
        !selectableIDs.isEmpty && selectableIDs.allSatisfy { selectedTrackIDs.contains($0) }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            PigTheme.bgCarbon.ignoresSafeArea()

            List {
                if !selectableIDs.isEmpty {
                    Section {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if allSelected {
                                for id in selectableIDs { selectedTrackIDs.remove(id) }
                            } else {
                                for id in selectableIDs { selectedTrackIDs.insert(id) }
                            }
                        } label: {
                            HStack {
                                Image(systemName: allSelected ? "checkmark.circle.fill" : "circle.dashed")
                                    .font(.system(size: 20))
                                    .foregroundColor(PigTheme.amberGlow)
                                Text(allSelected ? "Desmarcar todas desta pasta" : "Selecionar todas desta pasta (\(selectableIDs.count))")
                                    .font(.system(size: 14, weight: .heavy))
                                    .foregroundColor(PigTheme.amberGlow)
                            }
                        }
                        .listRowBackground(PigTheme.fireOrange.opacity(0.14))
                    }
                }

                Section {
                    ForEach(filteredTracks) { track in
                        let alreadyInPlaylist = existingIDs.contains(track.id)
                        let isSelected = selectedTrackIDs.contains(track.id)

                        Button {
                            guard !alreadyInPlaylist else { return }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if isSelected {
                                selectedTrackIDs.remove(track.id)
                            } else {
                                selectedTrackIDs.insert(track.id)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: alreadyInPlaylist ? "checkmark.seal.fill" : (isSelected ? "checkmark.circle.fill" : "circle"))
                                    .font(.system(size: 21))
                                    .foregroundColor(
                                        alreadyInPlaylist
                                        ? .green
                                        : (isSelected ? PigTheme.amberGlow : PigTheme.textMuted)
                                    )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title)
                                        .font(.system(size: 14.5, weight: isSelected ? .bold : .semibold))
                                        .foregroundColor(alreadyInPlaylist ? PigTheme.textSecondary : .white)
                                        .lineLimit(1)
                                    Text(alreadyInPlaylist ? "Já está na playlist" : folder.name)
                                        .font(.system(size: 11))
                                        .foregroundColor(alreadyInPlaylist ? .green.opacity(0.8) : PigTheme.textSecondary)
                                }

                                Spacer()
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(isSelected ? PigTheme.fireOrange.opacity(0.16) : PigTheme.bgElevated)
                        .listRowSeparatorTint(PigTheme.borderSubtle)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .padding(.bottom, selectedTrackIDs.isEmpty ? 0 : 72)

            if !selectedTrackIDs.isEmpty {
                Button {
                    onConfirmAdd()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 17, weight: .black))
                        Text("Adicionar \(selectedTrackIDs.count) música\(selectedTrackIDs.count == 1 ? "" : "s")")
                            .font(.system(size: 15, weight: .black, design: .rounded))
                    }
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 15)
                            .fill(PigTheme.fireGradient)
                            .shadow(color: PigTheme.fireOrange.opacity(0.55), radius: 12, y: 4)
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle(folder.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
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
                            .overlay(Capsule().stroke(PigTheme.fireOrange.opacity(0.6), lineWidth: 1))
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .searchable(text: $searchText, prompt: "Filtrar músicas...")
    }
}
