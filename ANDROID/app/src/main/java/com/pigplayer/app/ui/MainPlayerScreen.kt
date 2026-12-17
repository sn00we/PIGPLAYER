package com.pigplayer.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.PlaylistAdd
import androidx.compose.material.icons.automirrored.rounded.QueueMusic
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Equalizer
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Folder
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.RepeatOne
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Shuffle
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.util.UnstableApi
import com.pigplayer.app.audio.MeterUiState
import com.pigplayer.app.audio.PigAudioEngine
import com.pigplayer.app.audio.PlayerUiState
import com.pigplayer.app.data.FolderLibraryRepository
import com.pigplayer.app.data.WiFiTransferServer
import com.pigplayer.app.model.RepeatMode
import com.pigplayer.app.model.TimeFormatter
import com.pigplayer.app.model.Track
import com.pigplayer.app.ui.components.AcousticEmblemVisualizer
import com.pigplayer.app.ui.components.HorizontalVUMeterCard
import com.pigplayer.app.ui.components.ProVolumeDeck
import com.pigplayer.app.ui.components.SpectrumFFTVisualizer
import com.pigplayer.app.ui.screens.AddToPlaylistDialog
import com.pigplayer.app.ui.screens.EqualizerScreen
import com.pigplayer.app.ui.screens.LibraryAndPlaylistsScreen
import com.pigplayer.app.ui.screens.LibraryViewTarget
import com.pigplayer.app.ui.screens.QueueDialog
import com.pigplayer.app.ui.screens.SettingsScreen
import com.pigplayer.app.ui.theme.PigColors

enum class PigTab(val label: String, val icon: ImageVector) {
    PLAYER("Player", Icons.Rounded.GraphicEq),
    FOLDERS("Pastas", Icons.Rounded.Folder),
    EQ("EQ", Icons.Rounded.Equalizer),
    CONFIG("Config", Icons.Rounded.Settings)
}

