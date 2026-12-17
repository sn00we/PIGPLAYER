package com.pigplayer.app.audio

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import com.pigplayer.app.data.FolderLibraryRepository
import com.pigplayer.app.model.CustomEQPreset
import com.pigplayer.app.model.EQPreset
import com.pigplayer.app.model.LiveReverbMode
import com.pigplayer.app.model.MusicFolder
import com.pigplayer.app.model.RepeatMode
import com.pigplayer.app.model.Track
import com.pigplayer.app.model.VUMeterStyle
import com.pigplayer.app.ui.theme.AppColorTheme
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.max
import kotlin.math.min
import kotlin.random.Random

data class PlayerUiState(
    val queue: List<Track> = emptyList(),
    val currentIndex: Int = 0,
    val currentTrack: Track? = null,
    val isPlaying: Boolean = false,
    val currentTimeSec: Double = 0.0,
    val durationSec: Double = 0.0,
    val formatBadge: String = "HI-FI PCM",

    val volumePercent: Float = 100f,
    val isMuted: Boolean = false,
    val isShuffle: Boolean = false,
    val repeatMode: RepeatMode = RepeatMode.ALL,

    val eqEnabled: Boolean = true,
    val selectedPreset: EQPreset = EQPreset.FLAT,
    val activeCustomPresetId: String? = null,
    val customPresets: List<CustomEQPreset> = emptyList(),
    val bandGains: List<Float> = EQPreset.FLAT.gains.toList(),
    val bassBoostDB: Float = 0f,
    val loudnessEnabled: Boolean = false,
    val subsonicFilterEnabled: Boolean = false,
    val antiClipEnabled: Boolean = true,

    val liveReverbMode: LiveReverbMode = LiveReverbMode.OFF,
    val liveReverbMix: Float = 28f,

    val colorTheme: AppColorTheme = AppColorTheme.FIRE_ORANGE,
    val vuStyle: VUMeterStyle = VUMeterStyle.FIRE_AMBER,
    val vuCustomLow: String = "#00E5FF",
    val vuCustomMid: String = "#9D4EDD",
    val vuCustomHigh: String = "#FF2A6D",

    val showSpectrumFFT: Boolean = false,
    val fftStyle: VUMeterStyle = VUMeterStyle.FIRE_AMBER,
    val fftCustomLow: String = "#00F5D4",
    val fftCustomMid: String = "#FF9500",
    val fftCustomHigh: String = "#FF006E",
    val showMiniPlayer: Boolean = false,
    val keepScreenAwake: Boolean = false,

    val sleepRemainingSeconds: Int = 0,
    val toastMessage: String? = null,
    val lastError: String? = null
) {
    val activePresetDisplayName: String
        get() {
            val cid = activeCustomPresetId
            if (cid != null) {
                customPresets.firstOrNull { it.id == cid }?.let { return it.name }
            }
            return selectedPreset.label
        }

    val volumeDbLabel: String
        get() {
            if (isMuted || volumePercent <= 0.5f) return "-∞ dB"
            val db = (-40f + (volumePercent / 100f) * 40f).toInt()
            return if (db >= 0) "0 dB" else "$db dB"
        }
}

data class MeterUiState(
    val leftLevel: Float = 0f,
    val rightLevel: Float = 0f,
    val leftPeak: Float = 0f,
    val rightPeak: Float = 0f,
    val spectrumBands: List<Float> = List(20) { 0f },
    val rainbowPhase: Float = 0f
)

