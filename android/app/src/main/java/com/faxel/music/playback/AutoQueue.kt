package com.faxel.music.playback

import com.faxel.music.data.MusicRepository
import com.faxel.music.data.Settings
import com.faxel.music.data.Song
import kotlin.math.max
import kotlin.random.Random

/**
 * « Suite automatique » : quand la file est finie, Music continue tout seul avec
 * un titre proche du dernier joué (même artiste, même genre, favoris, pas réécouté hier).
 */
object AutoQueue {
    private const val KEY = "auto_queue"

    var enabled: Boolean
        get() = Settings.prefs.getBoolean(KEY, true)
        set(value) {
            Settings.prefs.edit().putBoolean(KEY, value).apply()
        }

    fun next(after: Song?, avoiding: List<Long>): Song? {
        val excluded = avoiding.takeLast(40).toHashSet()
        val pool = MusicRepository.songs.filter { it.id !in excluded }
        if (pool.isEmpty()) return null
        val recent = MusicRepository.recent
        val scored = pool.map { candidate ->
            var score = Random.nextDouble(0.0, 0.12)
            if (after != null) {
                if (candidate.hasArtist && candidate.artist == after.artist) score += 0.3
                if (candidate.album.isNotBlank() && candidate.album == after.album) score += 0.1
                if (candidate.folder.isNotBlank() && candidate.folder == after.folder) score += 0.15
            }
            if (candidate.id in MusicRepository.favorites) score += 0.2
            val played = MusicRepository.playCounts[candidate.id] ?: 0
            if (played == 0) score += 0.1
            // Écouté il y a peu : on le laisse de côté un moment.
            val rank = recent.indexOf(candidate.id)
            if (rank >= 0) score -= max(0.0, 0.5 - rank * 0.02)
            candidate to score
        }.sortedByDescending { it.second }
        return scored.take(8).randomOrNull()?.first
    }
}
