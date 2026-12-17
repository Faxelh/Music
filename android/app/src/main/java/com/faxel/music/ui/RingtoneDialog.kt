package com.faxel.music.ui

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import com.faxel.music.R
import java.io.File

/** Fabrique une sonnerie : extrait du morceau, rangé dans les sonneries du téléphone, puis défini. */
object RingtoneMaker {
    /** Copie l'extrait dans Sonneries / Notifications / Alarmes et renvoie son adresse. */
    fun install(context: Context, file: File, title: String, type: Int): Uri? = runCatching {
        val folder = when (type) {
            RingtoneManager.TYPE_NOTIFICATION -> Environment.DIRECTORY_NOTIFICATIONS
            RingtoneManager.TYPE_ALARM -> Environment.DIRECTORY_ALARMS
            else -> Environment.DIRECTORY_RINGTONES
        }
        val safe = title.replace(Regex("""[\\/:*?"<>|]"""), " ").trim().take(60).ifBlank { "Sonnerie" }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, "$safe.m4a")
            put(MediaStore.MediaColumns.MIME_TYPE, "audio/mp4")
            put(MediaStore.MediaColumns.TITLE, safe)
            put(MediaStore.Audio.Media.IS_RINGTONE, type == RingtoneManager.TYPE_RINGTONE)
            put(MediaStore.Audio.Media.IS_NOTIFICATION, type == RingtoneManager.TYPE_NOTIFICATION)
            put(MediaStore.Audio.Media.IS_ALARM, type == RingtoneManager.TYPE_ALARM)
            put(MediaStore.Audio.Media.IS_MUSIC, false)
        }
        val resolver = context.contentResolver
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            values.put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            val uri = resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values) ?: return null
            resolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out) } }
            uri
        } else {
            @Suppress("DEPRECATION")
            val dir = Environment.getExternalStoragePublicDirectory(folder).apply { mkdirs() }
            var target = File(dir, "$safe.m4a")
            var n = 2
            while (target.exists()) { target = File(dir, "$safe $n.m4a"); n++ }
            file.copyTo(target)
            @Suppress("DEPRECATION")
            values.put(MediaStore.MediaColumns.DATA, target.absolutePath)
            resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
        }
    }.getOrNull()

    /** Vrai si l'app a le droit de changer la sonnerie (autorisation « Modifier les paramètres système »). */
    fun canSet(context: Context): Boolean = Settings.System.canWrite(context)

    fun set(context: Context, uri: Uri, type: Int): Boolean = runCatching {
        RingtoneManager.setActualDefaultRingtoneUri(context, type, uri)
        true
    }.getOrDefault(false)

    fun askPermission(context: Context) {
        runCatching {
            context.startActivity(
                Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS, Uri.parse("package:" + context.packageName))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        }
    }
}

private fun clock(ms: Long): String {
    val s = (ms / 1000).toInt()
    return "%d:%02d".format(s / 60, s % 60)
}

