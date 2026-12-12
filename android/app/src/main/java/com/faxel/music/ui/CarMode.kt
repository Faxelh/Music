package com.faxel.music.ui

import android.speech.tts.TextToSpeech
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.VolumeOff
import androidx.compose.material.icons.rounded.VolumeUp
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.faxel.music.R
import com.faxel.music.data.str
import com.faxel.music.playback.PlayerConnection

/**
 * Mode voiture : écran sombre, gros textes et gros boutons. Glisser à gauche ou à droite change
 * de morceau, toucher l'écran met en pause. Le titre peut être annoncé à voix haute.
 */
@Composable
fun CarModeScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    var announce by remember { mutableStateOf(true) }
    val tts = remember { TextToSpeech(context.applicationContext) {} }
    DisposableEffect(Unit) {
        view.keepScreenOn = true
        onDispose {
            view.keepScreenOn = false
            runCatching { tts.stop(); tts.shutdown() }
        }
    }
    val song = PlayerConnection.current
    // Annonce du titre à chaque changement de morceau.
    var first by remember { mutableStateOf(true) }
    LaunchedEffect(PlayerConnection.currentId) {
        if (first) { first = false; return@LaunchedEffect }
        val now = PlayerConnection.current ?: return@LaunchedEffect
        if (announce) runCatching { tts.speak(now.title + ", " + now.artist, TextToSpeech.QUEUE_FLUSH, null, "car") }
    }
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        var dragged = 0f
        Box(
            Modifier.fillMaxSize().background(Color.Black)
                .pointerInput(Unit) {
                    detectHorizontalDragGestures(
                        onDragStart = { dragged = 0f },
                        onHorizontalDrag = { _, amount -> dragged += amount },
                        onDragEnd = {
                            if (dragged < -120f) PlayerConnection.next()
                            else if (dragged > 120f) PlayerConnection.previous()
                        },
                    )
                }
                .clickable { PlayerConnection.toggle() }
                .systemBarsPadding()
                .padding(24.dp),
        ) {
            Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    RoundIcon(Icons.Rounded.Close, 60) { onClose() }
                    RoundIcon(if (announce) Icons.Rounded.VolumeUp else Icons.Rounded.VolumeOff, 60) { announce = !announce }
                }
                Spacer(Modifier.weight(1f))
                if (song != null) {
                    Artwork(song, 150.dp, RoundedCornerShape(20.dp))
                    Spacer(Modifier.size(20.dp))
                    Text(song.title, color = Color.White, fontSize = 32.sp, fontWeight = FontWeight.Black,
                        textAlign = TextAlign.Center, maxLines = 3, overflow = TextOverflow.Ellipsis)
                    Spacer(Modifier.size(8.dp))
                    Text(song.artist, color = Color.White.copy(alpha = 0.65f), fontSize = 20.sp, maxLines = 1,
                        overflow = TextOverflow.Ellipsis)
                }
                Spacer(Modifier.weight(1f))
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
                    RoundIcon(Icons.Rounded.SkipPrevious, 96) { PlayerConnection.previous() }
                    RoundIcon(if (PlayerConnection.isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow, 120, main = true) {
                        PlayerConnection.toggle()
                    }
                    RoundIcon(Icons.Rounded.SkipNext, 96) { PlayerConnection.next() }
                }
                Spacer(Modifier.size(16.dp))
                Text(str(R.string.car_hint), color = Color.White.copy(alpha = 0.45f), fontSize = 14.sp, textAlign = TextAlign.Center)
            }
        }
    }
}

@Composable
private fun RoundIcon(icon: ImageVector, size: Int, main: Boolean = false, onClick: () -> Unit) {
    Box(
        Modifier.size(size.dp)
            .background(if (main) Color.White else Color.White.copy(alpha = 0.14f), CircleShape)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, null, tint = if (main) Color.Black else Color.White, modifier = Modifier.size((size * 0.45f).dp))
    }
}