@UnstableApi
@Composable
fun MainPlayerScreen(
    engine: PigAudioEngine,
    library: FolderLibraryRepository,
    wifiServer: WiFiTransferServer,
    onPickFolder: () -> Unit,
    onRequestAutoScan: () -> Unit
) {
    val state by engine.uiState.collectAsState()
    val meters by engine.meterState.collectAsState()
    val folders by library.folders.collectAsState()
    val playlists by library.playlists.collectAsState()
    val favoriteIds by library.favoriteIds.collectAsState()
    val sortMode by library.sortMode.collectAsState()
    val isScanning by library.isScanning.collectAsState()
    val selectedTreeUri by library.selectedTreeUri.collectAsState()
    val wifiRunning by wifiServer.isRunning.collectAsState()
    val wifiUrl by wifiServer.serverUrl.collectAsState()
    val wifiUploaded by wifiServer.uploadedCount.collectAsState()

    var activeTab by remember { mutableStateOf(PigTab.PLAYER) }
    var tabletSideTab by remember { mutableStateOf(PigTab.FOLDERS) }
    var libraryTarget by remember { mutableStateOf<LibraryViewTarget>(LibraryViewTarget.Root) }
    var showQueueDialog by remember { mutableStateOf(false) }
    var trackForPlaylistDialog by remember { mutableStateOf<Track?>(null) }

    val theme = state.colorTheme

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            .background(PigColors.Background)
            .statusBarsPadding()
            .navigationBarsPadding()
    ) {
        val isTabletOrLandscapeConsole = maxWidth >= 700.dp

        Column(modifier = Modifier.fillMaxSize()) {
            // Top Status Bar
            TopHeaderBar(
                state = state,
                isTablet = isTabletOrLandscapeConsole,
                onTapEq = {
                    if (isTabletOrLandscapeConsole) tabletSideTab = PigTab.EQ
                    else activeTab = PigTab.EQ
                },
                onTapSleep = {
                    if (isTabletOrLandscapeConsole) tabletSideTab = PigTab.CONFIG
                    else activeTab = PigTab.CONFIG
                }
            )

            if (isTabletOrLandscapeConsole) {
                // TABLET / CAR HEAD-UNIT SPLIT-CONSOLE MODE
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    // Left Side Panel (~42%): Pastas / EQ / Config always accessible while Player stays live!
                    Column(
                        modifier = Modifier
                            .weight(0.43f)
                            .fillMaxHeight()
                            .clip(RoundedCornerShape(20.dp))
                            .background(Color(0xFF0E0E13))
                            .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(20.dp))
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(8.dp),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            listOf(PigTab.FOLDERS, PigTab.EQ, PigTab.CONFIG).forEach { tab ->
                                val selected = tabletSideTab == tab
                                Box(
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(36.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(if (selected) theme.primary else PigColors.SurfaceElevated)
                                        .clickable { tabletSideTab = tab },
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = tab.label,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Black,
                                        color = if (selected) Color.Black else Color.White
                                    )
                                }
                            }
                        }

                        when (tabletSideTab) {
                            PigTab.FOLDERS, PigTab.PLAYER -> LibraryAndPlaylistsScreen(
                                folders = folders,
                                playlists = playlists,
                                favoriteIds = favoriteIds,
                                sortMode = sortMode,
                                isScanning = isScanning,
                                hasTreeUri = !selectedTreeUri.isNullOrBlank(),
                                hasAudioPermission = library.hasAudioReadPermission(),
                                currentTrackId = state.currentTrack?.id,
                                theme = theme,
                                library = library,
                                activeTarget = libraryTarget,
                                onChangeTarget = { libraryTarget = it },
                                onPickFolder = onPickFolder,
                                onRequestAutoScan = onRequestAutoScan,
                                onRefreshFolders = { library.refreshFolders() },
                                onToggleSortMode = { library.toggleSortMode() },
                                onPlayTrack = { t, q -> engine.play(t, q) },
                                onPlayNext = { engine.playNextInQueue(it) },
                                onOpenAddToPlaylist = { trackForPlaylistDialog = it },
                                onShowToast = { engine.showToast(it) },
                                modifier = Modifier.weight(1f)
                            )

                            PigTab.EQ -> EqualizerScreen(
                                state = state,
                                onSetEqEnabled = engine::setEqEnabled,
                                onApplyFlat = engine::applyFlat,
                                onToggleLoudness = { engine.setLoudness(!state.loudnessEnabled) },
                                onApplyPreset = engine::applyPreset,
                                onApplyCustomPreset = engine::applyCustomPreset,
                                onSaveCustomPreset = engine::saveCustomPreset,
                                onDeleteCustomPreset = engine::deleteCustomPreset,
                                onBandGainChange = engine::setBandGain,
                                onBassBoostChange = engine::setBassBoost,
                                onReverbModeChange = engine::setLiveReverbMode,
                                onReverbMixChange = engine::setLiveReverbMix,
                                onAntiClipChange = engine::setAntiClip,
                                modifier = Modifier.weight(1f)
                            )

                            PigTab.CONFIG -> SettingsScreen(
                                state = state,
                                wifiRunning = wifiRunning,
                                wifiUrl = wifiUrl,
                                wifiUploadedCount = wifiUploaded,
                                onSelectTheme = engine::setColorTheme,
                                onSelectVuStyle = engine::setVuStyle,
                                onSetVuCustomColors = engine::setVuCustomColors,
                                onSetShowFFT = engine::setShowSpectrumFFT,
                                onSelectFftStyle = engine::setFftStyle,
                                onSetFftCustomColors = engine::setFftCustomColors,
                                onSetShowMiniPlayer = engine::setShowMiniPlayer,
                                onSetSubsonicFilter = engine::setSubsonicFilter,
                                onSetKeepScreenAwake = engine::setKeepScreenAwake,
                                onSetSleepTimer = engine::setSleepTimerMinutes,
                                onToggleWifiServer = { wifiServer.toggle() },
                                modifier = Modifier.weight(1f)
                            )
                        }
                    }

                    // Right Main Console (~57%): Always visible Pro Player Deck!
                    PlayerDeckContent(
                        state = state,
                        meters = meters,
                        isFavorite = state.currentTrack?.id?.let { it in favoriteIds } == true,
                        vuSegments = 34,
                        onToggleFavorite = { state.currentTrack?.let { library.toggleFavorite(it.id) } },
                        onOpenAddToPlaylist = { state.currentTrack?.let { trackForPlaylistDialog = it } },
                        onOpenQueue = { showQueueDialog = true },
                        onOpenFolders = { tabletSideTab = PigTab.FOLDERS },
                        onSwitchFolder = engine::switchFolder,
                        onSeek = engine::seekTo,
                        onToggleShuffle = engine::toggleShuffle,
                        onPrevious = engine::previousTrack,
                        onTogglePlayPause = engine::togglePlayPause,
                        onNext = engine::nextTrack,
                        onCycleRepeat = engine::cycleRepeatMode,
                        onVolumeChange = engine::setVolumePercent,
                        onToggleMute = engine::toggleMute,
                        onMaxVolume = engine::setMaxVolume,
                        modifier = Modifier
                            .weight(0.57f)
                            .fillMaxHeight()
                    )
                }
            } else {
                // PHONE PORTRAIT MODE (4-Tab Floating Dock + Optional Mini-Player)
                Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                    when (activeTab) {
                        PigTab.PLAYER -> PlayerDeckContent(
                            state = state,
                            meters = meters,
                            isFavorite = state.currentTrack?.id?.let { it in favoriteIds } == true,
                            vuSegments = 26,
                            onToggleFavorite = { state.currentTrack?.let { library.toggleFavorite(it.id) } },
                            onOpenAddToPlaylist = { state.currentTrack?.let { trackForPlaylistDialog = it } },
                            onOpenQueue = { showQueueDialog = true },
                            onOpenFolders = { activeTab = PigTab.FOLDERS },
                            onSwitchFolder = engine::switchFolder,
                            onSeek = engine::seekTo,
                            onToggleShuffle = engine::toggleShuffle,
                            onPrevious = engine::previousTrack,
                            onTogglePlayPause = engine::togglePlayPause,
                            onNext = engine::nextTrack,
                            onCycleRepeat = engine::cycleRepeatMode,
                            onVolumeChange = engine::setVolumePercent,
                            onToggleMute = engine::toggleMute,
                            onMaxVolume = engine::setMaxVolume,
                            modifier = Modifier.fillMaxSize()
                        )

                        PigTab.FOLDERS -> LibraryAndPlaylistsScreen(
                            folders = folders,
                            playlists = playlists,
                            favoriteIds = favoriteIds,
                            sortMode = sortMode,
                            isScanning = isScanning,
                            hasTreeUri = !selectedTreeUri.isNullOrBlank(),
                            hasAudioPermission = library.hasAudioReadPermission(),
                            currentTrackId = state.currentTrack?.id,
                            theme = theme,
                            library = library,
                            activeTarget = libraryTarget,
                            onChangeTarget = { libraryTarget = it },
                            onPickFolder = onPickFolder,
                            onRequestAutoScan = onRequestAutoScan,
                            onRefreshFolders = { library.refreshFolders() },
                            onToggleSortMode = { library.toggleSortMode() },
                            onPlayTrack = { t, q ->
                                engine.play(t, q)
                                activeTab = PigTab.PLAYER
                            },
                            onPlayNext = { engine.playNextInQueue(it) },
                            onOpenAddToPlaylist = { trackForPlaylistDialog = it },
                            onShowToast = { engine.showToast(it) },
                            modifier = Modifier.fillMaxSize()
                        )

                        PigTab.EQ -> EqualizerScreen(
                            state = state,
                            onSetEqEnabled = engine::setEqEnabled,
                            onApplyFlat = engine::applyFlat,
                            onToggleLoudness = { engine.setLoudness(!state.loudnessEnabled) },
                            onApplyPreset = engine::applyPreset,
                            onApplyCustomPreset = engine::applyCustomPreset,
                            onSaveCustomPreset = engine::saveCustomPreset,
                            onDeleteCustomPreset = engine::deleteCustomPreset,
                            onBandGainChange = engine::setBandGain,
                            onBassBoostChange = engine::setBassBoost,
                            onReverbModeChange = engine::setLiveReverbMode,
                            onReverbMixChange = engine::setLiveReverbMix,
                            onAntiClipChange = engine::setAntiClip,
                            modifier = Modifier.fillMaxSize()
                        )

                        PigTab.CONFIG -> SettingsScreen(
                            state = state,
                            wifiRunning = wifiRunning,
                            wifiUrl = wifiUrl,
                            wifiUploadedCount = wifiUploaded,
                            onSelectTheme = engine::setColorTheme,
                            onSelectVuStyle = engine::setVuStyle,
                            onSetVuCustomColors = engine::setVuCustomColors,
                            onSetShowFFT = engine::setShowSpectrumFFT,
                            onSelectFftStyle = engine::setFftStyle,
                            onSetFftCustomColors = engine::setFftCustomColors,
                            onSetShowMiniPlayer = engine::setShowMiniPlayer,
                            onSetSubsonicFilter = engine::setSubsonicFilter,
                            onSetKeepScreenAwake = engine::setKeepScreenAwake,
                            onSetSleepTimer = engine::setSleepTimerMinutes,
                            onToggleWifiServer = { wifiServer.toggle() },
                            modifier = Modifier.fillMaxSize()
                        )
                    }
                }

                // Optional Mini-Player (OFF by default in Config)
                if (state.showMiniPlayer && activeTab != PigTab.PLAYER && state.currentTrack != null) {
                    val cur = state.currentTrack!!
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 4.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(Brush.horizontalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
                            .border(1.dp, theme.primary.copy(alpha = 0.45f), RoundedCornerShape(14.dp))
                            .clickable { activeTab = PigTab.PLAYER }
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(cur.title, fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(cur.folderName, fontSize = 10.5.sp, color = theme.secondary, maxLines = 1)
                        }
                        IconButton(onClick = engine::togglePlayPause, modifier = Modifier.size(34.dp)) {
                            Icon(if (state.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, "Play", tint = Color.White)
                        }
                        IconButton(onClick = engine::nextTrack, modifier = Modifier.size(34.dp)) {
                            Icon(Icons.Rounded.SkipNext, "Próxima", tint = theme.gold)
                        }
                    }
                }

                // Floating 4-Tab Bottom Dock
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 8.dp)
                        .clip(RoundedCornerShape(18.dp))
                        .background(Color(0xFF131318))
                        .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(18.dp))
                        .padding(horizontal = 6.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.SpaceEvenly
                ) {
                    PigTab.entries.forEach { tab ->
                        val selected = activeTab == tab
                        Column(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (selected) theme.primary.copy(alpha = 0.18f) else Color.Transparent)
                                .clickable { activeTab = tab }
                                .padding(vertical = 6.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            Icon(
                                imageVector = tab.icon,
                                contentDescription = tab.label,
                                tint = if (selected) theme.secondary else PigColors.TextMuted,
                                modifier = Modifier.size(20.dp)
                            )
                            Text(
                                text = tab.label,
                                fontSize = 10.sp,
                                fontWeight = if (selected) FontWeight.Black else FontWeight.Bold,
                                color = if (selected) theme.gold else PigColors.TextMuted
                            )
                        }
                    }
                }
            }
        }

        // Top Floating Toast Banner
        state.toastMessage?.let { msg ->
            Box(
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .padding(top = 54.dp)
                    .clip(RoundedCornerShape(999.dp))
                    .background(theme.primary)
                    .padding(horizontal = 16.dp, vertical = 8.dp)
            ) {
                Text(msg, fontSize = 12.sp, fontWeight = FontWeight.Black, color = Color.Black)
            }
        }
    }

    if (showQueueDialog) {
        QueueDialog(
            queue = state.queue,
            currentIndex = state.currentIndex,
            theme = theme,
            onJumpTo = { engine.jumpToQueueIndex(it); showQueueDialog = false },
            onMove = engine::moveInQueue,
            onRemove = engine::removeFromQueue,
            onDismiss = { showQueueDialog = false }
        )
    }

    trackForPlaylistDialog?.let { targetTrack ->
        AddToPlaylistDialog(
            track = targetTrack,
            playlists = playlists,
            theme = theme,
            onCreatePlaylist = { name ->
                val created = library.createPlaylist(name, targetTrack)
                if (created != null) engine.showToast("Playlist \"${created.name}\" criada!")
            },
            onToggleTrack = { pl ->
                val added = library.toggleTrackInPlaylist(targetTrack, pl.id)
                engine.showToast(if (added) "Adicionada em \"${pl.name}\"" else "Removida de \"${pl.name}\"")
            },
            onOpenPlaylist = { pl ->
                trackForPlaylistDialog = null
                libraryTarget = LibraryViewTarget.Playlist(pl.id)
                activeTab = PigTab.FOLDERS
                tabletSideTab = PigTab.FOLDERS
            },
            onDismiss = { trackForPlaylistDialog = null }
        )
    }
}