/** Fenêtre « Définir comme sonnerie » : début, durée, type, écoute, puis réglage du téléphone. */
@androidx.annotation.OptIn(UnstableApi::class)
@Composable
fun RingtoneDialog(source: Uri, title: String, durationMs: Long, onClose: () -> Unit) {
    val context = LocalContext.current
    val total = durationMs.coerceAtLeast(1_000L)
    val lengths = listOf(20_000L, 30_000L, 40_000L)
    var length by remember { mutableLongStateOf(minOf(30_000L, total)) }
    // Par défaut vers le premier tiers : souvent le refrain, rarement le silence du début.
    var start by remember { mutableFloatStateOf(if (total > 90_000L) total * 0.3f else 0f) }
    var type by remember { mutableIntStateOf(RingtoneManager.TYPE_RINGTONE) }
    var working by remember { mutableStateOf(false) }
    var installed by remember { mutableStateOf<Uri?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var needsPermission by remember { mutableStateOf(false) }
    var playing by remember { mutableStateOf(false) }
    val player = remember { arrayOfNulls<MediaPlayer>(1) }
    val handler = remember { Handler(Looper.getMainLooper()) }
    val maxStart = (total - length).coerceAtLeast(0L).toFloat()

    fun stopPreview() {
        handler.removeCallbacksAndMessages(null)
        runCatching { player[0]?.stop() }
        runCatching { player[0]?.release() }
        player[0] = null
        playing = false
    }
    DisposableEffect(Unit) { onDispose { stopPreview() } }

    fun applyTone(uri: Uri) {
        if (RingtoneMaker.canSet(context)) {
            message = if (RingtoneMaker.set(context, uri, type)) context.getString(R.string.rt_done) else context.getString(R.string.rt_failed)
            needsPermission = false
        } else {
            needsPermission = true
            message = context.getString(R.string.rt_permission)
        }
    }

    AlertDialog(
        onDismissRequest = { if (!working) onClose() },
        title = { Text(stringResource(R.string.rt_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(title, fontWeight = FontWeight.SemiBold, maxLines = 2)
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(
                        RingtoneManager.TYPE_RINGTONE to R.string.rt_ringtone,
                        RingtoneManager.TYPE_NOTIFICATION to R.string.rt_notification,
                        RingtoneManager.TYPE_ALARM to R.string.rt_alarm,
                    ).forEach { (id, label) ->
                        val on = type == id
                        Text(
                            stringResource(label), fontSize = 13.sp,
                            color = if (on) Color.Black else MaterialTheme.colorScheme.onSurface,
                            modifier = Modifier.clip(RoundedCornerShape(50))
                                .background(if (on) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.1f))
                                .clickable(enabled = !working) { type = id; installed = null }
                                .padding(horizontal = 12.dp, vertical = 6.dp),
                        )
                    }
                }
                Text(stringResource(R.string.rt_length), fontSize = 13.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    lengths.filter { it <= total + 1_000 }.forEach { value ->
                        val on = length == value
                        Text(
                            "${value / 1000} s", fontSize = 13.sp,
                            color = if (on) Color.Black else MaterialTheme.colorScheme.onSurface,
                            modifier = Modifier.clip(RoundedCornerShape(50))
                                .background(if (on) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.1f))
                                .clickable(enabled = !working) {
                                    length = value
                                    start = start.coerceAtMost((total - value).coerceAtLeast(0L).toFloat())
                                    installed = null
                                }
                                .padding(horizontal = 12.dp, vertical = 6.dp),
                        )
                    }
                }
                Text(stringResource(R.string.rt_from, clock(start.toLong()), clock(start.toLong() + length)), fontSize = 13.sp)
                if (maxStart > 0f) {
                    Slider(value = start.coerceIn(0f, maxStart), onValueChange = { start = it; installed = null }, valueRange = 0f..maxStart, enabled = !working)
                }
                OutlinedButton(onClick = {
                    if (playing) stopPreview() else {
                        stopPreview()
                        runCatching {
                            val mp = MediaPlayer()
                            mp.setDataSource(context, source)
                            mp.prepare()
                            mp.seekTo(start.toInt())
                            mp.start()
                            player[0] = mp
                            playing = true
                            handler.postDelayed({ stopPreview() }, length)
                        }.onFailure { stopPreview() }
                    }
                }, enabled = !working) { Text(stringResource(if (playing) R.string.rt_stop else R.string.rt_listen)) }
                if (working) LinearProgressIndicator(Modifier.fillMaxWidth())
                message?.let { Text(it, fontSize = 13.sp, color = if (needsPermission) Color(0xFFFF9F0A) else MaterialTheme.colorScheme.primary) }
                if (needsPermission) {
                    TextButton(onClick = { RingtoneMaker.askPermission(context) }) { Text(stringResource(R.string.rt_allow)) }
                }
            }
        },
        confirmButton = {
            TextButton(enabled = !working, onClick = {
                stopPreview()
                installed?.let { applyTone(it); return@TextButton }
                working = true
                message = null
                val out = File(context.cacheDir, "sonnerie-${System.currentTimeMillis()}.m4a")
                val begin = start.toLong()
                val item = MediaItem.Builder().setUri(source)
                    .setClippingConfiguration(
                        MediaItem.ClippingConfiguration.Builder().setStartPositionMs(begin).setEndPositionMs(begin + length).build()
                    ).build()
                val edited = EditedMediaItem.Builder(item).setRemoveVideo(true).build()
                runCatching {
                    Transformer.Builder(context)
                        .setAudioMimeType(MimeTypes.AUDIO_AAC)
                        .addListener(object : Transformer.Listener {
                            override fun onCompleted(composition: Composition, result: ExportResult) {
                                val uri = RingtoneMaker.install(context, out, title, type)
                                out.delete()
                                working = false
                                if (uri == null) message = context.getString(R.string.rt_failed) else { installed = uri; applyTone(uri) }
                            }
                            override fun onError(composition: Composition, result: ExportResult, exception: ExportException) {
                                out.delete()
                                working = false
                                message = context.getString(R.string.rt_failed)
                            }
                        })
                        .build()
                        .start(edited, out.absolutePath)
                }.onFailure {
                    working = false
                    message = context.getString(R.string.rt_failed)
                }
            }) { Text(stringResource(R.string.rt_set)) }
        },
        dismissButton = { TextButton(enabled = !working, onClick = onClose) { Text(stringResource(R.string.rt_close)) } },
    )
}
