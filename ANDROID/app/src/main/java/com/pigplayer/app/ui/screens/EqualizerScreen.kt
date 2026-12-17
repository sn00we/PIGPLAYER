package com.pigplayer.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.layout
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.pigplayer.app.audio.PlayerUiState
import com.pigplayer.app.model.CustomEQPreset
import com.pigplayer.app.model.EQPreset
import com.pigplayer.app.model.LiveReverbMode
import com.pigplayer.app.ui.theme.PigColors
import kotlin.math.roundToInt

@Composable
fun EqualizerScreen(
    state: PlayerUiState,
    onSetEqEnabled: (Boolean) -> Unit,
    onApplyFlat: () -> Unit,
    onToggleLoudness: () -> Unit,
    onApplyPreset: (EQPreset) -> Unit,
    onApplyCustomPreset: (CustomEQPreset) -> Unit,
    onSaveCustomPreset: (String) -> Unit,
    onDeleteCustomPreset: (String) -> Unit,
    onBandGainChange: (Int, Float) -> Unit,
    onBassBoostChange: (Float) -> Unit,
    onReverbModeChange: (LiveReverbMode) -> Unit,
    onReverbMixChange: (Float) -> Unit,
    onAntiClipChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier
) {
    val theme = state.colorTheme
    var showSaveDialog by remember { mutableStateOf(false) }
    var presetNameInput by remember { mutableStateOf("") }

    Column(
        modifier = modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        // Header Card
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column {
                    Text("EQUALIZADOR 10 BANDAS", fontSize = 13.sp, fontWeight = FontWeight.Black, color = Color.White)
                    Text("Preset: ${state.activePresetDisplayName}", fontSize = 11.5.sp, color = theme.secondary)
                }
                Switch(
                    checked = state.eqEnabled,
                    onCheckedChange = onSetEqEnabled,
                    colors = SwitchDefaults.colors(checkedThumbColor = Color.Black, checkedTrackColor = theme.primary)
                )
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                val flatActive = state.selectedPreset == EQPreset.FLAT && state.activeCustomPresetId == null && !state.loudnessEnabled
                EqQuickActionBtn(
                    text = "FLAT",
                    active = flatActive,
                    accent = theme.primary,
                    modifier = Modifier.weight(1f),
                    onClick = onApplyFlat
                )
                EqQuickActionBtn(
                    text = if (state.loudnessEnabled) "⚡ LOUD: ON" else "⚡ LOUDNESS",
                    active = state.loudnessEnabled,
                    accent = theme.secondary,
                    modifier = Modifier.weight(1.3f),
                    onClick = onToggleLoudness
                )
                EqQuickActionBtn(
                    text = "★ Salvar",
                    active = false,
                    accent = theme.gold,
                    modifier = Modifier.weight(1f),
                    onClick = { presetNameInput = ""; showSaveDialog = true }
                )
            }

            // Preset Chips Row
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(7.dp)
            ) {
                state.customPresets.forEach { cp ->
                    val active = state.activeCustomPresetId == cp.id
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(if (active) theme.primary else PigColors.SurfaceElevated)
                            .border(1.dp, if (active) theme.gold else PigColors.BorderSubtle, RoundedCornerShape(999.dp))
                            .clickable { onApplyCustomPreset(cp) }
                            .padding(horizontal = 12.dp, vertical = 7.dp)
                    ) {
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("★ ${cp.name}", fontSize = 11.5.sp, fontWeight = FontWeight.Bold, color = if (active) Color.Black else theme.gold)
                            Text(
                                "✕",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Black,
                                color = if (active) Color.Black else PigColors.DangerRed,
                                modifier = Modifier.clickable { onDeleteCustomPreset(cp.id) }
                            )
                        }
                    }
                }

                EQPreset.entries.filter { it != EQPreset.CUSTOM }.forEach { preset ->
                    val active = state.selectedPreset == preset && state.activeCustomPresetId == null
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(if (active) theme.primary else PigColors.SurfaceElevated)
                            .border(1.dp, if (active) Color.Transparent else PigColors.BorderSubtle, RoundedCornerShape(999.dp))
                            .clickable { onApplyPreset(preset) }
                            .padding(horizontal = 12.dp, vertical = 7.dp)
                    ) {
                        Text(
                            text = preset.label,
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (active) Color.Black else Color.White
                        )
                    }
                }
            }
        }

        // 10-Band Vertical Graphic Sliders
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
                .alpha(if (state.eqEnabled) 1f else 0.45f)
                .padding(horizontal = 6.dp, vertical = 12.dp),
            horizontalArrangement = Arrangement.SpaceEvenly
        ) {
            EQPreset.BAND_LABELS.forEachIndexed { idx, label ->
                val gain = state.bandGains.getOrElse(idx) { 0f }
                val gInt = gain.roundToInt()
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.weight(1f)
                ) {
                    Text(
                        text = if (gInt > 0) "+$gInt" else "$gInt",
                        fontSize = 9.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (gInt != 0) theme.secondary else PigColors.TextMuted,
                        textAlign = TextAlign.Center
                    )
                    Spacer(Modifier.height(4.dp))
                    VerticalBandSlider(
                        value = gain,
                        enabled = state.eqEnabled,
                        accent = theme.primary,
                        onValueChange = { onBandGainChange(idx, it.roundToInt().toFloat()) }
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = label,
                        fontSize = 9.5.sp,
                        fontWeight = FontWeight.ExtraBold,
                        color = PigColors.TextSecondary,
                        textAlign = TextAlign.Center
                    )
                }
            }
        }

        // 60 Hz Bass Boost + Anti-Clip Card
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text("GRAVE PROFUNDO (60 Hz)", fontSize = 11.5.sp, fontWeight = FontWeight.ExtraBold, color = Color.White)
                Text("+${state.bassBoostDB.roundToInt()} dB", fontSize = 12.sp, fontWeight = FontWeight.Black, color = theme.secondary)
            }
            Slider(
                value = state.bassBoostDB,
                onValueChange = { onBassBoostChange(it.roundToInt().toFloat()) },
                valueRange = 0f..12f,
                enabled = state.eqEnabled,
                colors = SliderDefaults.colors(
                    thumbColor = theme.gold,
                    activeTrackColor = theme.primary,
                    inactiveTrackColor = PigColors.TrackSlot
                )
            )
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text("Limiter Anti-Clip (Estúdio)", fontSize = 12.5.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    Text("Evita distorção nos picos mantendo a voz limpa", fontSize = 11.sp, color = PigColors.TextSecondary)
                }
                Switch(
                    checked = state.antiClipEnabled,
                    onCheckedChange = onAntiClipChange,
                    colors = SwitchDefaults.colors(checkedThumbColor = Color.Black, checkedTrackColor = theme.primary)
                )
            }
        }

        // Live Stage / Trio Elétrico / Arena Parallel Aux Send Reverb Card
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Column {
                    Text("AMBIÊNCIA AO VIVO / TRIO ELÉTRICO", fontSize = 12.sp, fontWeight = FontWeight.Black, color = Color.White)
                    Text(state.liveReverbMode.subtitle, fontSize = 11.sp, color = PigColors.TextSecondary)
                }
                Text(
                    text = if (state.liveReverbMode == LiveReverbMode.OFF) "OFF" else "${state.liveReverbMix.roundToInt()}%",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Black,
                    color = if (state.liveReverbMode == LiveReverbMode.OFF) PigColors.TextMuted else theme.secondary
                )
            }

            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
                LiveReverbMode.entries.forEach { mode ->
                    val active = state.liveReverbMode == mode
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .background(if (active) theme.primary else PigColors.SurfaceElevated)
                            .border(1.dp, if (active) Color.Transparent else PigColors.BorderSubtle, RoundedCornerShape(10.dp))
                            .clickable { onReverbModeChange(mode) }
                            .padding(vertical = 9.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = mode.label,
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.Black,
                            color = if (active) Color.Black else Color.White,
                            maxLines = 1
                        )
                    }
                }
            }

            if (state.liveReverbMode != LiveReverbMode.OFF) {
                Slider(
                    value = state.liveReverbMix,
                    onValueChange = { onReverbMixChange(it.roundToInt().toFloat()) },
                    valueRange = 5f..60f,
                    colors = SliderDefaults.colors(
                        thumbColor = theme.gold,
                        activeTrackColor = theme.primary,
                        inactiveTrackColor = PigColors.TrackSlot
                    )
                )
            }
        }

        Spacer(Modifier.height(14.dp))
    }

    if (showSaveDialog) {
        AlertDialog(
            onDismissRequest = { showSaveDialog = false },
            containerColor = PigColors.CardTop,
            title = { Text("Salvar Preset de EQ", color = Color.White, fontWeight = FontWeight.Bold) },
            text = {
                OutlinedTextField(
                    value = presetNameInput,
                    onValueChange = { presetNameInput = it },
                    placeholder = { Text("Ex.: Meu Carro, Caixa Bob", color = PigColors.TextMuted) },
                    singleLine = true
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    onSaveCustomPreset(presetNameInput)
                    showSaveDialog = false
                }) { Text("Salvar", color = theme.secondary, fontWeight = FontWeight.Bold) }
            },
            dismissButton = {
                TextButton(onClick = { showSaveDialog = false }) { Text("Cancelar", color = PigColors.TextSecondary) }
            }
        )
    }
}

