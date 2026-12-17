package com.pigplayer.app.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.VolumeOff
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.pigplayer.app.model.VUMeterStyle
import com.pigplayer.app.ui.theme.AppColorTheme
import com.pigplayer.app.ui.theme.PigColors
import kotlin.math.roundToInt

fun resolveMeterColor(
    ratio: Float,
    style: VUMeterStyle,
    theme: AppColorTheme,
    rainbowPhase: Float,
    customLowHex: String,
    customMidHex: String,
    customHighHex: String
): Color {
    return when (style) {
        VUMeterStyle.FIRE_AMBER -> when {
            ratio > 0.88f -> PigColors.DangerRed
            ratio > 0.62f -> theme.secondary
            else -> theme.primary
        }
        VUMeterStyle.SPORT_SPECTRUM -> when {
            ratio > 0.88f -> PigColors.DangerRed
            ratio > 0.72f -> theme.gold
            ratio > 0.45f -> theme.secondary
            else -> theme.primary
        }
        VUMeterStyle.STUDIO_CLASSIC -> when {
            ratio > 0.85f -> PigColors.DangerRed
            ratio > 0.62f -> PigColors.StudioYellow
            else -> PigColors.StudioGreen
        }
        VUMeterStyle.RAINBOW_STATIC -> {
            val hue = ((0.62f - ratio * 0.62f + 1f) % 1f) * 360f
            Color.hsv(hue, 0.96f, 0.95f)
        }
        VUMeterStyle.RAINBOW_FLOW -> {
            val hue = (((ratio * 0.85f - rainbowPhase) % 1f) + 1f) % 1f * 360f
            Color.hsv(hue, 0.96f, 0.95f)
        }
        VUMeterStyle.CUSTOM_COLORS -> {
            PigColors.blend3(
                PigColors.parseHex(customLowHex, Color(0xFF00E5FF)),
                PigColors.parseHex(customMidHex, Color(0xFF9D4EDD)),
                PigColors.parseHex(customHighHex, Color(0xFFFF2A6D)),
                ratio
            )
        }
    }
}

@Composable
fun HorizontalVUMeterCard(
    leftLevel: Float,
    rightLevel: Float,
    leftPeak: Float,
    rightPeak: Float,
    vuStyle: VUMeterStyle,
    theme: AppColorTheme,
    rainbowPhase: Float,
    customLow: String,
    customMid: String,
    customHigh: String,
    segments: Int = 26,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
            .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        VUChannelRow("L", leftLevel, leftPeak, segments, vuStyle, theme, rainbowPhase, customLow, customMid, customHigh)
        VUChannelRow("R", rightLevel, rightPeak, segments, vuStyle, theme, rainbowPhase, customLow, customMid, customHigh)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 18.dp),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            listOf("-40", "-24", "-12", "-6", "0 dB", "PK").forEachIndexed { idx, label ->
                Text(
                    text = label,
                    fontSize = 9.sp,
                    fontWeight = if (idx >= 4) FontWeight.ExtraBold else FontWeight.Bold,
                    color = if (idx == 5) PigColors.DangerRed else if (idx == 4) theme.secondary else PigColors.TextMuted
                )
            }
        }
    }
}

@Composable
private fun VUChannelRow(
    channelLabel: String,
    level: Float,
    peak: Float,
    segments: Int,
    style: VUMeterStyle,
    theme: AppColorTheme,
    rainbowPhase: Float,
    customLow: String,
    customMid: String,
    customHigh: String
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        Text(
            text = channelLabel,
            fontSize = 10.sp,
            fontWeight = FontWeight.Black,
            color = PigColors.TextSecondary,
            modifier = Modifier.width(11.dp)
        )
        Canvas(
            modifier = Modifier
                .weight(1f)
                .height(10.dp)
        ) {
            val gap = 2.5.dp.toPx()
            val segW = (size.width - gap * (segments - 1)) / segments
            val litCount = (level.coerceIn(0f, 1f) * segments).roundToInt()
            val peakIdx = if (peak > 0.03f) {
                ((peak.coerceIn(0f, 1f) * segments).roundToInt() - 1).coerceIn(0, segments - 1)
            } else -1

            for (i in 0 until segments) {
                val x = i * (segW + gap)
                val ratio = i.toFloat() / (segments - 1).coerceAtLeast(1)
                val color = when {
                    i == peakIdx && i >= litCount -> if (ratio > 0.85f) PigColors.DangerRed else Color.White
                    i < litCount -> resolveMeterColor(ratio, style, theme, rainbowPhase, customLow, customMid, customHigh)
                    else -> Color(0x14FFFFFF)
                }
                drawRoundRect(
                    color = color,
                    topLeft = Offset(x, 0f),
                    size = Size(segW, size.height),
                    cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx())
                )
            }
        }
    }
}

