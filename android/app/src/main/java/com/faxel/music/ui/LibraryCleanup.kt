package com.faxel.music.ui

import com.faxel.music.R
import android.app.Activity
import com.faxel.music.data.str
import android.app.RecoverableSecurityException
import android.os.Build
import android.provider.MediaStore
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.faxel.music.data.MusicRepository
import com.faxel.music.data.Song
import com.faxel.music.playback.PlayerConnection
import java.io.File

/** Copies du même morceau : même titre, même artiste, durées à 2 s près. */
private fun duplicateGroups(songs: List<Song>): List<List<Song>> {
    val buckets = songs.groupBy { it.title.trim().lowercase() + "|" + it.artist.trim().lowercase() }
    val result = mutableListOf<List<Song>>()
    for (list in buckets.values) {
        if (list.size < 2) continue
        val sorted = list.sortedBy { it.duration }
        var current = mutableListOf<Song>()
        for (song in sorted) {
            if (current.isNotEmpty() && song.duration - current.last().duration > 2000) {
                if (current.size > 1) result += current
                current = mutableListOf()
            }
            current += song
        }
        if (current.size > 1) result += current
    }
    return result.sortedBy { it.first().title.lowercase() }
}

/** La copie à garder : le fichier le plus lourd. */
private fun bestCopy(group: List<Song>): Song = group.maxByOrNull { File(it.path).length() } ?: group.first()

@Composable
fun LibraryCleanupDialog(onDismiss: () -> Unit) {
    val context = LocalContext.current
    val groups = remember(MusicRepository.songs) { duplicateGroups(MusicRepository.songs) }
    val extras = remember(groups) {
        groups.flatMap { group ->
            val keep = bestCopy(group)
            group.filter { it.id != keep.id }
        }
    }
    var confirm by remember { mutableStateOf(false) }
    var pending by remember { mutableStateOf<List<Song>>(emptyList()) }

    fun forgetAll(list: List<Song>) {
        list.forEach { song ->
            PlayerConnection.forget(song)
            MusicRepository.forget(song)
        }
        Toast.makeText(context, str(R.string.lc_deleted, list.size), Toast.LENGTH_SHORT).show()
    }

    val request = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            if (Build.VERSION.SDK_INT >= 30) {
                forgetAll(pending)
            } else {
                val resolver = context.contentResolver
                val done = pending.filter { song -> runCatching { resolver.delete(song.uri, null, null) > 0 }.getOrDefault(false) }
                if (done.isNotEmpty()) forgetAll(done)
            }
        }
        pending = emptyList()
    }

    fun delete(list: List<Song>) {
        pending = list
        val resolver = context.contentResolver
        if (Build.VERSION.SDK_INT >= 30) {
            // Android demande lui-même la confirmation pour supprimer les fichiers.
            val sender = MediaStore.createDeleteRequest(resolver, list.map { it.uri }).intentSender
            request.launch(IntentSenderRequest.Builder(sender).build())
            return
        }
        val done = mutableListOf<Song>()
        for (song in list) {
            try {
                if (resolver.delete(song.uri, null, null) > 0) done += song
            } catch (e: SecurityException) {
                if (Build.VERSION.SDK_INT >= 29 && e is RecoverableSecurityException) {
                    pending = list - done.toSet()
                    if (done.isNotEmpty()) forgetAll(done)
                    request.launch(IntentSenderRequest.Builder(e.userAction.actionIntent.intentSender).build())
                    return
                }
            }
        }
        if (done.isNotEmpty()) forgetAll(done)
        else Toast.makeText(context, str(R.string.lc_delete_failed), Toast.LENGTH_LONG).show()
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(str(R.string.lc_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("${MusicRepository.songs.size} morceaux · ${MusicRepository.songs.count { !it.hasArtist }} sans artiste", color = Color.Gray, fontSize = 13.sp)
                if (groups.isEmpty()) {
                    Text(str(R.string.lc_none), color = Color(0xFF34C759), fontWeight = FontWeight.SemiBold)
                } else {
                    Text("${groups.size} morceau(x) en double · ${extras.size} copie(s) en trop. Music garde la copie la plus lourde.", fontSize = 13.sp)
                    LazyColumn(Modifier.heightIn(max = 280.dp)) {
                        items(groups) { group ->
                            Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                                Text(group.first().title, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(
                                    "${group.size} copies · " + group.map { it.folder.ifBlank { "Racine" } }.distinct().joinToString(", "),
                                    color = Color.Gray, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            if (extras.isNotEmpty()) {
                TextButton(onClick = { confirm = true }) { Text(str(R.string.lc_delete_copies, extras.size), color = Color(0xFFFF5252)) }
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(str(R.string.close)) } },
    )

    if (confirm) {
        AlertDialog(
            onDismissRequest = { confirm = false },
            title = { Text(str(R.string.lc_confirm)) },
            text = { Text(str(R.string.lc_confirm_body)) },
            confirmButton = {
                TextButton(onClick = { confirm = false; delete(extras) }) { Text(str(R.string.lc_delete), color = Color(0xFFFF5252)) }
            },
            dismissButton = { TextButton(onClick = { confirm = false }) { Text(str(R.string.cancel)) } },
        )
    }
}