@Composable
private fun EqQuickActionBtn(
    text: String,
    active: Boolean,
    accent: Color,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Box(
        modifier = modifier
            .height(34.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(if (active) accent else PigColors.SurfaceElevated)
            .border(1.dp, if (active) Color.Transparent else PigColors.BorderSubtle, RoundedCornerShape(10.dp))
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            fontSize = 11.sp,
            fontWeight = FontWeight.Black,
            color = if (active) Color.Black else Color.White,
            maxLines = 1
        )
    }
}

@Composable
private fun VerticalBandSlider(
    value: Float,
    enabled: Boolean,
    accent: Color,
    onValueChange: (Float) -> Unit
) {
    Slider(
        value = value,
        onValueChange = onValueChange,
        valueRange = -12f..12f,
        enabled = enabled,
        colors = SliderDefaults.colors(
            thumbColor = Color.White,
            activeTrackColor = accent,
            inactiveTrackColor = PigColors.TrackSlot
        ),
        modifier = Modifier
            .graphicsLayer {
                rotationZ = 270f
                transformOrigin = TransformOrigin(0f, 0f)
            }
            .layout { measurable, constraints ->
                val placeable = measurable.measure(
                    Constraints(
                        minWidth = constraints.minHeight,
                        maxWidth = constraints.maxHeight,
                        minHeight = constraints.minWidth,
                        maxHeight = constraints.maxWidth
                    )
                )
                layout(placeable.height, placeable.width) {
                    placeable.place(-placeable.width, 0)
                }
            }
            .width(136.dp)
            .height(32.dp)
    )
}