@Composable
private fun TopHeaderBar(
    state: PlayerUiState,
    isTablet: Boolean,
    onTapEq: () -> Unit,
    onTapSleep: () -> Unit
) {
    val theme = state.colorTheme
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            Box(
                modifier = Modifier
                    .size(9.dp)
                    .clip(CircleShape)
                    .background(theme.primary)
            )
            Text("PIG", fontSize = 18.sp, fontWeight = FontWeight.Black, letterSpacing = 1.2.sp, color = Color.White)
            Text("PLAYER", fontSize = 18.sp, fontWeight = FontWeight.Black, letterSpacing = 1.2.sp, color = theme.primary)
            if (isTablet) {
                Text(
                    "CONSOLE",
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Black,
                    color = theme.gold,
                    modifier = Modifier
                        .padding(start = 4.dp)
                        .clip(RoundedCornerShape(6.dp))
                        .background(theme.primary.copy(alpha = 0.2f))
                        .padding(horizontal = 6.dp, vertical = 2.dp)
                )
            }
        }

        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            if (state.sleepRemainingSeconds > 0) {
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(theme.primary.copy(alpha = 0.22f))
                        .border(1.dp, theme.primary.copy(alpha = 0.55f), RoundedCornerShape(999.dp))
                        .clickable(onClick = onTapSleep)
                        .padding(horizontal = 8.dp, vertical = 4.dp)
                ) {
                    Text("⏱ ${TimeFormatter.formatCountdown(state.sleepRemainingSeconds)}", fontSize = 10.sp, fontWeight = FontWeight.Black, color = theme.gold)
                }
            }

            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(PigColors.SurfaceElevated)
                    .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(999.dp))
                    .clickable(onClick = onTapEq)
                    .padding(horizontal = 10.dp, vertical = 5.dp)
            ) {
                val eqText = if (state.eqEnabled) "EQ: ${state.activePresetDisplayName.uppercase()}" else "EQ: OFF"
                Text(eqText, fontSize = 10.sp, fontWeight = FontWeight.Black, color = if (state.eqEnabled) theme.secondary else PigColors.TextMuted)
            }
        }
    }
}

