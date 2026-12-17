package com.pigplayer.app.model

import kotlin.math.floor

data class Track(
    val id: String,
    val title: String,
    val artist: String,
    val album: String,
    val durationSec: Double,
    val uriString: String,
    val folderName: String,
    val folderPath: String,
    val fileExtension: String = "MP3",
    val modifiedAtMs: Long = 0L
)

data class MusicFolder(
    val id: String,
    val name: String,
    val path: String,
    val tracks: List<Track>,
    val latestModifiedMs: Long = 0L
) {
    val trackCount: Int get() = tracks.size
}

enum class FolderSortMode(val key: String, val label: String) {
    RECENT_FIRST("recent", "Mais Recentes"),
    ALPHABETICAL("az", "A–Z");

    companion object {
        fun fromKey(key: String?): FolderSortMode =
            entries.firstOrNull { it.key == key } ?: RECENT_FIRST
    }
}

enum class RepeatMode {
    OFF, ALL, ONE;

    fun next(): RepeatMode = when (this) {
        OFF -> ALL
        ALL -> ONE
        ONE -> OFF
    }
}

enum class VUMeterStyle(val key: String, val label: String) {
    FIRE_AMBER("fire_amber", "Cor do Tema (Assinatura)"),
    SPORT_SPECTRUM("sport_spectrum", "Esportivo (Gradiente / Clip)"),
    STUDIO_CLASSIC("studio_classic", "Clássico Estúdio (Verde / Amarelo / Vermelho)"),
    RAINBOW_STATIC("rainbow_static", "Arco-Íris RGB (Fixo)"),
    RAINBOW_FLOW("rainbow_flow", "Arco-Íris Animado (Fluxo RGB)"),
    CUSTOM_COLORS("custom_colors", "Personalizado (3 Cores)");

    companion object {
        fun fromKey(key: String?): VUMeterStyle =
            entries.firstOrNull { it.key == key } ?: FIRE_AMBER
    }
}

enum class LiveReverbMode(val key: String, val label: String, val subtitle: String) {
    OFF("OFF", "OFF", "Som direto de estúdio (sem eco)"),
    STAGE("Palco", "Palco", "Ambiência quente de show ao vivo"),
    TRIO_ELETRICO("Trio Elétrico", "Trio Elétrico", "Paredão aberto com brilho e profundidade"),
    ARENA("Arena", "Arena", "Espaço aberto de festival e estádio");

    companion object {
        fun fromKey(key: String?): LiveReverbMode =
            entries.firstOrNull { it.key == key } ?: OFF
    }
}

enum class EQPreset(
    val key: String,
    val label: String,
    val gains: FloatArray,
    val bassBoostDB: Float
) {
    FLAT("Flat", "Flat", floatArrayOf(0f, 0f, 0f, 0f, 0f, 0f, 0f, 0f, 0f, 0f), 0f),
    PAREDAO("Paredão", "Paredão", floatArrayOf(9f, 8f, 5f, 1f, -1f, 0f, 3f, 5f, 6f, 5f), 8f),
    GRAVE_PESADO("Grave Pesado", "Grave Pesado", floatArrayOf(10f, 9f, 6f, 2f, 0f, -1f, 0f, 1f, 2f, 2f), 10f),
    FORRO_PISEIRO("Forró / Piseiro", "Forró / Piseiro", floatArrayOf(6f, 7f, 4f, 1f, 0f, 2f, 4f, 5f, 4f, 3f), 5f),
    SERTANEJO("Sertanejo", "Sertanejo", floatArrayOf(4f, 4f, 2f, 0f, 1f, 3f, 4f, 3f, 4f, 3f), 3f),
    ELETRONICA("Eletrônica", "Eletrônica", floatArrayOf(7f, 6f, 3f, 0f, -2f, 0f, 2f, 5f, 6f, 7f), 6f),
    VOZ_CLARO("Voz / Claro", "Voz / Claro", floatArrayOf(-2f, -1f, 0f, 2f, 4f, 5f, 5f, 3f, 2f, 1f), 0f),
    CUSTOM("Personalizado", "Personalizado", floatArrayOf(0f, 0f, 0f, 0f, 0f, 0f, 0f, 0f, 0f, 0f), 0f);

    companion object {
        val FREQUENCIES = floatArrayOf(32f, 64f, 125f, 250f, 500f, 1000f, 2000f, 4000f, 8000f, 16000f)
        val BAND_LABELS = listOf("32", "64", "125", "250", "500", "1K", "2K", "4K", "8K", "16K")

        fun fromKey(key: String?): EQPreset =
            entries.firstOrNull { it.key == key } ?: FLAT
    }
}

data class CustomEQPreset(
    val id: String,
    val name: String,
    val gains: List<Float>,
    val bassBoostDB: Float,
    val loudnessEnabled: Boolean
)

data class UserPlaylist(
    val id: String,
    val name: String,
    val trackIDs: List<String>,
    val createdAtMs: Long = System.currentTimeMillis()
)

object TimeFormatter {
    fun format(seconds: Double): String {
        if (!seconds.isFinite() || seconds <= 0.0) return "00:00"
        val total = floor(seconds).toInt()
        val mins = total / 60
        val secs = total % 60
        return "%02d:%02d".format(mins, secs)
    }

    fun formatCountdown(seconds: Int): String {
        val safe = seconds.coerceAtLeast(0)
        val mins = safe / 60
        val secs = safe % 60
        return "%02d:%02d".format(mins, secs)
    }
}
