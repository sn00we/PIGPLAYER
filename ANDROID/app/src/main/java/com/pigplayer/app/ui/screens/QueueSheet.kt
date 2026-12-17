package com.pigplayer.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.pigplayer.app.model.Track
import com.pigplayer.app.ui.theme.AppColorTheme
import com.pigplayer.app.ui.theme.PigColors

@Composable
fun QueueDialog(
    queue: List<Track>,
    currentIndex: Int,
    theme: AppColorTheme,
    onJumpTo: (Int) -> Unit,
    onMove: (Int, Int) -> Unit,
    onRemove: (Int) -> Unit,
    onDismiss: () -> Unit
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth(0.94f)
                .heightIn(max = 560.dp)
                .clip(RoundedCornerShape(22.dp))
                .background(PigColors.CardBottom)
                .border(1.dp, PigColors.BorderSubtle, RoundedCornerShape(22.dp))
                .padding(16.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "Fila de Reprodução (${queue.size})",
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Black,
                    color = Color.White
                )
                Text(
                    text = "Fechar",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Bold,
                    color = theme.secondary,
                    modifier = Modifier.clickable(onClick = onDismiss)
                )
            }

            Spacer(Modifier.height(10.dp))

            if (queue.isEmpty()) {
                Text(
                    text = "Nenhuma música na fila.",
                    fontSize = 13.sp,
                    color = PigColors.TextSecondary,
                    modifier = Modifier.padding(vertical = 28.dp)
                )
            } else {
                LazyColumn(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    itemsIndexed(queue, key = { idx, t -> "${t.id}_$idx" }) { idx, track ->
                        val isCurrent = idx == currentIndex
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(
                                    if (isCurrent) theme.primary.copy(alpha = 0.16f)
                                    else PigColors.SurfaceElevated
                                )
                                .border(
                                    1.dp,
                                    if (isCurrent) theme.primary.copy(alpha = 0.55f) else PigColors.BorderSubtle,
                                    RoundedCornerShape(12.dp)
                                )
                                .clickable { onJumpTo(idx) }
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
                                    text = track.folderName,
                                    fontSize = 11.sp,
                                    color = PigColors.TextSecondary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            if (idx > 0) {
                                IconButton(onClick = { onMove(idx, idx - 1) }, modifier = Modifier.size(28.dp)) {
                                    Icon(Icons.Rounded.ArrowUpward, "Subir", tint = PigColors.TextSecondary, modifier = Modifier.size(16.dp))
                                }
                            }
                            if (idx < queue.lastIndex) {
                                IconButton(onClick = { onMove(idx, idx + 1) }, modifier = Modifier.size(28.dp)) {
                                    Icon(Icons.Rounded.ArrowDownward, "Descer", tint = PigColors.TextSecondary, modifier = Modifier.size(16.dp))
                                }
                            }
                            if (!isCurrent) {
                                IconButton(onClick = { onRemove(idx) }, modifier = Modifier.size(28.dp)) {
                                    Icon(Icons.Rounded.Close, "Remover", tint = PigColors.DangerRed, modifier = Modifier.size(16.dp))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