@Composable
private fun PlayerDeckContent(
    state: PlayerUiState,
    meters: MeterUiState,
    isFavorite: Boolean,
    vuSegments: Int,
    onToggleFavorite: () -> Unit,
    onOpenAddToPlaylist: () -> Unit,
    onOpenQueue: () -> Unit,
    onOpenFolders: () -> Unit,
    onSwitchFolder: (Int) -> Unit,
    onSeek: (Double) -> Unit,
    onToggleShuffle: () -> Unit,
    onPrevious: () -> Unit,
    onTogglePlayPause: () -> Unit,
    onNext: () -> Unit,
    onCycleRepeat: () -> Unit,
    onVolumeChange: (Float) -> Unit,
    onToggleMute: () -> Unit,
    onMaxVolume: () -> Unit,
    modifier: Modifier = Modifier
) {
    val theme = state.colorTheme
    val cur = state.currentTrack
    var dragAccum by remember { mutableFloatStateOf(0f) }

    Column(
        modifier = modifier
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 12.dp, vertical = 4.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        // Hero Track Card (Swipe left/right skips track!)
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(20.dp))
                .pointerInput(Unit) {
                    detectHorizontalDragGestures(
                        onDragStart = { dragAccum = 0f },
                        onHorizontalDrag = { _, dragAmount -> dragAccum += dragAmount },
                        onDragEnd = {
                            if (dragAccum < -70f) onNext()
                            else if (dragAccum > 70f) onPrevious()
                            dragAccum = 0f
                        }
                    )
                }
                .padding(14.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            // Top Action Row inside Hero: Format Badge | Playlist+ | Queue | Fav Heart
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(theme.primary.copy(alpha = 0.16f))
                        .border(1.dp, theme.primary.copy(alpha = 0.45f), RoundedCornerShape(999.dp))
                        .padding(horizontal = 8.dp, vertical = 3.dp)
                ) {
                    Text(state.formatBadge, fontSize = 9.5.sp, fontWeight = FontWeight.Black, color = theme.gold)
                }

                Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    IconButton(onClick = onOpenAddToPlaylist, modifier = Modifier.size(34.dp)) {
                        Icon(Icons.AutoMirrored.Rounded.PlaylistAdd, "Add Playlist", tint = PigColors.TextSecondary, modifier = Modifier.size(20.dp))
                    }
                    IconButton(onClick = onOpenQueue, modifier = Modifier.size(34.dp)) {
                        Icon(Icons.AutoMirrored.Rounded.QueueMusic, "Fila", tint = PigColors.TextSecondary, modifier = Modifier.size(20.dp))
                    }
                    IconButton(onClick = onToggleFavorite, modifier = Modifier.size(34.dp)) {
                        Icon(
                            imageVector = if (isFavorite) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                            contentDescription = "Favoritar",
                            tint = if (isFavorite) PigColors.DangerRed else PigColors.TextSecondary,
                            modifier = Modifier.size(20.dp)
                        )
                    }
                }
            }

            // Visualizer: Acoustic Emblem OR Optional 20-Band FFT Spectrum
            if (state.showSpectrumFFT) {
                SpectrumFFTVisualizer(
                    bands = meters.spectrumBands,
                    fftStyle = state.fftStyle,
                    theme = theme,
                    rainbowPhase = meters.rainbowPhase,
                    customLow = state.fftCustomLow,
                    customMid = state.fftCustomMid,
                    customHigh = state.fftCustomHigh
                )
            } else {
                val energy = (meters.leftLevel + meters.rightLevel) * 0.5f
                AcousticEmblemVisualizer(energy = energy, isPlaying = state.isPlaying, theme = theme)
            }

            // Folder Switcher Pill: ‹  📁 FOLDER  ›
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(34.dp)
                        .clip(CircleShape)
                        .background(PigColors.SurfaceElevated)
                        .border(1.dp, theme.primary.copy(alpha = 0.5f), CircleShape)
                        .clickable { onSwitchFolder(-1) },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Rounded.ChevronLeft, "Pasta Anterior", tint = theme.gold, modifier = Modifier.size(22.dp))
                }

                Spacer(Modifier.width(8.dp))

                Box(
                    modifier = Modifier
                        .weight(1f, fill = false)
                        .clip(RoundedCornerShape(999.dp))
                        .background(PigColors.SurfaceElevated)
                        .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(999.dp))
                        .clickable(onClick = onOpenFolders)
                        .padding(horizontal = 12.dp, vertical = 6.dp)
                ) {
                    Text(
                        text = "📁 ${cur?.folderName ?: "Escolher Pasta"}",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.ExtraBold,
                        color = theme.secondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                Spacer(Modifier.width(8.dp))

                Box(
                    modifier = Modifier
                        .size(34.dp)
                        .clip(CircleShape)
                        .background(PigColors.SurfaceElevated)
                        .border(1.dp, theme.primary.copy(alpha = 0.5f), CircleShape)
                        .clickable { onSwitchFolder(1) },
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Rounded.ChevronRight, "Próxima Pasta", tint = theme.gold, modifier = Modifier.size(22.dp))
                }
            }

            // Track Title & Artist
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    text = cur?.title ?: "Nenhuma música tocando",
                    fontSize = 16.5.sp,
                    fontWeight = FontWeight.Black,
                    color = Color.White,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = cur?.artist ?: "Toque em Pastas para escolher suas músicas",
                    fontSize = 12.sp,
                    color = PigColors.TextSecondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            // Scrubber + Time Readout
            val safeDur = state.durationSec.coerceAtLeast(1.0)
            Column(modifier = Modifier.fillMaxWidth()) {
                Slider(
                    value = state.currentTimeSec.toFloat().coerceIn(0f, safeDur.toFloat()),
                    onValueChange = { onSeek(it.toDouble()) },
                    valueRange = 0f..safeDur.toFloat(),
                    colors = SliderDefaults.colors(
                        thumbColor = Color.White,
                        activeTrackColor = theme.primary,
                        inactiveTrackColor = PigColors.TrackSlot
                    ),
                    modifier = Modifier.height(26.dp)
                )
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(TimeFormatter.format(state.currentTimeSec), fontSize = 10.5.sp, fontWeight = FontWeight.Bold, color = PigColors.TextSecondary)
                    Text(TimeFormatter.format(state.durationSec), fontSize = 10.5.sp, fontWeight = FontWeight.Bold, color = PigColors.TextSecondary)
                }
            }
        }

        // Horizontal Stereo L/R VU Meter with Peak Hold
        HorizontalVUMeterCard(
            leftLevel = meters.leftLevel,
            rightLevel = meters.rightLevel,
            leftPeak = meters.leftPeak,
            rightPeak = meters.rightPeak,
            vuStyle = state.vuStyle,
            theme = theme,
            rainbowPhase = meters.rainbowPhase,
            customLow = state.vuCustomLow,
            customMid = state.vuCustomMid,
            customHigh = state.vuCustomHigh,
            segments = vuSegments
        )

        // Transport Controls Row
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
                .padding(horizontal = 10.dp, vertical = 10.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically
        ) {
            IconButton(onClick = onToggleShuffle) {
                Icon(
                    Icons.Rounded.Shuffle,
                    "Aleatório",
                    tint = if (state.isShuffle) theme.primary else PigColors.TextMuted,
                    modifier = Modifier.size(22.dp)
                )
            }
            IconButton(onClick = onPrevious) {
                Icon(Icons.Rounded.SkipPrevious, "Anterior", tint = Color.White, modifier = Modifier.size(32.dp))
            }
            Box(
                modifier = Modifier
                    .size(58.dp)
                    .clip(CircleShape)
                    .background(Brush.linearGradient(listOf(theme.primary, theme.secondary)))
                    .clickable(onClick = onTogglePlayPause),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = if (state.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                    contentDescription = "Play/Pause",
                    tint = Color.Black,
                    modifier = Modifier.size(34.dp)
                )
            }
            IconButton(onClick = onNext) {
                Icon(Icons.Rounded.SkipNext, "Próxima", tint = Color.White, modifier = Modifier.size(32.dp))
            }
            IconButton(onClick = onCycleRepeat) {
                Icon(
                    imageVector = if (state.repeatMode == RepeatMode.ONE) Icons.Rounded.RepeatOne else Icons.Rounded.Repeat,
                    contentDescription = "Repetir",
                    tint = if (state.repeatMode != RepeatMode.OFF) theme.primary else PigColors.TextMuted,
                    modifier = Modifier.size(22.dp)
                )
            }
        }

        // Clean Pro Volume Deck (0% - 100%, max 0 dB, 20 micro-LEDs, MUTE, 100%)
        ProVolumeDeck(
            volumePercent = state.volumePercent,
            volumeDbLabel = state.volumeDbLabel,
            isMuted = state.isMuted,
            theme = theme,
            onVolumeChange = onVolumeChange,
            onToggleMute = onToggleMute,
            onMaxVolume = onMaxVolume
        )

        state.lastError?.let { err ->
            Text(err, fontSize = 11.5.sp, color = PigColors.DangerRed, modifier = Modifier.padding(horizontal = 4.dp))
        }
    }
}
