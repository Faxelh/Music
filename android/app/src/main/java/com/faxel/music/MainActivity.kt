package com.faxel.music

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import com.faxel.music.data.MusicRepository
import com.faxel.music.playback.PlayerConnection
import com.faxel.music.ui.MusicRoot
import com.faxel.music.ui.MusicTheme

class MainActivity : AppCompatActivity() {
    private var granted by mutableStateOf(false)

    private val askPermissions = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        refreshPermission()
    }

    private val audioPermission: String
        get() = if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO
        else Manifest.permission.READ_EXTERNAL_STORAGE

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        PlayerConnection.connect(this)
        refreshPermission()
        if (!granted) requestPermissions()
        setContent {
            MusicTheme {
                MusicRoot(granted = granted, onAskPermission = { requestPermissions() })
            }
        }
    }

    override fun onResume() {
        super.onResume()
        refreshPermission()
        // De retour dans Music : la bulle flottante n'a plus de raison d'être.
        com.faxel.music.playback.FloatingBubble.hide(this)
        runDailyRingtone()
    }

    /** Sonnerie du jour : un favori (sinon un morceau au hasard), une fois par jour. */
    private fun runDailyRingtone() {
        val songs = com.faxel.music.data.MusicRepository.songs
        val favorites = songs.filter { com.faxel.music.data.MusicRepository.isFavorite(it) }
        val pool = favorites.ifEmpty { songs }.filter { it.duration > 15_000 }
        com.faxel.music.ui.DailyRingtone.maybeRun(this, pool.map { Triple(it.uri, it.title, it.duration) })
    }

    override fun onStop() {
        super.onStop()
        PlayerConnection.saveState()
        // On quitte Music pendant la lecture : la bulle flottante prend le relais.
        if (PlayerConnection.isPlaying && !isChangingConfigurations) {
            com.faxel.music.playback.FloatingBubble.show(this)
        }
    }

    private fun requestPermissions() {
        val list = mutableListOf(audioPermission)
        if (Build.VERSION.SDK_INT >= 33) list += Manifest.permission.POST_NOTIFICATIONS
        askPermissions.launch(list.toTypedArray())
    }

    private fun refreshPermission() {
        val now = ContextCompat.checkSelfPermission(this, audioPermission) == PackageManager.PERMISSION_GRANTED
        if (now && (!granted || !MusicRepository.loaded)) MusicRepository.refresh()
        granted = now
    }
}
