package com.pigplayer.app.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp

enum class AppColorTheme(
    val key: String,
    val label: String,
    val primary: Color,
    val secondary: Color,
    val gold: Color
) {
    FIRE_ORANGE(
        key = "fire_orange",
        label = "Laranja Fogo (Original)",
        primary = Color(0xFFFF5C00),
        secondary = Color(0xFFFF941F),
        gold = Color(0xFFFFC752)
    ),
    SPORT_RED(
        key = "sport_red",
        label = "Vermelho Esportivo",
        primary = Color(0xFFF52438),
        secondary = Color(0xFFFF6157),
        gold = Color(0xFFFFA685)
    ),
    EMERALD_NEON(
        key = "emerald_neon",
        label = "Verde Esmeralda",
        primary = Color(0xFF00C77A),
        secondary = Color(0xFF33F5AD),
        gold = Color(0xFF9EFFD6)
    ),
    LUXURY_GOLD(
        key = "luxury_gold",
        label = "Dourado Luxo",
        primary = Color(0xFFE0A829),
        secondary = Color(0xFFFFD666),
        gold = Color(0xFFFFEDAD)
    ),
    CYBER_PURPLE(
        key = "cyber_purple",
        label = "Roxo Cyber",
        primary = Color(0xFFA33DFF),
        secondary = Color(0xFFE06BFF),
        gold = Color(0xFFF5B3FF)
    );

    companion object {
        fun fromKey(key: String?): AppColorTheme =
            entries.firstOrNull { it.key == key } ?: FIRE_ORANGE
    }
}

object PigColors {
    val Background = Color(0xFF09090B)
    val CardTop = Color(0xFF1A1A20)
    val CardBottom = Color(0xFF101014)
    val SurfaceElevated = Color(0xFF1F1F27)
    val TrackSlot = Color(0xFF050507)
    val BorderSubtle = Color(0x18FFFFFF)
    val TextPrimary = Color(0xFFFFFFFF)
    val TextSecondary = Color(0xFF9E9EAB)
    val TextMuted = Color(0xFF6B6B78)
    val DangerRed = Color(0xFFFF383D)
    val StudioGreen = Color(0xFF1AE65C)
    val StudioYellow = Color(0xFFFFD614)

    val CustomColorPalette = listOf(
        "#00E5FF", "#00F5D4", "#1AE65C", "#FFD614",
        "#FF9500", "#FF5C00", "#FF2A6D", "#F52438",
        "#9D4EDD", "#3A86FF", "#FFFFFF", "#FF61D8"
    )

    fun parseHex(hex: String, fallback: Color = Color(0xFFFF5C00)): Color {
        return try {
            val clean = hex.trim().removePrefix("#")
            val parsed = clean.toLong(16)
            when (clean.length) {
                6 -> Color(0xFF000000 or parsed)
                8 -> Color(parsed)
                else -> fallback
            }
        } catch (_: Exception) {
            fallback
        }
    }

    fun blend3(low: Color, mid: Color, high: Color, ratio: Float): Color {
        val t = ratio.coerceIn(0f, 1f)
        return if (t < 0.5f) lerp(low, mid, t * 2f) else lerp(mid, high, (t - 0.5f) * 2f)
    }
}
