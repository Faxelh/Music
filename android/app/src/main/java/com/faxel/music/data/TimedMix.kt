package com.faxel.music.data

import kotlin.math.abs
import kotlin.random.Random

/** « Juste le temps » : des morceaux dont la durée totale tombe au plus près du temps demandé. */
object TimedMix {
    val minutes = listOf(15, 30, 45, 60, 90, 120)

    /** Rangs choisis dans [durations] (millisecondes). Ceux de [liked] ont plus de chances de passer devant. */
    fun pick(durations: List<Long>, target: Long, liked: Set<Int> = emptySet(), tries: Int = 40, random: Random = Random.Default): List<Int> {
        val pool = durations.indices.filter { durations[it] in 30_000..target }
        var best = emptyList<Int>()
        var bestGap = Long.MAX_VALUE
        repeat(tries) {
            if (bestGap <= 10_000) return best
            val order = pool.map { it to random.nextDouble() * if (it in liked) 0.5 else 1.0 }.sortedBy { it.second }
            val list = ArrayList<Int>()
            var total = 0L
            for ((index, _) in order) {
                if (target - total < 30_000) break
                if (total + durations[index] > target + 10_000) continue
                list += index
                total += durations[index]
            }
            val gap = abs(target - total)
            if (list.isNotEmpty() && gap < bestGap) {
                best = list
                bestGap = gap
            }
        }
        return best
    }
}
