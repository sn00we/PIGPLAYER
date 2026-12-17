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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.pigplayer.app.audio.PlayerUiState
import com.pigplayer.app.model.TimeFormatter
import com.pigplayer.app.model.VUMeterStyle
import com.pigplayer.app.ui.theme.AppColorTheme
import com.pigplayer.app.ui.theme.PigColors

@Composable
fun SettingsScreen(
    state: PlayerUiState,
    wifiRunning: Boolean,
    wifiUrl: String?,
    wifiUploadedCount: Int,
    onSelectTheme: (AppColorTheme) -> Unit,
    onSelectVuStyle: (VUMeterStyle) -> Unit,
    onSetVuCustomColors: (String?, String?, String?) -> Unit,
    onSetShowFFT: (Boolean) -> Unit,
    onSelectFftStyle: (VUMeterStyle) -> Unit,
    onSetFftCustomColors: (String?, String?, String?) -> Unit,
    onSetShowMiniPlayer: (Boolean) -> Unit,
    onSetSubsonicFilter: (Boolean) -> Unit,
    onSetKeepScreenAwake: (Boolean) -> Unit,
    onSetSleepTimer: (Int) -> Unit,
    onToggleWifiServer: () -> Unit,
    modifier: Modifier = Modifier
) {
    val theme = state.colorTheme

    Column(
        modifier = modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        // 1. Dashboard LED Color Theme
        SettingsCard(title = "COR DO PAINEL (5 TEMAS)") {
            Text(state.colorTheme.label, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = theme.secondary)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                AppColorTheme.entries.forEach { t ->
                    val active = state.colorTheme == t
                    Box(
                        modifier = Modifier
                            .size(38.dp)
                            .clip(CircleShape)
                            .background(Brush.linearGradient(listOf(t.primary, t.secondary)))
                            .border(
                                width = if (active) 3.dp else 1.dp,
                                color = if (active) Color.White else PigColors.BorderSubtle,
                                shape = CircleShape
                            )
                            .clickable { onSelectTheme(t) }
                    )
                }
            }
        }

        // 2. VU Meter Color Style
        SettingsCard(title = "CORES DO MEDIDOR VU") {
            StylePickerList(
                selected = state.vuStyle,
                accent = theme.primary,
                onSelect = onSelectVuStyle
            )
            if (state.vuStyle == VUMeterStyle.CUSTOM_COLORS) {
                CustomThreeColorRow(
                    lowHex = state.vuCustomLow,
                    midHex = state.vuCustomMid,
                    highHex = state.vuCustomHigh,
                    onPickLow = { onSetVuCustomColors(it, null, null) },
                    onPickMid = { onSetVuCustomColors(null, it, null) },
                    onPickHigh = { onSetVuCustomColors(null, null, it) }
                )
            }
        }

        // 3. Optional Visuals (OFF by default to keep UI clean!)
        SettingsCard(title = "RECURSOS VISUAIS (OPCIONAIS)") {
            ToggleRow(
                title = "Espectro FFT (20 Barras)",
                subtitle = "Substitui o emblema por barras reais da frequência",
                checked = state.showSpectrumFFT,
                accent = theme.primary,
                onCheckedChange = onSetShowFFT
            )
            if (state.showSpectrumFFT) {
                Text("CORES DO ESPECTRO FFT", fontSize = 10.5.sp, fontWeight = FontWeight.ExtraBold, color = PigColors.TextSecondary)
                StylePickerList(
                    selected = state.fftStyle,
                    accent = theme.secondary,
                    onSelect = onSelectFftStyle
                )
                if (state.fftStyle == VUMeterStyle.CUSTOM_COLORS) {
                    CustomThreeColorRow(
                        lowHex = state.fftCustomLow,
                        midHex = state.fftCustomMid,
                        highHex = state.fftCustomHigh,
                        onPickLow = { onSetFftCustomColors(it, null, null) },
                        onPickMid = { onSetFftCustomColors(null, it, null) },
                        onPickHigh = { onSetFftCustomColors(null, null, it) }
                    )
                }
            }
            ToggleRow(
                title = "Mini-Player nas Abas",
                subtitle = "Barra compacta ao navegar em Pastas, EQ e Config",
                checked = state.showMiniPlayer,
                accent = theme.primary,
                onCheckedChange = onSetShowMiniPlayer
            )
        }

        // 4. Sleep Timer
        SettingsCard(title = "SLEEP TIMER (DESLIGAR SOZINHO)") {
            if (state.sleepRemainingSeconds > 0) {
                Text(
                    text = "Restante: ${TimeFormatter.formatCountdown(state.sleepRemainingSeconds)} (fade-out suave)",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = theme.gold
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(7.dp), modifier = Modifier.fillMaxWidth()) {
                listOf(0 to "OFF", 15 to "15m", 30 to "30m", 45 to "45m", 60 to "60m").forEach { (mins, label) ->
                    val active = (mins == 0 && state.sleepRemainingSeconds == 0) ||
                        (mins > 0 && state.sleepRemainingSeconds in ((mins - 1) * 60 + 1)..(mins * 60))
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(10.dp))
                            .background(if (active) theme.primary else PigColors.SurfaceElevated)
                            .border(1.dp, if (active) Color.Transparent else PigColors.BorderSubtle, RoundedCornerShape(10.dp))
                            .clickable { onSetSleepTimer(mins) }
                            .padding(vertical = 9.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(label, fontSize = 11.5.sp, fontWeight = FontWeight.Black, color = if (active) Color.Black else Color.White)
                    }
                }
            }
        }

        // 5. Audio Hi-Fi & Car/Tablet Options
        SettingsCard(title = "ÁUDIO HI-FI & PAINEL / CARRO") {
            ToggleRow(
                title = "Filtro Subsônico 30 Hz",
                subtitle = "Limpa vibrações inaudíveis abaixo de 30 Hz para proteger alto-falantes",
                checked = state.subsonicFilterEnabled,
                accent = theme.primary,
                onCheckedChange = onSetSubsonicFilter
            )
            ToggleRow(
                title = "Manter Tela Acesa",
                subtitle = "Ideal para tablet, mesa de som ou painel automotivo",
                checked = state.keepScreenAwake,
                accent = theme.primary,
                onCheckedChange = onSetKeepScreenAwake
            )
        }

        // 6. Local Wi-Fi Transfer
        SettingsCard(title = "TRANSFERÊNCIA DE MÚSICAS VIA WI-FI") {
            Text(
                text = if (wifiRunning && wifiUrl != null) {
                    "Servidor ativo! Abra no PC ou outro celular na mesma rede:\n$wifiUrl"
                } else {
                    "Envie MP3, M4A, FLAC ou WAV sem cabo direto pelo navegador do PC."
                },
                fontSize = 12.sp,
                color = if (wifiRunning) theme.gold else PigColors.TextSecondary
            )
            if (wifiUploadedCount > 0) {
                Text("$wifiUploadedCount música(s) recebida(s) nesta sessão.", fontSize = 11.5.sp, color = PigColors.StudioGreen)
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(42.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (wifiRunning) PigColors.DangerRed else theme.primary)
                    .clickable(onClick = onToggleWifiServer),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = if (wifiRunning) "Parar Servidor Wi-Fi" else "Ativar Envio via Wi-Fi",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Black,
                    color = if (wifiRunning) Color.White else Color.Black
                )
            }
        }

        Spacer(Modifier.height(14.dp))
    }
}

