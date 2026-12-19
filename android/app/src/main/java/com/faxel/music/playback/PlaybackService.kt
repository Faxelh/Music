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
    private val handler = android.os.Handler(android.os.Looper.getMainLooper())
    private var fadeInUntil = 0L
    private var endFading = false

    /**
     * Transitions douces : 4 s de fondu à la fin du morceau, puis 4 s de montée au début du suivant.
     * Vérifié 4 fois par seconde, seulement pendant la lecture.
     */
    private val transitionTick = object : Runnable {
        override fun run() {
            val exo = player
            if (exo != null && Settings.softTransitions.value && exo.isPlaying) {
                val now = android.os.SystemClock.elapsedRealtime()
                val duration = exo.duration
                val remaining = if (duration > 0) duration - exo.currentPosition else Long.MAX_VALUE
                when {
                    now < fadeInUntil -> exo.volume = (1f - (fadeInUntil - now).toFloat() / FADE_MS).coerceIn(0f, 1f)
                    fadeInUntil != 0L -> { exo.volume = 1f; fadeInUntil = 0L }
                    remaining in 0..FADE_MS && exo.hasNextMediaItem() && exo.repeatMode != Player.REPEAT_MODE_ONE -> {
                        exo.volume = (remaining.toFloat() / FADE_MS).coerceIn(0.05f, 1f)
                        endFading = true
                    }
                    // Retour en arrière pendant le fondu de fin : le volume revient.
                    endFading -> { exo.volume = 1f; endFading = false }
                }
            }
            handler.postDelayed(this, 250)
        }
    }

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

            override fun onMediaItemTransition(mediaItem: androidx.media3.common.MediaItem?, reason: Int) {
                // Passage automatique au morceau suivant : il démarre en fondu.
                if (!Settings.softTransitions.value) return
                endFading = false
                if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO) {
                    fadeInUntil = android.os.SystemClock.elapsedRealtime() + FADE_MS
                    exo.volume = 0f
                } else {
                    // Changement à la main : volume normal tout de suite.
                    fadeInUntil = 0L
                    exo.volume = 1f
                }
            }
        })
        handler.post(transitionTick)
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
        handler.removeCallbacks(transitionTick)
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
        private const val FADE_MS = 4_000L

        /** Le lecteur (même processus) : utile pour l'égaliseur et le visualiseur. */
        var player: ExoPlayer? = null
            private set
    }
}
