package com.faxel.music.playback

import com.faxel.music.data.Settings

import android.app.PendingIntent
import android.content.Intent
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import com.faxel.music.MainActivity

/**
 * Lecture en arrière-plan : notification, écran verrouillé, casque Bluetooth.
 * Media3 garde la position quand l'app est quittée en pause (pas de remise à zéro).
 */
class PlaybackService : MediaSessionService() {
    private var session: MediaSession? = null

    override fun onCreate() {
        super.onCreate()
        val attributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()
        val exo = ExoPlayer.Builder(this)
            .setAudioAttributes(attributes, true)
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_LOCAL)
            .build()
        player = exo
        // Coupe-silence intégré à ExoPlayer : les blancs sont sautés pendant la lecture.
        exo.skipSilenceEnabled = Settings.skipSilence.value
        AudioFx.attach(exo.audioSessionId)
        exo.addListener(object : Player.Listener {
            override fun onAudioSessionIdChanged(audioSessionId: Int) {
                AudioFx.attach(audioSessionId)
            }
        })
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        // Favori, aléatoire et répéter dans la notification et sur l'écran verrouillé.
        val buttons = SessionButtons(
            this, exo,
            isFavorite = { id -> id?.toLongOrNull()?.let { it in com.faxel.music.data.MusicRepository.favorites } ?: false },
            toggleFavorite = { id ->
                id?.toLongOrNull()?.let { com.faxel.music.data.MusicRepository.song(it) }
                    ?.let { com.faxel.music.data.MusicRepository.toggleFavorite(it) }
            },
        )
        session = MediaSession.Builder(this, exo).setSessionActivity(open).setCallback(buttons).build()
        buttons.session = session
        exo.addListener(buttons)
        buttons.refresh()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = session

    override fun onTaskRemoved(rootIntent: Intent?) {
        val current = session?.player
        if (current == null || !current.playWhenReady || current.mediaItemCount == 0) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        session?.run {
            player.release()
            release()
        }
        session = null
        player = null
        AudioFx.release()
        super.onDestroy()
    }

    companion object {
        /** Le lecteur (même processus) : utile pour l'égaliseur et le visualiseur. */
        var player: ExoPlayer? = null
            private set
    }
}
