package com.pigplayer.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.CreateNewFolder
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.VerticalAlignBottom
import androidx.compose.material.icons.rounded.VerticalAlignTop
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.pigplayer.app.data.FolderLibraryRepository
import com.pigplayer.app.model.FolderSortMode
import com.pigplayer.app.model.MusicFolder
import com.pigplayer.app.model.Track
import com.pigplayer.app.model.UserPlaylist
import com.pigplayer.app.ui.theme.AppColorTheme
import com.pigplayer.app.ui.theme.PigColors

sealed interface LibraryViewTarget {
    data object Root : LibraryViewTarget
    data object Favorites : LibraryViewTarget
    data class Folder(val folderId: String) : LibraryViewTarget
    data class Playlist(val playlistId: String) : LibraryViewTarget
}

@Composable
fun LibraryAndPlaylistsScreen(
    folders: List<MusicFolder>,
    playlists: List<UserPlaylist>,
    favoriteIds: Set<String>,
    sortMode: FolderSortMode,
    isScanning: Boolean,
    hasTreeUri: Boolean,
    hasAudioPermission: Boolean,
    currentTrackId: String?,
    theme: AppColorTheme,
    library: FolderLibraryRepository,
    activeTarget: LibraryViewTarget,
    onChangeTarget: (LibraryViewTarget) -> Unit,
    onPickFolder: () -> Unit,
    onRequestAutoScan: () -> Unit,
    onRefreshFolders: () -> Unit,
    onToggleSortMode: () -> Unit,
    onPlayTrack: (Track, List<Track>) -> Unit,
    onPlayNext: (Track) -> Unit,
    onOpenAddToPlaylist: (Track) -> Unit,
    onShowToast: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    var searchQuery by remember { mutableStateOf("") }
    var showCreatePlaylistDialog by remember { mutableStateOf(false) }
    var newPlaylistName by remember { mutableStateOf("") }
    var renamePlaylistTarget by remember { mutableStateOf<UserPlaylist?>(null) }
    var renameInput by remember { mutableStateOf("") }
    var folderPickerPlaylistId by remember { mutableStateOf<String?>(null) }

    Column(
        modifier = modifier
            .fillMaxSize()
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        // Header Row (Prominent Back Button when inside a folder/playlist!)
        when (activeTarget) {
            LibraryViewTarget.Root -> {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("Pastas & Playlists", fontSize = 16.sp, fontWeight = FontWeight.Black, color = Color.White)
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        SmallPillButton(
                            text = "↕ ${sortMode.label}",
                            bg = PigColors.SurfaceElevated,
                            fg = theme.secondary,
                            onClick = onToggleSortMode
                        )
                        SmallPillButton(
                            text = "＋ Playlist",
                            bg = theme.primary.copy(alpha = 0.2f),
                            fg = theme.gold,
                            onClick = { newPlaylistName = ""; showCreatePlaylistDialog = true }
                        )
                    }
                }

                // Quick Folder Action Buttons (Refresh / Pick Root Folder / Auto Scan)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
                    Box(
                        modifier = Modifier
                            .weight(1.2f)
                            .height(38.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Brush.horizontalGradient(listOf(theme.primary, theme.secondary)))
                            .clickable(onClick = onRefreshFolders),
                        contentAlignment = Alignment.Center
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                            if (isScanning) {
                                CircularProgressIndicator(color = Color.Black, strokeWidth = 2.dp, modifier = Modifier.size(14.dp))
                            } else {
                                Icon(Icons.Rounded.Refresh, "Atualizar", tint = Color.Black, modifier = Modifier.size(16.dp))
                            }
                            Text("Atualizar Pastas", fontSize = 11.5.sp, fontWeight = FontWeight.Black, color = Color.Black)
                        }
                    }

                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height(38.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(PigColors.SurfaceElevated)
                            .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(12.dp))
                            .clickable(onClick = onPickFolder),
                        contentAlignment = Alignment.Center
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            Icon(Icons.Rounded.CreateNewFolder, "Escolher Pasta", tint = theme.secondary, modifier = Modifier.size(15.dp))
                            Text(if (hasTreeUri) "Trocar Pasta" else "Escolher Pasta", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                        }
                    }

                    if (!hasAudioPermission && !hasTreeUri) {
                        Box(
                            modifier = Modifier
                                .weight(0.95f)
                                .height(38.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(theme.primary.copy(alpha = 0.22f))
                                .border(1.dp, theme.primary.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
                                .clickable(onClick = onRequestAutoScan),
                            contentAlignment = Alignment.Center
                        ) {
                            Text("⚡ Auto-Scan", fontSize = 11.sp, fontWeight = FontWeight.Black, color = theme.gold)
                        }
                    }
                }
            }

            else -> {
                val title = when (activeTarget) {
                    LibraryViewTarget.Favorites -> "Favoritas ❤️"
                    is LibraryViewTarget.Folder -> folders.firstOrNull { it.id == activeTarget.folderId }?.name ?: "Pasta"
                    is LibraryViewTarget.Playlist -> playlists.firstOrNull { it.id == activeTarget.playlistId }?.name ?: "Playlist"
                    LibraryViewTarget.Root -> ""
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    // Prominent Back Button (same fix as iOS v2.3+ so it's impossible to miss!)
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(theme.primary.copy(alpha = 0.22f))
                            .border(1.dp, theme.primary.copy(alpha = 0.55f), RoundedCornerShape(999.dp))
                            .clickable { searchQuery = ""; onChangeTarget(LibraryViewTarget.Root) }
                            .padding(horizontal = 12.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, "Pastas", tint = theme.gold, modifier = Modifier.size(16.dp))
                        Text("Pastas", fontSize = 12.5.sp, fontWeight = FontWeight.Black, color = Color.White)
                    }
                    Text(
                        text = title,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Black,
                        color = Color.White,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    if (activeTarget is LibraryViewTarget.Playlist) {
                        val pl = playlists.firstOrNull { it.id == activeTarget.playlistId }
                        if (pl != null) {
                            IconButton(
                                onClick = { renamePlaylistTarget = pl; renameInput = pl.name },
                                modifier = Modifier.size(32.dp)
                            ) {
                                Icon(Icons.Rounded.Edit, "Renomear", tint = theme.secondary, modifier = Modifier.size(18.dp))
                            }
                            IconButton(
                                onClick = {
                                    library.deletePlaylist(pl.id)
                                    onChangeTarget(LibraryViewTarget.Root)
                                    onShowToast("Playlist apagada")
                                },
                                modifier = Modifier.size(32.dp)
                            ) {
                                Icon(Icons.Rounded.Delete, "Apagar", tint = PigColors.DangerRed, modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            }
        }

        // Search Bar
        OutlinedTextField(
            value = searchQuery,
            onValueChange = { searchQuery = it },
            placeholder = { Text("Buscar pasta ou música...", fontSize = 12.5.sp, color = PigColors.TextMuted) },
            singleLine = true,
            colors = OutlinedTextFieldDefaults.colors(
                focusedBorderColor = theme.primary,
                unfocusedBorderColor = PigColors.BorderSubtle,
                focusedTextColor = Color.White,
                unfocusedTextColor = Color.White,
                focusedContainerColor = PigColors.CardBottom,
                unfocusedContainerColor = PigColors.CardBottom
            ),
            shape = RoundedCornerShape(12.dp),
            modifier = Modifier
                .fillMaxWidth()
                .height(48.dp)
        )

        val q = searchQuery.trim().lowercase()

        when (activeTarget) {
            LibraryViewTarget.Root -> {
                val favCount = favoriteIds.size
                val filteredFolders = folders.filter { f ->
                    q.isEmpty() || f.name.lowercase().contains(q) || f.tracks.any { it.title.lowercase().contains(q) }
                }

                LazyColumn(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(7.dp)
                ) {
                    if (q.isEmpty() && favCount > 0) {
                        item(key = "fav_row") {
                            LibraryFolderRow(
                                badge = "♥",
                                title = "Favoritas",
                                subtitle = "$favCount música(s)",
                                accent = PigColors.DangerRed,
                                onClick = { searchQuery = ""; onChangeTarget(LibraryViewTarget.Favorites) }
                            )
                        }
                    }

                    if (playlists.isNotEmpty() && q.isEmpty()) {
                        item(key = "pl_header") {
                            Text(
                                "MINHAS PLAYLISTS (${playlists.size})",
                                fontSize = 10.5.sp,
                                fontWeight = FontWeight.ExtraBold,
                                color = PigColors.TextMuted,
                                modifier = Modifier.padding(top = 4.dp)
                            )
                        }
                        itemsIndexed(playlists, key = { _, pl -> "pl_${pl.id}" }) { _, pl ->
                            LibraryFolderRow(
                                badge = "♫",
                                title = pl.name,
                                subtitle = "${pl.trackIDs.size} música(s) • Toque para abrir",
                                accent = theme.secondary,
                                onClick = { searchQuery = ""; onChangeTarget(LibraryViewTarget.Playlist(pl.id)) }
                            )
                        }
                    }

                    item(key = "folders_header") {
                        Text(
                            "PASTAS DE MÚSICAS (${filteredFolders.size})",
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.ExtraBold,
                            color = PigColors.TextMuted,
                            modifier = Modifier.padding(top = 4.dp)
                        )
                    }

                    if (filteredFolders.isEmpty()) {
                        item(key = "empty_folders") {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(16.dp))
                                    .background(PigColors.CardTop)
                                    .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
                                    .padding(18.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Icon(Icons.Rounded.Folder, null, tint = theme.primary, modifier = Modifier.size(34.dp))
                                Text(
                                    text = "Nenhuma pasta carregada ainda",
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color.White
                                )
                                Text(
                                    text = "Toque em \"Escolher Pasta\" para selecionar sua pasta do Sua Música / Download / Pendrive, ou em \"⚡ Auto-Scan\" para achar automaticamente!",
                                    fontSize = 12.sp,
                                    color = PigColors.TextSecondary
                                )
                            }
                        }
                    } else {
                        itemsIndexed(filteredFolders, key = { _, f -> "folder_${f.id}" }) { _, folder ->
                            LibraryFolderRow(
                                badge = "📁",
                                title = folder.name,
                                subtitle = "${folder.trackCount} música(s)",
                                accent = theme.primary,
                                onClick = { searchQuery = ""; onChangeTarget(LibraryViewTarget.Folder(folder.id)) }
                            )
                        }
                    }
                }
            }

            LibraryViewTarget.Favorites -> {
                val favTracks = library.favoriteTracks().filter { q.isEmpty() || it.title.lowercase().contains(q) }
                TrackListSection(
                    tracks = favTracks,
                    currentTrackId = currentTrackId,
                    favoriteIds = favoriteIds,
                    theme = theme,
                    playlistId = null,
                    library = library,
                    onPlayTrack = { onPlayTrack(it, favTracks) },
                    onPlayNext = onPlayNext,
                    onOpenAddToPlaylist = onOpenAddToPlaylist,
                    onShowToast = onShowToast,
                    modifier = Modifier.weight(1f)
                )
            }

            is LibraryViewTarget.Folder -> {
                val folder = folders.firstOrNull { it.id == activeTarget.folderId }
                val tracks = (folder?.tracks ?: emptyList()).filter { q.isEmpty() || it.title.lowercase().contains(q) }
                TrackListSection(
                    tracks = tracks,
                    currentTrackId = currentTrackId,
                    favoriteIds = favoriteIds,
                    theme = theme,
                    playlistId = null,
                    library = library,
                    onPlayTrack = { onPlayTrack(it, folder?.tracks ?: tracks) },
                    onPlayNext = onPlayNext,
                    onOpenAddToPlaylist = onOpenAddToPlaylist,
                    onShowToast = onShowToast,
                    modifier = Modifier.weight(1f)
                )
            }

            is LibraryViewTarget.Playlist -> {
                val pl = playlists.firstOrNull { it.id == activeTarget.playlistId }
                val plTracks = if (pl != null) library.tracksForPlaylist(pl) else emptyList()
                val filtered = plTracks.filter { q.isEmpty() || it.title.lowercase().contains(q) }

                // Smart Playlist Action Deck: Tocar | Aleatório | 📁+ Pastas
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height(36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(Brush.horizontalGradient(listOf(theme.primary, theme.secondary)))
                            .clickable { if (plTracks.isNotEmpty()) onPlayTrack(plTracks.first(), plTracks) },
                        contentAlignment = Alignment.Center
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                            Icon(Icons.Rounded.PlayArrow, null, tint = Color.Black, modifier = Modifier.size(16.dp))
                            Text("Tocar", fontSize = 11.5.sp, fontWeight = FontWeight.Black, color = Color.Black)
                        }
                    }
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height(36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(PigColors.SurfaceElevated)
                            .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(10.dp))
                            .clickable {
                                if (plTracks.isNotEmpty()) {
                                    val sh = plTracks.shuffled()
                                    onPlayTrack(sh.first(), sh)
                                }
                            },
                        contentAlignment = Alignment.Center
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                            Icon(Icons.Rounded.Shuffle, null, tint = Color.White, modifier = Modifier.size(14.dp))
                            Text("Aleatório", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                        }
                    }
                    Box(
                        modifier = Modifier
                            .weight(1.25f)
                            .height(36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(theme.primary.copy(alpha = 0.2f))
                            .border(1.dp, theme.primary.copy(alpha = 0.55f), RoundedCornerShape(10.dp))
                            .clickable { if (pl != null) folderPickerPlaylistId = pl.id },
                        contentAlignment = Alignment.Center
                    ) {
                        Text("📁+ Pastas", fontSize = 11.5.sp, fontWeight = FontWeight.Black, color = theme.gold)
                    }
                }

                if (filtered.isEmpty()) {
                    Box(modifier = Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                        Text(
                            text = "Playlist vazia.\nToque em \"📁+ Pastas\" acima para escolher músicas!",
                            fontSize = 12.5.sp,
                            color = PigColors.TextSecondary
                        )
                    }
                } else {
                    TrackListSection(
                        tracks = filtered,
                        currentTrackId = currentTrackId,
                        favoriteIds = favoriteIds,
                        theme = theme,
                        playlistId = pl?.id,
                        library = library,
                        onPlayTrack = { onPlayTrack(it, plTracks) },
                        onPlayNext = onPlayNext,
                        onOpenAddToPlaylist = onOpenAddToPlaylist,
                        onShowToast = onShowToast,
                        modifier = Modifier.weight(1f)
                    )
                }
            }
        }
    }

    if (showCreatePlaylistDialog) {
        AlertDialog(
            onDismissRequest = { showCreatePlaylistDialog = false },
            containerColor = PigColors.CardTop,
            title = { Text("Nova Playlist", color = Color.White, fontWeight = FontWeight.Bold) },
            text = {
                OutlinedTextField(
                    value = newPlaylistName,
                    onValueChange = { newPlaylistName = it },
                    placeholder = { Text("Ex.: Paredão 2026, Churrasco", color = PigColors.TextMuted) },
                    singleLine = true
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    val created = library.createPlaylist(newPlaylistName)
                    if (created != null) {
                        onShowToast("Playlist \"${created.name}\" criada!")
                        onChangeTarget(LibraryViewTarget.Playlist(created.id))
                    }
                    showCreatePlaylistDialog = false
                }) { Text("Criar", color = theme.secondary, fontWeight = FontWeight.Bold) }
            },
            dismissButton = {
                TextButton(onClick = { showCreatePlaylistDialog = false }) { Text("Cancelar", color = PigColors.TextSecondary) }
            }
        )
    }

    renamePlaylistTarget?.let { target ->
        AlertDialog(
            onDismissRequest = { renamePlaylistTarget = null },
            containerColor = PigColors.CardTop,
            title = { Text("Renomear Playlist", color = Color.White, fontWeight = FontWeight.Bold) },
            text = {
                OutlinedTextField(
                    value = renameInput,
                    onValueChange = { renameInput = it },
                    singleLine = true
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    library.renamePlaylist(target.id, renameInput)
                    onShowToast("Playlist renomeada!")
                    renamePlaylistTarget = null
                }) { Text("Salvar", color = theme.secondary, fontWeight = FontWeight.Bold) }
            },
            dismissButton = {
                TextButton(onClick = { renamePlaylistTarget = null }) { Text("Cancelar", color = PigColors.TextSecondary) }
            }
        )
    }

    folderPickerPlaylistId?.let { plId ->
        val pl = playlists.firstOrNull { it.id == plId }
        if (pl != null) {
            PlaylistFolderPickerDialog(
                playlist = pl,
                folders = folders,
                theme = theme,
                onAddTracks = { selected ->
                    val added = library.addTracksToPlaylist(selected, pl.id)
                    onShowToast("+$added música(s) adicionada(s) em \"${pl.name}\"")
                    folderPickerPlaylistId = null
                },
                onDismiss = { folderPickerPlaylistId = null }
            )
        }
    }
}