@Composable
private fun SettingsCard(title: String, content: @Composable () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(Brush.verticalGradient(listOf(PigColors.CardTop, PigColors.CardBottom)))
            .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(16.dp))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Text(title, fontSize = 11.sp, fontWeight = FontWeight.Black, letterSpacing = 0.8.sp, color = PigColors.TextSecondary)
        content()
    }
}

@Composable
private fun ToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    accent: Color,
    onCheckedChange: (Boolean) -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f).padding(end = 10.dp)) {
            Text(title, fontSize = 13.sp, fontWeight = FontWeight.Bold, color = Color.White)
            Text(subtitle, fontSize = 11.sp, color = PigColors.TextSecondary)
        }
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(checkedThumbColor = Color.Black, checkedTrackColor = accent)
        )
    }
}

@Composable
private fun StylePickerList(
    selected: VUMeterStyle,
    accent: Color,
    onSelect: (VUMeterStyle) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        VUMeterStyle.entries.forEach { style ->
            val active = selected == style
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (active) accent.copy(alpha = 0.22f) else PigColors.SurfaceElevated)
                    .border(1.dp, if (active) accent else PigColors.BorderSubtle, RoundedCornerShape(10.dp))
                    .clickable { onSelect(style) }
                    .padding(horizontal = 12.dp, vertical = 9.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(style.label, fontSize = 12.sp, fontWeight = FontWeight.Bold, color = Color.White)
                if (active) Text("✓", fontSize = 13.sp, fontWeight = FontWeight.Black, color = accent)
            }
        }
    }
}

@Composable
private fun CustomThreeColorRow(
    lowHex: String,
    midHex: String,
    highHex: String,
    onPickLow: (String) -> Unit,
    onPickMid: (String) -> Unit,
    onPickHigh: (String) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        ColorPalettePicker("Início (Baixo)", lowHex, onPickLow)
        ColorPalettePicker("Meio", midHex, onPickMid)
        ColorPalettePicker("Pico (Alto)", highHex, onPickHigh)
    }
}

@Composable
private fun ColorPalettePicker(label: String, selectedHex: String, onPick: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Text(label, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = PigColors.TextSecondary)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            PigColors.CustomColorPalette.forEach { hex ->
                val isSelected = selectedHex.equals(hex, ignoreCase = true)
                Box(
                    modifier = Modifier
                        .size(28.dp)
                        .clip(CircleShape)
                        .background(PigColors.parseHex(hex))
                        .border(if (isSelected) 2.5.dp else 1.dp, if (isSelected) Color.White else PigColors.BorderSubtle, CircleShape)
                        .clickable { onPick(hex) }
                )
            }
        }
    }
}
