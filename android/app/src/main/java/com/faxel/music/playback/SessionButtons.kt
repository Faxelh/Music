package com.faxel.music.playback

import android.content.Context
import android.os.Bundle
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.session.CommandButton
import androidx.media3.session.MediaSession
import androidx.media3.session.SessionCommand
import androidx.media3.session.SessionResult
import com.faxel.music.R
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture

/**
 * Boutons Favori, Aléatoire et Répéter dans la notification et sur l'écran verrouillé
 * (en plus de précédent / lecture / suivant).
 */
class SessionButtons(
    private val context: Context,
    private val player: Player,
    private val isFavorite: (String?) -> Boolean,
    private val toggleFavorite: (String?) -> Unit,
) : MediaSession.Callback, Player.Listener {
    var session: MediaSession? = null

    /** État affiché tout de suite après un toucher (la bibliothèque se met à jour juste après). */
    private val favoriteOverride = HashMap<String, Boolean>()

    companion object {
        val FAVORITE = SessionCommand("faxel.FAVORITE", Bundle.EMPTY)
        val SHUFFLE = SessionCommand("faxel.SHUFFLE", Bundle.EMPTY)
        val REPEAT = SessionCommand("faxel.REPEAT", Bundle.EMPTY)
    }

    override fun onConnect(session: MediaSession, controller: MediaSession.ControllerInfo): MediaSession.ConnectionResult {
        val commands = MediaSession.ConnectionResult.DEFAULT_SESSION_COMMANDS.buildUpon()
            .add(FAVORITE).add(SHUFFLE).add(REPEAT)
            .build()
        return MediaSession.ConnectionResult.accept(commands, MediaSession.ConnectionResult.DEFAULT_PLAYER_COMMANDS)
    }

    override fun onCustomCommand(
        session: MediaSession,
        controller: MediaSession.ControllerInfo,
        customCommand: SessionCommand,
        args: Bundle,
    ): ListenableFuture<SessionResult> {
        when (customCommand.customAction) {
            FAVORITE.customAction -> {
                val id = player.currentMediaItem?.mediaId
                if (id != null) {
                    favoriteOverride[id] = !(favoriteOverride[id] ?: isFavorite(id))
                    toggleFavorite(id)
                }
            }
            SHUFFLE.customAction -> player.shuffleModeEnabled = !player.shuffleModeEnabled
            REPEAT.customAction -> player.repeatMode = when (player.repeatMode) {
                Player.REPEAT_MODE_OFF -> Player.REPEAT_MODE_ALL
                Player.REPEAT_MODE_ALL -> Player.REPEAT_MODE_ONE
                else -> Player.REPEAT_MODE_OFF
            }
        }
        refresh()
        return Futures.immediateFuture(SessionResult(SessionResult.RESULT_SUCCESS))
    }

    override fun onShuffleModeEnabledChanged(shuffleModeEnabled: Boolean) = refresh()
    override fun onRepeatModeChanged(repeatMode: Int) = refresh()
    override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) = refresh()

    fun refresh() {
        val current = session ?: return
        val id = player.currentMediaItem?.mediaId
        val favorite = id?.let { favoriteOverride[it] ?: isFavorite(it) } ?: false
        val repeatIcon = when (player.repeatMode) {
            Player.REPEAT_MODE_ONE -> R.drawable.ic_notif_repeat_one
            Player.REPEAT_MODE_ALL -> R.drawable.ic_notif_repeat
            else -> R.drawable.ic_notif_repeat_off
        }
        current.setCustomLayout(
            listOf(
                CommandButton.Builder()
                    .setDisplayName(context.getString(R.string.notif_favorite))
                    .setIconResId(if (favorite) R.drawable.ic_notif_heart else R.drawable.ic_notif_heart_outline)
                    .setSessionCommand(FAVORITE)
                    .build(),
                CommandButton.Builder()
                    .setDisplayName(context.getString(R.string.notif_shuffle))
                    .setIconResId(if (player.shuffleModeEnabled) R.drawable.ic_notif_shuffle else R.drawable.ic_notif_shuffle_off)
                    .setSessionCommand(SHUFFLE)
                    .build(),
                CommandButton.Builder()
                    .setDisplayName(context.getString(R.string.notif_repeat))
                    .setIconResId(repeatIcon)
                    .setSessionCommand(REPEAT)
                    .build(),
            ),
        )
    }
}