@Composable
private fun LibraryFolderRow(
    badge: String,
    title: String,
    subtitle: String,
    accent: Color,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
            .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(accent.copy(alpha = 0.16f)),
            contentAlignment = Alignment.Center
        ) {
            Text(badge, fontSize = 16.sp, color = accent)
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(title, fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(subtitle, fontSize = 11.sp, color = PigColors.TextSecondary, maxLines = 1)
        }
        Text("›", fontSize = 20.sp, color = PigColors.TextMuted)
    }
}

@Composable
private fun TrackListSection(
    tracks: List<Track>,
    currentTrackId: String?,
    favoriteIds: Set<String>,
    theme: AppColorTheme,
    playlistId: String?,
    library: FolderLibraryRepository,
    onPlayTrack: (Track) -> Unit,
    onPlayNext: (Track) -> Unit,
    onOpenAddToPlaylist: (Track) -> Unit,
    onShowToast: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    LazyColumn(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        itemsIndexed(tracks, key = { idx, t -> "${t.id}_$idx" }) { idx, track ->
            val isCurrent = track.id == currentTrackId
            val isFav = track.id in favoriteIds
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(13.dp))
                    .background(if (isCurrent) theme.primary.copy(alpha = 0.16f) else PigColors.CardTop)
                    .border(1.dp, if (isCurrent) theme.primary.copy(alpha = 0.6f) else PigColors.BorderSubtle, RoundedCornerShape(13.dp))
                    .clickable { onPlayTrack(track) }
                    .padding(horizontal = 10.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Text(
                    text = "%02d".format(idx + 1),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Black,
                    color = if (isCurrent) theme.secondary else PigColors.TextMuted
                )
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = track.title,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (isCurrent) theme.gold else Color.White,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = "${track.artist} • ${track.fileExtension}",
                        fontSize = 11.sp,
                        color = PigColors.TextSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                if (playlistId != null) {
                    // Smart Playlist Reorder Buttons: Top | Up | Down | Bottom | Remove
                    Row(horizontalArrangement = Arrangement.spacedBy(1.dp)) {
                        IconButton(
                            onClick = { library.moveTrackToTop(track.id, playlistId); onShowToast("Movida para 1º lugar!") },
                            modifier = Modifier.size(28.dp)
                        ) { Icon(Icons.Rounded.VerticalAlignTop, "1º", tint = theme.gold, modifier = Modifier.size(16.dp)) }
                        IconButton(
                            onClick = { library.moveTrack(track.id, -1, playlistId) },
                            modifier = Modifier.size(28.dp)
                        ) { Icon(Icons.Rounded.ArrowUpward, "Subir", tint = PigColors.TextSecondary, modifier = Modifier.size(15.dp)) }
                        IconButton(
                            onClick = { library.moveTrack(track.id, 1, playlistId) },
                            modifier = Modifier.size(28.dp)
                        ) { Icon(Icons.Rounded.ArrowDownward, "Descer", tint = PigColors.TextSecondary, modifier = Modifier.size(15.dp)) }
                        IconButton(
                            onClick = { library.moveTrackToBottom(track.id, playlistId); onShowToast("Movida para último lugar!") },
                            modifier = Modifier.size(28.dp)
                        ) { Icon(Icons.Rounded.VerticalAlignBottom, "Último", tint = PigColors.TextSecondary, modifier = Modifier.size(16.dp)) }
                        IconButton(
                            onClick = { library.removeTrackFromPlaylist(track.id, playlistId) },
                            modifier = Modifier.size(28.dp)
                        ) { Icon(Icons.Rounded.Close, "Remover", tint = PigColors.DangerRed, modifier = Modifier.size(15.dp)) }
                    }
                } else {
                    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                        IconButton(onClick = { onOpenAddToPlaylist(track) }, modifier = Modifier.size(30.dp)) {
                            Icon(Icons.Rounded.Add, "Playlist", tint = theme.secondary, modifier = Modifier.size(18.dp))
                        }
                        IconButton(onClick = { onPlayNext(track) }, modifier = Modifier.size(30.dp)) {
                            Icon(Icons.AutoMirrored.Rounded.QueueMusic, "A Seguir", tint = PigColors.TextSecondary, modifier = Modifier.size(17.dp))
                        }
                        IconButton(onClick = { library.toggleFavorite(track.id) }, modifier = Modifier.size(30.dp)) {
                            Icon(
                                if (isFav) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                                "Favorito",
                                tint = if (isFav) PigColors.DangerRed else PigColors.TextMuted,
                                modifier = Modifier.size(17.dp)
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun AddToPlaylistDialog(
    track: Track,
    playlists: List<UserPlaylist>,
    theme: AppColorTheme,
    onCreatePlaylist: (String) -> Unit,
    onToggleTrack: (UserPlaylist) -> Unit,
    onOpenPlaylist: (UserPlaylist) -> Unit,
    onDismiss: () -> Unit
) {
    var newName by remember { mutableStateOf("") }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth(0.94f)
                .heightIn(max = 540.dp)
                .clip(RoundedCornerShape(22.dp))
                .background(PigColors.CardBottom)
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(22.dp))
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("Adicionar à Playlist", fontSize = 16.sp, fontWeight = FontWeight.Black, color = Color.White)
                    Text(track.title, fontSize = 11.5.sp, color = theme.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Text("Fechar", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = theme.secondary, modifier = Modifier.clickable(onClick = onDismiss))
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                OutlinedTextField(
                    value = newName,
                    onValueChange = { newName = it },
                    placeholder = { Text("Nova playlist...", fontSize = 12.sp, color = PigColors.TextMuted) },
                    singleLine = true,
                    modifier = Modifier.weight(1f)
                )
                Box(
                    modifier = Modifier
                        .height(48.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(theme.primary)
                        .clickable {
                            if (newName.isNotBlank()) {
                                onCreatePlaylist(newName.trim())
                                newName = ""
                            }
                        }
                        .padding(horizontal = 14.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text("Criar", fontSize = 12.5.sp, fontWeight = FontWeight.Black, color = Color.Black)
                }
            }

            if (playlists.isEmpty()) {
                Text("Crie sua primeira playlist acima!", fontSize = 12.5.sp, color = PigColors.TextSecondary, modifier = Modifier.padding(vertical = 18.dp))
            } else {
                LazyColumn(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                    itemsIndexed(playlists, key = { _, pl -> pl.id }) { _, pl ->
                        val added = track.id in pl.trackIDs
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(13.dp))
                                .background(PigColors.SurfaceElevated)
                                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(13.dp))
                                .clickable { onOpenPlaylist(pl) }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(pl.name, fontSize = 13.5.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                Text("${pl.trackIDs.size} música(s) • Toque para abrir", fontSize = 11.sp, color = PigColors.TextSecondary)
                            }
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(if (added) theme.primary else PigColors.CardTop)
                                    .border(1.dp, theme.primary.copy(alpha = 0.6f), RoundedCornerShape(999.dp))
                                    .clickable { onToggleTrack(pl) }
                                    .padding(horizontal = 10.dp, vertical = 6.dp)
                            ) {
                                Text(
                                    text = if (added) "✓ Adicionada" else "+ Add",
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Black,
                                    color = if (added) Color.Black else theme.gold
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun PlaylistFolderPickerDialog(
    playlist: UserPlaylist,
    folders: List<MusicFolder>,
    theme: AppColorTheme,
    onAddTracks: (List<Track>) -> Unit,
    onDismiss: () -> Unit
) {
    var activeFolder by remember { mutableStateOf<MusicFolder?>(null) }
    var search by remember { mutableStateOf("") }
    val selectedIds = remember { mutableStateListOf<String>() }
    val existingIds = remember(playlist) { playlist.trackIDs.toHashSet() }
    val allTracksLookup = remember(folders) { folders.flatMap { it.tracks }.associateBy { it.id } }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .heightIn(max = 600.dp)
                .clip(RoundedCornerShape(22.dp))
                .background(PigColors.CardBottom)
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(22.dp))
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (activeFolder != null) {
                        Text(
                            text = "← Pastas",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Black,
                            color = theme.gold,
                            modifier = Modifier.clickable { activeFolder = null; search = "" }
                        )
                    }
                    Text(
                        text = activeFolder?.name ?: "Escolher Pasta",
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Black,
                        color = Color.White,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                Text("Fechar", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = theme.secondary, modifier = Modifier.clickable(onClick = onDismiss))
            }

            OutlinedTextField(
                value = search,
                onValueChange = { search = it },
                placeholder = { Text("Buscar pasta ou música...", fontSize = 12.sp, color = PigColors.TextMuted) },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )

            val q = search.trim().lowercase()
            LazyColumn(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                val curFolder = activeFolder
                if (curFolder == null) {
                    val visFolders = folders.filter { f ->
                        q.isEmpty() || f.name.lowercase().contains(q) || f.tracks.any { it.title.lowercase().contains(q) }
                    }
                    itemsIndexed(visFolders, key = { _, f -> f.id }) { _, folder ->
                        val pickedCount = folder.tracks.count { it.id in selectedIds }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(PigColors.SurfaceElevated)
                                .clickable { activeFolder = folder; search = "" }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("📁 ${folder.name}", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Color.White)
                                Text("${folder.trackCount} música(s)", fontSize = 11.sp, color = PigColors.TextSecondary)
                            }
                            if (pickedCount > 0) {
                                Text("+$pickedCount", fontSize = 12.sp, fontWeight = FontWeight.Black, color = theme.gold)
                            } else {
                                Text("›", fontSize = 18.sp, color = PigColors.TextMuted)
                            }
                        }
                    }
                } else {
                    val visTracks = curFolder.tracks.filter { q.isEmpty() || it.title.lowercase().contains(q) }
                    val selectable = visTracks.filter { it.id !in existingIds }
                    if (selectable.isNotEmpty()) {
                        val allPicked = selectable.all { it.id in selectedIds }
                        item(key = "sel_all") {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(theme.primary.copy(alpha = 0.2f))
                                    .clickable {
                                        if (allPicked) selectable.forEach { selectedIds.remove(it.id) }
                                        else selectable.forEach { if (it.id !in selectedIds) selectedIds.add(it.id) }
                                    }
                                    .padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = if (allPicked) "✓ Desmarcar todas desta pasta" else "◎ Selecionar todas (${selectable.size})",
                                    fontSize = 12.5.sp,
                                    fontWeight = FontWeight.Black,
                                    color = theme.gold
                                )
                            }
                        }
                    }

                    itemsIndexed(visTracks, key = { idx, t -> "${t.id}_$idx" }) { _, track ->
                        val already = track.id in existingIds
                        val picked = track.id in selectedIds
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (picked) theme.primary.copy(alpha = 0.2f) else PigColors.SurfaceElevated)
                                .clickable(enabled = !already) {
                                    if (picked) selectedIds.remove(track.id) else selectedIds.add(track.id)
                                }
                                .padding(horizontal = 12.dp, vertical = 9.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text(
                                text = when {
                                    already -> "✓"
                                    picked -> "☑"
                                    else -> "☐"
                                },
                                fontSize = 16.sp,
                                color = when {
                                    already -> PigColors.StudioGreen
                                    picked -> theme.gold
                                    else -> PigColors.TextMuted
                                }
                            )
                            Column(modifier = Modifier.weight(1f)) {
                                Text(track.title, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(if (already) "Já está na playlist" else curFolder.name, fontSize = 11.sp, color = PigColors.TextSecondary)
                            }
                        }
                    }
                }
            }

            if (selectedIds.isNotEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(44.dp)
                        .clip(RoundedCornerShape(13.dp))
                        .background(Brush.horizontalGradient(listOf(theme.primary, theme.secondary)))
                        .clickable {
                            val tracksToAdd = selectedIds.mapNotNull { allTracksLookup[it] }
                            onAddTracks(tracksToAdd)
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Text("Adicionar ${selectedIds.size} música(s)", fontSize = 13.5.sp, fontWeight = FontWeight.Black, color = Color.Black)
                }
            }
        }
    }
}

@Composable
private fun SmallPillButton(
    text: String,
    bg: Color,
    fg: Color,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(bg)
            .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(999.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp)
    ) {
        Text(text, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = fg)
    }
}
