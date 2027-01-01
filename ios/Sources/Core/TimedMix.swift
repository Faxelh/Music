import Foundation

/// « Juste le temps » : des morceaux dont la durée totale tombe au plus près du temps demandé.
enum TimedMix {
    static let minutes = [15, 30, 45, 60, 90, 120]

    /// Rangs choisis dans `durations` (secondes). Ceux de `liked` ont plus de chances de passer devant.
    static func pick(_ durations: [Double], target: Double, liked: Set<Int> = [], tries: Int = 40,
                     random: () -> Double = { Double.random(in: 0..<1) }) -> [Int] {
        let pool = durations.indices.filter { durations[$0] >= 30 && durations[$0] <= target }
        var best: [Int] = [], bestGap = Double.infinity
        for _ in 0..<tries {
            let order = pool.map { ($0, random() * (liked.contains($0) ? 0.5 : 1)) }.sorted { $0.1 < $1.1 }
            var list: [Int] = [], total = 0.0
            for (index, _) in order where total + durations[index] <= target + 10 {
                list.append(index)
                total += durations[index]
                if target - total < 30 { break }
            }
            let gap = abs(target - total)
            if !list.isEmpty, gap < bestGap { best = list; bestGap = gap }
            if bestGap <= 10 { break }
        }
        return best
    }
}