@Composable
fun SpectrumFFTVisualizer(
    bands: List<Float>,
    fftStyle: VUMeterStyle,
    theme: AppColorTheme,
    rainbowPhase: Float,
    customLow: String,
    customMid: String,
    customHigh: String,
    modifier: Modifier = Modifier
) {
    Canvas(
        modifier = modifier
            .fillMaxWidth()
            .height(66.dp)
    ) {
        val count = bands.size.coerceAtLeast(1)
        val gap = 3.dp.toPx()
        val barW = (size.width - gap * (count - 1)) / count
        for (i in 0 until count) {
            val norm = bands[i].coerceIn(0.05f, 1f)
            val barH = size.height * norm
            val x = i * (barW + gap)
            val ratio = i.toFloat() / (count - 1).coerceAtLeast(1)
            val barColor = resolveMeterColor(ratio, fftStyle, theme, rainbowPhase, customLow, customMid, customHigh)
            drawRoundRect(
                color = barColor,
                topLeft = Offset(x, size.height - barH),
                size = Size(barW, barH),
                cornerRadius = CornerRadius(3.dp.toPx(), 3.dp.toPx())
            )
        }
    }
}

@Composable
fun AcousticEmblemVisualizer(
    energy: Float,
    isPlaying: Boolean,
    theme: AppColorTheme,
    modifier: Modifier = Modifier
) {
    val baseHeights = listOf(0.35f, 0.62f, 0.84f, 0.56f, 0.34f)
    Box(
        modifier = modifier
            .size(92.dp)
            .clip(RoundedCornerShape(24.dp))
            .background(
                Brush.radialGradient(
                    listOf(theme.primary.copy(alpha = 0.28f), Color(0xFF0E0E13))
                )
            )
            .border(1.dp, theme.primary.copy(alpha = 0.45f), RoundedCornerShape(24.dp)),
        contentAlignment = Alignment.Center
    ) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(5.dp),
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.height(58.dp)
        ) {
            baseHeights.forEachIndexed { idx, base ->
                val boost = if (isPlaying) energy * (if (idx == 2) 0.42f else 0.32f) else 0f
                val frac = (base + boost).coerceIn(0.22f, 1f)
                Box(
                    modifier = Modifier
                        .width(8.dp)
                        .fillMaxHeight(frac)
                        .clip(RoundedCornerShape(4.dp))
                        .background(Brush.verticalGradient(listOf(theme.gold, theme.primary)))
                )
            }
        }
    }
}

/**
 * Clean Pro Volume Deck (0% - 100%, strictly capped at 0 dB) with 20 animated micro-LEDs,
 * instant MUTE button, brushed slider thumb, and 100% button.
 */