@UnstableApi
class PigAudioEngine(
    private val context: Context,
    private val library: FolderLibraryRepository
) {
    private val prefs = context.getSharedPreferences("pigplayer_prefs", Context.MODE_PRIVATE)
    private val mainHandler = Handler(Looper.getMainLooper())
    val audioProcessor = PigAudioProcessor()

    val player: ExoPlayer

    private val _uiState = MutableStateFlow(PlayerUiState())
    val uiState: StateFlow<PlayerUiState> = _uiState.asStateFlow()

    private val _meterState = MutableStateFlow(MeterUiState())
    val meterState: StateFlow<MeterUiState> = _meterState.asStateFlow()

    private var leftSmooth = 0f
    private var rightSmooth = 0f
    private var leftPeak = 0f
    private var rightPeak = 0f
    private var leftPeakHold = 0
    private var rightPeakHold = 0
    private var rainbowPhase = 0f
    private var sleepFadeMult = 1f
    private var progressSaveTick = 0
    private var hasRestoredSession = false
    private var serviceStarted = false

    private object Keys {
        const val VOLUME = "pig_volume_percent"
        const val EQ_ENABLED = "pig_eq_enabled"
        const val EQ_PRESET = "pig_eq_preset"
        const val EQ_BANDS = "pig_eq_bands"
        const val BASS_BOOST = "pig_bass_boost"
        const val LOUDNESS = "pig_loudness"
        const val SUBSONIC = "pig_subsonic_filter"
        const val ANTI_CLIP = "pig_anti_clip"
        const val CUSTOM_PRESETS = "pig_custom_eq_presets"
        const val REVERB_MODE = "pig_reverb_mode"
        const val REVERB_MIX = "pig_reverb_mix"
        const val COLOR_THEME = "pig_color_theme"
        const val VU_STYLE = "pig_vu_style"
        const val VU_LOW = "pig_vu_custom_low"
        const val VU_MID = "pig_vu_custom_mid"
        const val VU_HIGH = "pig_vu_custom_high"
        const val SHOW_FFT = "pig_show_spectrum_fft"
        const val FFT_STYLE = "pig_fft_style"
        const val FFT_LOW = "pig_fft_custom_low"
        const val FFT_MID = "pig_fft_custom_mid"
        const val FFT_HIGH = "pig_fft_custom_high"
        const val SHOW_MINI = "pig_show_mini_player"
        const val KEEP_AWAKE = "pig_keep_awake"
        const val LAST_TRACK_ID = "pig_last_track_id"
        const val LAST_POSITION = "pig_last_position"
    }

    init {
        val renderersFactory = object : DefaultRenderersFactory(context) {
            override fun buildAudioSink(
                context: Context,
                enableFloatOutput: Boolean,
                enableAudioTrackPlaybackParams: Boolean
            ): AudioSink {
                return DefaultAudioSink.Builder(context)
                    .setAudioProcessors(arrayOf(audioProcessor))
                    .build()
            }
        }

        val audioAttrs = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()

        player = ExoPlayer.Builder(context, renderersFactory)
            .setAudioAttributes(audioAttrs, true)
            .setHandleAudioBecomingNoisy(true)
            .build()

        player.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) {
                _uiState.update { it.copy(isPlaying = isPlaying) }
                if (!isPlaying) {
                    leftSmooth = 0f; rightSmooth = 0f
                    leftPeak = 0f; rightPeak = 0f
                    audioProcessor.resetMeters()
                    saveLastSession()
                }
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                if (playbackState == Player.STATE_READY) {
                    val durMs = player.duration
                    if (durMs > 0) {
                        _uiState.update { it.copy(durationSec = durMs / 1000.0) }
                    }
                } else if (playbackState == Player.STATE_ENDED) {
                    handleTrackFinished()
                }
            }

            override fun onTracksChanged(tracks: Tracks) {
                val track = _uiState.value.currentTrack ?: return
                var sampleRate = 0
                for (group in tracks.groups) {
                    if (group.type == C.TRACK_TYPE_AUDIO && group.length > 0) {
                        val fmt = group.getTrackFormat(0)
                        if (fmt.sampleRate > 0) {
                            sampleRate = fmt.sampleRate
                            break
                        }
                    }
                }
                val badge = buildFormatBadge(track.fileExtension, sampleRate)
                _uiState.update { it.copy(formatBadge = badge) }
            }

            override fun onPlayerError(error: PlaybackException) {
                _uiState.update {
                    it.copy(
                        isPlaying = false,
                        lastError = "Erro ao reproduzir: ${error.localizedMessage ?: "formato não suportado"}"
                    )
                }
            }
        })

        loadSavedSettings()
        startMeterLoop()
        startProgressAndSleepLoop()
    }

    private fun buildFormatBadge(extRaw: String, sampleRate: Int): String {
        val ext = extRaw.uppercase().ifBlank { "ÁUDIO" }
        val isLossless = ext in setOf("FLAC", "WAV", "AIFF", "AIF", "ALAC")
        if (sampleRate <= 0) {
            return if (isLossless) "$ext • HI-FI" else ext
        }
        val khz = sampleRate / 1000.0
        val rateStr = if (khz % 1.0 == 0.0) "%.0f kHz".format(khz) else "%.1f kHz".format(khz)
        return if (isLossless) "$ext • $rateStr • HI-FI" else "$ext • $rateStr"
    }

    private fun loadSavedSettings() {
        val vol = prefs.getFloat(Keys.VOLUME, 100f).coerceIn(0f, 100f)
        val eqEn = prefs.getBoolean(Keys.EQ_ENABLED, true)
        val preset = EQPreset.fromKey(prefs.getString(Keys.EQ_PRESET, EQPreset.FLAT.key))
        val bands = parseFloatList(prefs.getString(Keys.EQ_BANDS, null)) ?: preset.gains.toList()
        val bass = prefs.getFloat(Keys.BASS_BOOST, preset.bassBoostDB).coerceIn(0f, 12f)
        val loud = prefs.getBoolean(Keys.LOUDNESS, false)
        val subsonic = prefs.getBoolean(Keys.SUBSONIC, false)
        val antiClip = prefs.getBoolean(Keys.ANTI_CLIP, true)
        val customPresets = parseCustomPresets(prefs.getString(Keys.CUSTOM_PRESETS, null))
        val revMode = LiveReverbMode.fromKey(prefs.getString(Keys.REVERB_MODE, LiveReverbMode.OFF.key))
        val revMix = prefs.getFloat(Keys.REVERB_MIX, 28f).coerceIn(0f, 60f)
        val theme = AppColorTheme.fromKey(prefs.getString(Keys.COLOR_THEME, AppColorTheme.FIRE_ORANGE.key))
        val vuStyle = VUMeterStyle.fromKey(prefs.getString(Keys.VU_STYLE, VUMeterStyle.FIRE_AMBER.key))
        val fftStyle = VUMeterStyle.fromKey(prefs.getString(Keys.FFT_STYLE, VUMeterStyle.FIRE_AMBER.key))
        val showFft = prefs.getBoolean(Keys.SHOW_FFT, false)

        _uiState.update {
            it.copy(
                volumePercent = vol,
                eqEnabled = eqEn,
                selectedPreset = preset,
                bandGains = bands,
                bassBoostDB = bass,
                loudnessEnabled = loud,
                subsonicFilterEnabled = subsonic,
                antiClipEnabled = antiClip,
                customPresets = customPresets,
                liveReverbMode = revMode,
                liveReverbMix = revMix,
                colorTheme = theme,
                vuStyle = vuStyle,
                vuCustomLow = prefs.getString(Keys.VU_LOW, "#00E5FF") ?: "#00E5FF",
                vuCustomMid = prefs.getString(Keys.VU_MID, "#9D4EDD") ?: "#9D4EDD",
                vuCustomHigh = prefs.getString(Keys.VU_HIGH, "#FF2A6D") ?: "#FF2A6D",
                showSpectrumFFT = showFft,
                fftStyle = fftStyle,
                fftCustomLow = prefs.getString(Keys.FFT_LOW, "#00F5D4") ?: "#00F5D4",
                fftCustomMid = prefs.getString(Keys.FFT_MID, "#FF9500") ?: "#FF9500",
                fftCustomHigh = prefs.getString(Keys.FFT_HIGH, "#FF006E") ?: "#FF006E",
                showMiniPlayer = prefs.getBoolean(Keys.SHOW_MINI, false),
                keepScreenAwake = prefs.getBoolean(Keys.KEEP_AWAKE, false)
            )
        }
        audioProcessor.showSpectrumFFT = showFft
        pushAllDsp()
    }

    private fun pushAllDsp() {
        val s = _uiState.value
        audioProcessor.updateVolume(s.volumePercent, s.isMuted, sleepFadeMult)
        audioProcessor.updateEqualizer(
            enabled = s.eqEnabled,
            gains = s.bandGains.toFloatArray(),
            bassDB = s.bassBoostDB,
            loudness = s.loudnessEnabled,
            subsonic = s.subsonicFilterEnabled,
            antiClip = s.antiClipEnabled
        )
        audioProcessor.updateReverb(s.liveReverbMode, s.liveReverbMix)
    }

    private fun ensurePlaybackServiceRunning() {
        if (!serviceStarted) {
            serviceStarted = true
            try {
                context.startService(Intent(context, PigPlaybackService::class.java))
            } catch (_: Exception) {
                serviceStarted = false
            }
        }
    }

    // MARK: - Playback Controls
    fun play(track: Track, inQueue: List<Track>) {
        val idx = inQueue.indexOfFirst { it.id == track.id }.coerceAtLeast(0)
        _uiState.update {
            it.copy(
                queue = inQueue,
                currentIndex = idx,
                currentTrack = track,
                currentTimeSec = 0.0,
                durationSec = track.durationSec,
                formatBadge = buildFormatBadge(track.fileExtension, 0),
                lastError = null
            )
        }
        prepareAndPlayTrack(track, startAtMs = 0L, autoplay = true)
    }

    private fun prepareAndPlayTrack(track: Track, startAtMs: Long, autoplay: Boolean) {
        if (autoplay) ensurePlaybackServiceRunning()
        val mediaItem = MediaItem.Builder()
            .setMediaId(track.id)
            .setUri(Uri.parse(track.uriString))
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(track.title)
                    .setArtist(track.artist)
                    .setAlbumTitle(track.folderName)
                    .build()
            )
            .build()

        player.setMediaItem(mediaItem, startAtMs.coerceAtLeast(0L))
        player.prepare()
        player.playWhenReady = autoplay
        _uiState.update { it.copy(isPlaying = autoplay) }
        saveLastSession()
    }

    fun togglePlayPause() {
        if (player.isPlaying) {
            pause()
        } else {
            resumeOrStart()
        }
    }

    fun pause() {
        player.pause()
        _uiState.update { it.copy(isPlaying = false) }
        leftSmooth = 0f; rightSmooth = 0f; leftPeak = 0f; rightPeak = 0f
        audioProcessor.resetMeters()
        saveLastSession()
    }

    fun resumeOrStart() {
        val state = _uiState.value
        if (state.currentTrack == null) {
            val firstFolder = library.folders.value.firstOrNull()
            val firstTrack = firstFolder?.tracks?.firstOrNull()
            if (firstFolder != null && firstTrack != null) {
                play(firstTrack, firstFolder.tracks)
            }
            return
        }
        ensurePlaybackServiceRunning()
        if (player.playbackState == Player.STATE_IDLE || player.playbackState == Player.STATE_ENDED) {
            prepareAndPlayTrack(state.currentTrack, (state.currentTimeSec * 1000).toLong(), autoplay = true)
        } else {
            player.play()
            _uiState.update { it.copy(isPlaying = true) }
        }
    }

    fun nextTrack() {
        val s = _uiState.value
        if (s.queue.isEmpty()) return
        val nextIdx = if (s.isShuffle && s.queue.size > 1) {
            var candidate = Random.nextInt(s.queue.size)
            while (candidate == s.currentIndex) candidate = Random.nextInt(s.queue.size)
            candidate
        } else if (s.currentIndex + 1 < s.queue.size) {
            s.currentIndex + 1
        } else if (s.repeatMode == RepeatMode.ALL) {
            0
        } else {
            pause()
            seekTo(0.0)
            return
        }
        val next = s.queue[nextIdx]
        _uiState.update {
            it.copy(
                currentIndex = nextIdx,
                currentTrack = next,
                currentTimeSec = 0.0,
                durationSec = next.durationSec,
                formatBadge = buildFormatBadge(next.fileExtension, 0)
            )
        }
        prepareAndPlayTrack(next, 0L, autoplay = true)
    }

    fun previousTrack() {
        val s = _uiState.value
        if (s.currentTimeSec > 3.0) {
            seekTo(0.0)
            return
        }
        if (s.queue.isEmpty()) return
        val prevIdx = if (s.currentIndex > 0) {
            s.currentIndex - 1
        } else if (s.repeatMode == RepeatMode.ALL) {
            s.queue.size - 1
        } else {
            seekTo(0.0)
            return
        }
        val prev = s.queue[prevIdx]
        _uiState.update {
            it.copy(
                currentIndex = prevIdx,
                currentTrack = prev,
                currentTimeSec = 0.0,
                durationSec = prev.durationSec,
                formatBadge = buildFormatBadge(prev.fileExtension, 0)
            )
        }
        prepareAndPlayTrack(prev, 0L, autoplay = true)
    }

    private fun handleTrackFinished() {
        val s = _uiState.value
        if (s.repeatMode == RepeatMode.ONE && s.currentTrack != null) {
            prepareAndPlayTrack(s.currentTrack, 0L, autoplay = true)
        } else {
            nextTrack()
        }
    }

    fun seekTo(seconds: Double) {
        val dur = _uiState.value.durationSec
        val clamped = seconds.coerceIn(0.0, max(0.0, dur))
        player.seekTo((clamped * 1000.0).toLong())
        _uiState.update { it.copy(currentTimeSec = clamped) }
        saveLastSession()
    }

    fun switchFolder(offset: Int) {
        val folders = library.folders.value.filter { it.tracks.isNotEmpty() }
        if (folders.isEmpty()) return
        val curName = _uiState.value.currentTrack?.folderName
        val curIdx = folders.indexOfFirst { it.name == curName }
        val targetIdx = if (curIdx >= 0) {
            ((curIdx + offset) % folders.size + folders.size) % folders.size
        } else {
            if (offset >= 0) 0 else folders.size - 1
        }
        val target = folders[targetIdx]
        play(target.tracks.first(), target.tracks)
        showToast("📁 ${target.name}")
    }

    // MARK: - Queue Controls
    fun playNextInQueue(track: Track) {
        val s = _uiState.value
        if (s.queue.isEmpty()) {
            play(track, listOf(track))
            return
        }
        val mutable = s.queue.toMutableList()
        val insertIdx = min(mutable.size, s.currentIndex + 1)
        mutable.add(insertIdx, track)
        _uiState.update { it.copy(queue = mutable) }
        showToast("Próxima: ${track.title}")
    }

    fun jumpToQueueIndex(index: Int) {
        val s = _uiState.value
        if (index !in s.queue.indices) return
        val track = s.queue[index]
        _uiState.update {
            it.copy(
                currentIndex = index,
                currentTrack = track,
                currentTimeSec = 0.0,
                durationSec = track.durationSec,
                formatBadge = buildFormatBadge(track.fileExtension, 0)
            )
        }
        prepareAndPlayTrack(track, 0L, autoplay = true)
    }

    fun removeFromQueue(index: Int) {
        val s = _uiState.value
        if (index !in s.queue.indices || index == s.currentIndex) return
        val mutable = s.queue.toMutableList()
        mutable.removeAt(index)
        val newCur = if (index < s.currentIndex) s.currentIndex - 1 else s.currentIndex
        _uiState.update { it.copy(queue = mutable, currentIndex = newCur) }
    }

    fun moveInQueue(fromIdx: Int, toIdx: Int) {
        val s = _uiState.value
        if (fromIdx !in s.queue.indices || toIdx !in s.queue.indices || fromIdx == toIdx) return
        val curTrackId = s.currentTrack?.id
        val mutable = s.queue.toMutableList()
        val item = mutable.removeAt(fromIdx)
        mutable.add(toIdx, item)
        val newCurIdx = mutable.indexOfFirst { it.id == curTrackId }.takeIf { it >= 0 } ?: s.currentIndex
        _uiState.update { it.copy(queue = mutable, currentIndex = newCurIdx) }
    }

    // MARK: - Volume, Shuffle, Repeat
    fun setVolumePercent(pct: Float) {
        val clamped = pct.coerceIn(0f, 100f)
        val unmute = _uiState.value.isMuted && clamped > 0f
        _uiState.update { it.copy(volumePercent = clamped, isMuted = if (unmute) false else it.isMuted) }
        prefs.edit().putFloat(Keys.VOLUME, clamped).apply()
        audioProcessor.updateVolume(clamped, _uiState.value.isMuted, sleepFadeMult)
    }

    fun toggleMute() {
        val next = !_uiState.value.isMuted
        _uiState.update { it.copy(isMuted = next) }
        audioProcessor.updateVolume(_uiState.value.volumePercent, next, sleepFadeMult)
    }

    fun setMaxVolume() {
        _uiState.update { it.copy(volumePercent = 100f, isMuted = false) }
        prefs.edit().putFloat(Keys.VOLUME, 100f).apply()
        audioProcessor.updateVolume(100f, false, sleepFadeMult)
    }

    fun toggleShuffle() {
        _uiState.update { it.copy(isShuffle = !it.isShuffle) }
    }

    fun cycleRepeatMode() {
        _uiState.update { it.copy(repeatMode = it.repeatMode.next()) }
    }

    // MARK: - Equalizer, Loudness, Subsonic, Limiter, Live Reverb
    fun setEqEnabled(enabled: Boolean) {
        _uiState.update { it.copy(eqEnabled = enabled) }
        prefs.edit().putBoolean(Keys.EQ_ENABLED, enabled).apply()
        pushAllDsp()
    }

    fun applyPreset(preset: EQPreset) {
        val gains = preset.gains.toList()
        _uiState.update {
            it.copy(
                eqEnabled = true,
                selectedPreset = preset,
                activeCustomPresetId = null,
                bandGains = gains,
                bassBoostDB = preset.bassBoostDB
            )
        }
        prefs.edit()
            .putBoolean(Keys.EQ_ENABLED, true)
            .putString(Keys.EQ_PRESET, preset.key)
            .putString(Keys.EQ_BANDS, encodeFloatList(gains))
            .putFloat(Keys.BASS_BOOST, preset.bassBoostDB)
            .apply()
        pushAllDsp()
    }

    fun applyFlat() {
        _uiState.update {
            it.copy(
                eqEnabled = true,
                selectedPreset = EQPreset.FLAT,
                activeCustomPresetId = null,
                bandGains = EQPreset.FLAT.gains.toList(),
                bassBoostDB = 0f,
                loudnessEnabled = false
            )
        }
        prefs.edit()
            .putBoolean(Keys.EQ_ENABLED, true)
            .putString(Keys.EQ_PRESET, EQPreset.FLAT.key)
            .putString(Keys.EQ_BANDS, encodeFloatList(EQPreset.FLAT.gains.toList()))
            .putFloat(Keys.BASS_BOOST, 0f)
            .putBoolean(Keys.LOUDNESS, false)
            .apply()
        pushAllDsp()
    }

    fun setBandGain(index: Int, gain: Float) {
        if (index !in 0..9) return
        val updated = _uiState.value.bandGains.toMutableList()
        updated[index] = gain.coerceIn(-12f, 12f)
        _uiState.update {
            it.copy(
                bandGains = updated,
                selectedPreset = EQPreset.CUSTOM,
                activeCustomPresetId = null
            )
        }
        prefs.edit()
            .putString(Keys.EQ_PRESET, EQPreset.CUSTOM.key)
            .putString(Keys.EQ_BANDS, encodeFloatList(updated))
            .apply()
        pushAllDsp()
    }

    fun setBassBoost(db: Float) {
        val clamped = db.coerceIn(0f, 12f)
        _uiState.update { it.copy(bassBoostDB = clamped) }
        prefs.edit().putFloat(Keys.BASS_BOOST, clamped).apply()
        pushAllDsp()
    }

    fun setLoudness(enabled: Boolean) {
        _uiState.update { it.copy(loudnessEnabled = enabled) }
        prefs.edit().putBoolean(Keys.LOUDNESS, enabled).apply()
        pushAllDsp()
    }

    fun setSubsonicFilter(enabled: Boolean) {
        _uiState.update { it.copy(subsonicFilterEnabled = enabled) }
        prefs.edit().putBoolean(Keys.SUBSONIC, enabled).apply()
        pushAllDsp()
    }

    fun setAntiClip(enabled: Boolean) {
        _uiState.update { it.copy(antiClipEnabled = enabled) }
        prefs.edit().putBoolean(Keys.ANTI_CLIP, enabled).apply()
        pushAllDsp()
    }

    fun saveCustomPreset(name: String) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        val s = _uiState.value
        val preset = CustomEQPreset(
            id = System.currentTimeMillis().toString(),
            name = trimmed,
            gains = s.bandGains,
            bassBoostDB = s.bassBoostDB,
            loudnessEnabled = s.loudnessEnabled
        )
        val nextList = s.customPresets + preset
        _uiState.update {
            it.copy(
                customPresets = nextList,
                activeCustomPresetId = preset.id,
                selectedPreset = EQPreset.CUSTOM
            )
        }
        prefs.edit().putString(Keys.CUSTOM_PRESETS, encodeCustomPresets(nextList)).apply()
        showToast("Preset \"$trimmed\" salvo!")
    }

    fun applyCustomPreset(preset: CustomEQPreset) {
        _uiState.update {
            it.copy(
                eqEnabled = true,
                bandGains = preset.gains,
                bassBoostDB = preset.bassBoostDB,
                loudnessEnabled = preset.loudnessEnabled,
                activeCustomPresetId = preset.id,
                selectedPreset = EQPreset.CUSTOM
            )
        }
        prefs.edit()
            .putBoolean(Keys.EQ_ENABLED, true)
            .putString(Keys.EQ_BANDS, encodeFloatList(preset.gains))
            .putFloat(Keys.BASS_BOOST, preset.bassBoostDB)
            .putBoolean(Keys.LOUDNESS, preset.loudnessEnabled)
            .apply()
        pushAllDsp()
    }

    fun deleteCustomPreset(presetId: String) {
        val nextList = _uiState.value.customPresets.filterNot { it.id == presetId }
        _uiState.update {
            it.copy(
                customPresets = nextList,
                activeCustomPresetId = if (it.activeCustomPresetId == presetId) null else it.activeCustomPresetId
            )
        }
        prefs.edit().putString(Keys.CUSTOM_PRESETS, encodeCustomPresets(nextList)).apply()
    }

    fun setLiveReverbMode(mode: LiveReverbMode) {
        _uiState.update { it.copy(liveReverbMode = mode) }
        prefs.edit().putString(Keys.REVERB_MODE, mode.key).apply()
        audioProcessor.updateReverb(mode, _uiState.value.liveReverbMix)
    }

    fun setLiveReverbMix(mix: Float) {
        val clamped = mix.coerceIn(0f, 60f)
        _uiState.update { it.copy(liveReverbMix = clamped) }
        prefs.edit().putFloat(Keys.REVERB_MIX, clamped).apply()
        audioProcessor.updateReverb(_uiState.value.liveReverbMode, clamped)
    }

    // MARK: - Visuals, Themes & Sleep Timer
    fun setColorTheme(theme: AppColorTheme) {
        _uiState.update { it.copy(colorTheme = theme) }
        prefs.edit().putString(Keys.COLOR_THEME, theme.key).apply()
    }

    fun setVuStyle(style: VUMeterStyle) {
        _uiState.update { it.copy(vuStyle = style) }
        prefs.edit().putString(Keys.VU_STYLE, style.key).apply()
    }

    fun setVuCustomColors(low: String? = null, mid: String? = null, high: String? = null) {
        val cur = _uiState.value
        val nLow = low ?: cur.vuCustomLow
        val nMid = mid ?: cur.vuCustomMid
        val nHigh = high ?: cur.vuCustomHigh
        _uiState.update { it.copy(vuCustomLow = nLow, vuCustomMid = nMid, vuCustomHigh = nHigh) }
        prefs.edit()
            .putString(Keys.VU_LOW, nLow)
            .putString(Keys.VU_MID, nMid)
            .putString(Keys.VU_HIGH, nHigh)
            .apply()
    }

    fun setShowSpectrumFFT(enabled: Boolean) {
        _uiState.update { it.copy(showSpectrumFFT = enabled) }
        audioProcessor.showSpectrumFFT = enabled
        prefs.edit().putBoolean(Keys.SHOW_FFT, enabled).apply()
    }

    fun setFftStyle(style: VUMeterStyle) {
        _uiState.update { it.copy(fftStyle = style) }
        prefs.edit().putString(Keys.FFT_STYLE, style.key).apply()
    }

    fun setFftCustomColors(low: String? = null, mid: String? = null, high: String? = null) {
        val cur = _uiState.value
        val nLow = low ?: cur.fftCustomLow
        val nMid = mid ?: cur.fftCustomMid
        val nHigh = high ?: cur.fftCustomHigh
        _uiState.update { it.copy(fftCustomLow = nLow, fftCustomMid = nMid, fftCustomHigh = nHigh) }
        prefs.edit()
            .putString(Keys.FFT_LOW, nLow)
            .putString(Keys.FFT_MID, nMid)
            .putString(Keys.FFT_HIGH, nHigh)
            .apply()
    }

    fun setShowMiniPlayer(enabled: Boolean) {
        _uiState.update { it.copy(showMiniPlayer = enabled) }
        prefs.edit().putBoolean(Keys.SHOW_MINI, enabled).apply()
    }

    fun setKeepScreenAwake(enabled: Boolean) {
        _uiState.update { it.copy(keepScreenAwake = enabled) }
        prefs.edit().putBoolean(Keys.KEEP_AWAKE, enabled).apply()
    }

    fun setSleepTimerMinutes(minutes: Int) {
        sleepFadeMult = 1f
        audioProcessor.updateVolume(_uiState.value.volumePercent, _uiState.value.isMuted, 1f)
        val secs = (minutes * 60).coerceAtLeast(0)
        _uiState.update { it.copy(sleepRemainingSeconds = secs) }
        if (minutes > 0) showToast("Sleep Timer: $minutes min") else showToast("Sleep Timer desligado")
    }

    fun showToast(message: String) {
        _uiState.update { it.copy(toastMessage = message) }
        mainHandler.removeCallbacks(clearToastRunnable)
        mainHandler.postDelayed(clearToastRunnable, 2400L)
    }

    private val clearToastRunnable = Runnable {
        _uiState.update { it.copy(toastMessage = null) }
    }

    // MARK: - Remember Last Session
    fun saveLastSession() {
        val track = _uiState.value.currentTrack ?: return
        prefs.edit()
            .putString(Keys.LAST_TRACK_ID, track.id)
            .putFloat(Keys.LAST_POSITION, _uiState.value.currentTimeSec.toFloat())
            .apply()
    }

    fun restoreLastSessionIfNeeded(folders: List<MusicFolder>) {
        if (hasRestoredSession || _uiState.value.currentTrack != null) return
        val savedId = prefs.getString(Keys.LAST_TRACK_ID, null) ?: return
        val savedPos = prefs.getFloat(Keys.LAST_POSITION, 0f).toDouble()
        for (folder in folders) {
            val idx = folder.tracks.indexOfFirst { it.id == savedId }
            if (idx >= 0) {
                hasRestoredSession = true
                val track = folder.tracks[idx]
                _uiState.update {
                    it.copy(
                        queue = folder.tracks,
                        currentIndex = idx,
                        currentTrack = track,
                        currentTimeSec = savedPos,
                        durationSec = track.durationSec,
                        formatBadge = buildFormatBadge(track.fileExtension, 0)
                    )
                }
                prepareAndPlayTrack(track, (savedPos * 1000.0).toLong(), autoplay = false)
                return
            }
        }
    }

    // MARK: - 60fps VU + Peak Hold + FFT & 250ms Progress / Sleep Loops
    private fun startMeterLoop() {
        val runnable = object : Runnable {
            override fun run() {
                val state = _uiState.value
                val playing = state.isPlaying && !state.isMuted
                if (playing) {
                    val tL = audioProcessor.leftMeterNorm
                    val tR = audioProcessor.rightMeterNorm
                    leftSmooth = if (tL > leftSmooth) leftSmooth + (tL - leftSmooth) * 0.65f else leftSmooth * 0.84f
                    rightSmooth = if (tR > rightSmooth) rightSmooth + (tR - rightSmooth) * 0.65f else rightSmooth * 0.84f

                    if (leftSmooth >= leftPeak) {
                        leftPeak = leftSmooth; leftPeakHold = 18
                    } else if (leftPeakHold > 0) {
                        leftPeakHold--
                    } else {
                        leftPeak = max(0f, leftPeak - 0.022f)
                    }

                    if (rightSmooth >= rightPeak) {
                        rightPeak = rightSmooth; rightPeakHold = 18
                    } else if (rightPeakHold > 0) {
                        rightPeakHold--
                    } else {
                        rightPeak = max(0f, rightPeak - 0.022f)
                    }

                    rainbowPhase = (rainbowPhase + 0.008f) % 1f
                } else {
                    leftSmooth *= 0.72f
                    rightSmooth *= 0.72f
                    leftPeak *= 0.80f
                    rightPeak *= 0.80f
                    if (leftSmooth < 0.005f) leftSmooth = 0f
                    if (rightSmooth < 0.005f) rightSmooth = 0f
                    if (leftPeak < 0.005f) leftPeak = 0f
                    if (rightPeak < 0.005f) rightPeak = 0f
                }

                val bands = if (playing && state.showSpectrumFFT) {
                    audioProcessor.spectrumBands.toList()
                } else {
                    List(20) { 0f }
                }

                _meterState.value = MeterUiState(
                    leftLevel = leftSmooth,
                    rightLevel = rightSmooth,
                    leftPeak = leftPeak,
                    rightPeak = rightPeak,
                    spectrumBands = bands,
                    rainbowPhase = rainbowPhase
                )

                mainHandler.postDelayed(this, 33L) // ~30-60fps silky smooth without wasting battery
            }
        }
        mainHandler.post(runnable)
    }

    private fun startProgressAndSleepLoop() {
        var sleepSubTick = 0
        val runnable = object : Runnable {
            override fun run() {
                if (player.isPlaying) {
                    val posSec = player.currentPosition.coerceAtLeast(0L) / 1000.0
                    val durMs = player.duration
                    val durSec = if (durMs > 0) durMs / 1000.0 else _uiState.value.durationSec
                    _uiState.update { it.copy(currentTimeSec = posSec, durationSec = durSec) }
                    progressSaveTick++
                    if (progressSaveTick >= 12) {
                        progressSaveTick = 0
                        saveLastSession()
                    }
                }

                sleepSubTick++
                if (sleepSubTick >= 4) { // 1 second tick
                    sleepSubTick = 0
                    val rem = _uiState.value.sleepRemainingSeconds
                    if (rem > 0) {
                        val nextRem = rem - 1
                        if (nextRem == 0) {
                            pause()
                            sleepFadeMult = 1f
                            audioProcessor.updateVolume(_uiState.value.volumePercent, _uiState.value.isMuted, 1f)
                            _uiState.update { it.copy(sleepRemainingSeconds = 0) }
                            showToast("Sleep Timer finalizado")
                        } else {
                            if (nextRem <= 5) {
                                sleepFadeMult = nextRem / 5f
                                audioProcessor.updateVolume(_uiState.value.volumePercent, _uiState.value.isMuted, sleepFadeMult)
                            }
                            _uiState.update { it.copy(sleepRemainingSeconds = nextRem) }
                        }
                    }
                }

                mainHandler.postDelayed(this, 250L)
            }
        }
        mainHandler.post(runnable)
    }

    // MARK: - JSON Helpers
    private fun encodeFloatList(list: List<Float>): String =
        JSONArray().apply { list.forEach { put(it.toDouble()) } }.toString()

    private fun parseFloatList(json: String?): List<Float>? {
        if (json.isNullOrBlank()) return null
        return try {
            val arr = JSONArray(json)
            if (arr.length() != 10) null else List(10) { arr.getDouble(it).toFloat() }
        } catch (_: Exception) {
            null
        }
    }

    private fun encodeCustomPresets(list: List<CustomEQPreset>): String {
        val arr = JSONArray()
        for (p in list) {
            val obj = JSONObject()
            obj.put("id", p.id)
            obj.put("name", p.name)
            obj.put("bassBoostDB", p.bassBoostDB.toDouble())
            obj.put("loudnessEnabled", p.loudnessEnabled)
            val gainsArr = JSONArray()
            p.gains.forEach { gainsArr.put(it.toDouble()) }
            obj.put("gains", gainsArr)
            arr.put(obj)
        }
        return arr.toString()
    }

    private fun parseCustomPresets(json: String?): List<CustomEQPreset> {
        if (json.isNullOrBlank()) return emptyList()
        return try {
            val arr = JSONArray(json)
            buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    val gArr = o.getJSONArray("gains")
                    val gains = List(gArr.length()) { gArr.getDouble(it).toFloat() }
                    if (gains.size == 10) {
                        add(
                            CustomEQPreset(
                                id = o.getString("id"),
                                name = o.getString("name"),
                                gains = gains,
                                bassBoostDB = o.optDouble("bassBoostDB", 0.0).toFloat(),
                                loudnessEnabled = o.optBoolean("loudnessEnabled", false)
                            )
                        )
                    }
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
