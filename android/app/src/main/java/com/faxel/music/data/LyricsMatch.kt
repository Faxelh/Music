package com.faxel.music.data

import java.text.Normalizer
import kotlin.math.abs
import kotlin.math.max

/**
 * Choisit les bonnes paroles en ligne : même titre, même artiste, même durée.
 * Avant, le premier résultat synchronisé était pris même s'il s'agissait d'une autre chanson
 * ou d'une autre version (clip avec intro, live…), d'où des paroles fausses ou décalées.
 */
object LyricsMatch {
    /** Écart de durée maximal (s) pour garder la synchronisation : au-delà, les temps seraient décalés. */
    const val SYNCED_TOLERANCE = 4.0

    private val ignored = setOf("the", "le", "la", "les", "a", "an", "de", "du", "des", "el", "los", "official", "video", "audio", "clip", "lyrics", "paroles", "hd", "4k")

    fun tokens(text: String): Set<String> {
        val folded = Normalizer.normalize(text.lowercase(), Normalizer.Form.NFD).replace(Regex("\\p{M}+"), "")
        return folded.split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() && it !in ignored }.toSet()
    }

    fun similarity(a: String, b: String): Double {
        val x = tokens(a)
        val y = tokens(b)
        if (x.isEmpty() || y.isEmpty()) return 0.0
        return x.intersect(y).size.toDouble() / max(x.size, y.size)
    }

    /** Note d'un résultat ; null si ce n'est manifestement pas la même chanson. */
    fun score(track: String, artist: String, duration: Double, synced: Boolean,
              title: String, wantedArtist: String?, wantedDuration: Double): Double? {
        val titleScore = similarity(track, title)
        if (titleScore < 0.5) return null
        var artistScore = 0.0
        if (!wantedArtist.isNullOrBlank() && tokens(wantedArtist).isNotEmpty()) {
            artistScore = if (tokens(artist).intersect(tokens(wantedArtist)).isNotEmpty()) 1.0 else 0.0
            // Artiste différent : seulement si le titre est identique (reprise, artiste mal renseigné).
            if (artistScore == 0.0 && titleScore < 0.9) return null
        }
        var durationScore = 0.5
        if (wantedDuration > 0 && duration > 0) {
            val gap = abs(duration - wantedDuration)
            if (gap > 15) return null
            durationScore = max(0.0, 1 - gap / 8)
        }
        return titleScore * 3 + artistScore * 2 + durationScore * 2 + (if (synced) 1.0 else 0.0)
    }

    /** Les paroles synchronisées ne sont gardées que si la durée correspond (sinon : texte simple). */
    fun keepsSync(duration: Double, wantedDuration: Double): Boolean =
        wantedDuration <= 0 || duration <= 0 || abs(duration - wantedDuration) <= SYNCED_TOLERANCE
}