@Composable
fun ProVolumeDeck(
    volumePercent: Float,
    volumeDbLabel: String,
    isMuted: Boolean,
    theme: AppColorTheme,
    onVolumeChange: (Float) -> Unit,
    onToggleMute: () -> Unit,
    onMaxVolume: () -> Unit,
    modifier: Modifier = Modifier
) {
    val pctInt = volumePercent.roundToInt().coerceIn(0, 100)
    var trackWidthPx by remember { mutableFloatStateOf(1f) }

    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
            .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(7.dp)
                        .clip(CircleShape)
                        .background(if (isMuted) PigColors.DangerRed else theme.primary)
                )
                Text(
                    text = "VOLUME",
                    fontSize = 10.5.sp,
                    fontWeight = FontWeight.ExtraBold,
                    letterSpacing = 1.sp,
                    color = PigColors.TextSecondary
                )
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(Color(0x6B000000))
                        .padding(horizontal = 6.dp, vertical = 2.dp)
                ) {
                    Text(
                        text = volumeDbLabel,
                        fontSize = 9.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = PigColors.TextMuted
                    )
                }
            }

            if (isMuted) {
                Text(
                    text = "SILENCIADO",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Black,
                    color = PigColors.DangerRed
                )
            } else {
                Row(verticalAlignment = Alignment.Bottom) {
                    Text(
                        text = "$pctInt",
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Black,
                        color = if (pctInt >= 95) theme.secondary else Color.White
                    )
                    Text(
                        text = "%",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.ExtraBold,
                        color = theme.secondary,
                        modifier = Modifier.padding(start = 1.dp, bottom = 2.dp)
                    )
                }
            }
        }

        // 20-segment animated micro-LED volume strip
        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(5.dp)
        ) {
            val leds = 20
            val gap = 3.dp.toPx()
            val w = (size.width - gap * (leds - 1)) / leds
            val litCount = if (isMuted) 0 else ((pctInt / 100f) * leds).roundToInt()
            for (i in 0 until leds) {
                val lit = i < litCount
                val h = if (lit) size.height else size.height * 0.65f
                val y = (size.height - h) / 2f
                val col = if (lit) lerp(theme.primary, theme.gold, i / (leds - 1f)) else Color(0x16FFFFFF)
                drawRoundRect(
                    color = col,
                    topLeft = Offset(i * (w + gap), y),
                    size = Size(w, h),
                    cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx())
                )
            }
        }

        // Controls Row: MUTE | Horizontal Brushed Slider | 100%
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(9.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(width = 42.dp, height = 36.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (isMuted) PigColors.DangerRed else PigColors.SurfaceElevated)
                    .border(
                        1.dp,
                        if (isMuted) Color.White.copy(alpha = 0.35f) else PigColors.BorderSubtle,
                        RoundedCornerShape(10.dp)
                    )
                    .clickable(onClick = onToggleMute),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = if (isMuted) Icons.AutoMirrored.Rounded.VolumeOff else Icons.AutoMirrored.Rounded.VolumeUp,
                    contentDescription = "Mudo",
                    tint = Color.White,
                    modifier = Modifier.size(18.dp)
                )
            }

            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(36.dp)
                    .onSizeChanged { trackWidthPx = it.width.toFloat().coerceAtLeast(1f) }
                    .pointerInput(Unit) {
                        detectTapGestures { offset ->
                            val norm = (offset.x / trackWidthPx).coerceIn(0f, 1f)
                            onVolumeChange((norm * 100f).roundToInt().toFloat())
                        }
                    }
                    .pointerInput(Unit) {
                        detectHorizontalDragGestures { change, _ ->
                            change.consume()
                            val norm = (change.position.x / trackWidthPx).coerceIn(0f, 1f)
                            onVolumeChange((norm * 100f).roundToInt().toFloat())
                        }
                    },
                contentAlignment = Alignment.CenterStart
            ) {
                Canvas(modifier = Modifier.fillMaxWidth().height(32.dp)) {
                    val slotH = 8.dp.toPx()
                    val cy = size.height / 2f
                    val frac = (pctInt / 100f).coerceIn(0f, 1f)
                    val thumbW = 24.dp.toPx()
                    val thumbH = 26.dp.toPx()
                    val usableW = (size.width - thumbW).coerceAtLeast(1f)
                    val thumbX = frac * usableW

                    drawRoundRect(
                        color = PigColors.TrackSlot,
                        topLeft = Offset(0f, cy - slotH / 2f),
                        size = Size(size.width, slotH),
                        cornerRadius = CornerRadius(4.dp.toPx(), 4.dp.toPx())
                    )
                    drawRoundRect(
                        brush = Brush.horizontalGradient(listOf(theme.primary, theme.secondary)),
                        topLeft = Offset(0f, cy - slotH / 2f),
                        size = Size((thumbX + thumbW / 2f).coerceIn(0f, size.width), slotH),
                        cornerRadius = CornerRadius(4.dp.toPx(), 4.dp.toPx()),
                        alpha = if (isMuted) 0.2f else 1f
                    )
                    // Brushed Titanium Slider Cap
                    drawRoundRect(
                        brush = Brush.verticalGradient(
                            listOf(Color(0xFF424656), Color(0xFF1F222C), Color(0xFF2F3340))
                        ),
                        topLeft = Offset(thumbX, cy - thumbH / 2f),
                        size = Size(thumbW, thumbH),
                        cornerRadius = CornerRadius(7.dp.toPx(), 7.dp.toPx())
                    )
                    drawRoundRect(
                        color = if (isMuted) PigColors.DangerRed else theme.gold,
                        topLeft = Offset(thumbX + thumbW / 2f - 1.5.dp.toPx(), cy - 7.dp.toPx()),
                        size = Size(3.dp.toPx(), 14.dp.toPx()),
                        cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx())
                    )
                }
            }

            val isFull = !isMuted && pctInt == 100
            Box(
                modifier = Modifier
                    .size(width = 48.dp, height = 36.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(PigColors.SurfaceElevated)
                    .border(
                        1.dp,
                        if (isFull) theme.primary.copy(alpha = 0.65f) else PigColors.BorderSubtle,
                        RoundedCornerShape(10.dp)
                    )
                    .clickable(onClick = onMaxVolume),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "100%",
                    fontSize = 10.5.sp,
                    fontWeight = FontWeight.Black,
                    color = if (isFull) theme.secondary else PigColors.TextSecondary
                )
            }
        }
    }
}
