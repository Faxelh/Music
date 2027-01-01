package com.faxel.music.data

/** Retrouve les morceaux dont Android a changé le numéro, grâce à leur chemin. */
object SongMoves {
    /** Ancien numéro → nouveau. [paths] : le chemin gardé de chaque morceau suivi ; [present] : les morceaux du téléphone. */
    fun find(followed: Set<Long>, paths: Map<Long, String>, present: Map<Long, String>): Map<Long, Long> {
        val byPath = HashMap<String, Long>()
        present.forEach { (id, path) -> if (path.isNotEmpty()) byPath[path] = id }
        val moved = HashMap<Long, Long>()
        for (id in followed) {
            val path = paths[id] ?: continue
            if (present[id] == path) continue
            byPath[path]?.takeIf { it != id }?.let { moved[id] = it }
        }
        return moved
    }
}
