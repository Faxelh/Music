package com.faxel.music.data

import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONObject
import java.io.File
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Ce que Music mesure dans un morceau, sur le téléphone, sans rien envoyer sur Internet. */
data class AudioTraits(
    /** Battements par minute (0 si introuvable). */
    val bpm: Double,
    /** Énergie perçue, 0 (très calme) à 1 (très fort). */
    val energy: Double,
    /** Brillance : 0 (sourd, grave) à 1 (brillant, aigu). */
    val brightness: Double,
    /** Volume moyen en décibels (négatif), pour égaliser le niveau entre les titres. */
    val loudness: Double,
)

/** Une ambiance : des morceaux dont les mesures se ressemblent. */
data class Mood(val id: String, val nameRes: Int, val colors: List<String>) {
    fun score(traits: AudioTraits): Double {
        val bpm = if (traits.bpm > 0) traits.bpm else 100.0
        val energy = traits.energy
        val bright = traits.brightness
        fun near(value: Double, target: Double, width: Double) = max(0.0, 1 - abs(value - target) / width)
        return when (id) {
            "calm" -> 0.5 * (1 - energy) + 0.3 * near(bpm, 72.0, 55.0) + 0.2 * (1 - bright)
            "focus" -> 0.4 * near(energy, 0.35, 0.4) + 0.35 * near(bpm, 95.0, 45.0) + 0.25 * (1 - bright)
            "sport" -> 0.45 * energy + 0.4 * near(bpm, 150.0, 45.0) + 0.15 * bright
            "party" -> 0.4 * energy + 0.35 * near(bpm, 122.0, 28.0) + 0.25 * bright
            "night" -> 0.45 * (1 - bright) + 0.35 * (1 - energy) + 0.2 * near(bpm, 85.0, 45.0)
            else -> 0.0
        }
    }
}

/**
 * Analyse les morceaux sur le téléphone : tempo, énergie, brillance, volume moyen.
 * Mêmes mesures et mêmes ambiances que sur iPhone. Tout reste dans l'app.
 */
object AudioAnalysis {

    private const val RATE = 22_050
    private const val SECONDS = 60
    private const val SKIP_SECONDS = 15    // on saute l'intro, souvent silencieuse

    private lateinit var prefs: android.content.SharedPreferences
    private var ready = false

    /** chemin du fichier -> mesures. */
    var traits by mutableStateOf<Map<String, AudioTraits>>(emptyMap())
        private set
    /** Avancement de l'analyse, de 0 à 1 (0 = rien en cours). */
    var progress by mutableStateOf(0f)
        private set
    var running by mutableStateOf(false)
        private set
    private var stopAsked = false

    val moods = listOf(
        Mood("calm", com.faxel.music.R.string.mood_calm, listOf("26B38C", "1A6699")),
        Mood("focus", com.faxel.music.R.string.mood_focus, listOf("4D6BD9", "2A2E8C")),
        Mood("sport", com.faxel.music.R.string.mood_sport, listOf("FF7319", "E62633")),
        Mood("party", com.faxel.music.R.string.mood_party, listOf("F2338C", "8033F2")),
        Mood("night", com.faxel.music.R.string.mood_night, listOf("3D4480", "16182E")),
    )

    fun init(context: Context) {
        if (ready) return
        prefs = context.getSharedPreferences("analysis", Context.MODE_PRIVATE)
        ready = true
        traits = read()
    }

    private fun read(): Map<String, AudioTraits> = runCatching {
        val json = JSONObject(prefs.getString("traits", "{}") ?: "{}")
        buildMap {
            for (key in json.keys()) {
                val o = json.getJSONObject(key)
                put(
                    key,
                    AudioTraits(
                        o.optDouble("bpm", 0.0),
                        o.optDouble("energy", 0.0),
                        o.optDouble("brightness", 0.0),
                        o.optDouble("loudness", -14.0),
                    ),
                )
            }
        }
    }.getOrDefault(emptyMap())

    private fun save() {
        val json = JSONObject()
        traits.forEach { (path, t) ->
            json.put(
                path,
                JSONObject()
                    .put("bpm", t.bpm).put("energy", t.energy)
                    .put("brightness", t.brightness).put("loudness", t.loudness),
            )
        }
        runCatching { prefs.edit().putString("traits", json.toString()).apply() }
    }

    fun measured(song: Song): AudioTraits? = traits[song.path]

    fun pending(songs: List<Song>): List<Song> = songs.filter { it.path !in traits && File(it.path).isFile }

    fun stop() { stopAsked = true }

    fun forget() {
        traits = emptyMap()
        save()
    }

    /** Analyse tous les morceaux qui ne le sont pas encore. À lancer hors du fil principal. */
    fun analyzeAll(songs: List<Song>) {
        if (!ready || running) return
        val todo = pending(songs)
        if (todo.isEmpty()) return
        running = true
        stopAsked = false
        progress = 0f
        val updated = traits.toMutableMap()
        for ((index, song) in todo.withIndex()) {
            if (stopAsked) break
            measure(song.path)?.let { updated[song.path] = it }
            progress = (index + 1).toFloat() / todo.size
            if (index % 10 == 9) {
                traits = updated.toMap()
                save()
            }
        }
        traits = updated.toMap()
        save()
        progress = 0f
        running = false
    }

    /** Les morceaux d'une ambiance, les mieux notés d'abord. */
    fun songs(mood: Mood, all: List<Song>, limit: Int = 60): List<Song> =
        all.mapNotNull { song -> measured(song)?.let { song to mood.score(it) } }
            .filter { it.second > 0.45 }
            .sortedByDescending { it.second }
            .take(limit)
            .map { it.first }

    /** L'ambiance qui va avec l'heure qu'il est. */
    fun moodForNow(hour: Int = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY)): Mood {
        val id = when (hour) {
            in 0..5 -> "night"
            in 6..8 -> "calm"
            in 9..12 -> "focus"
            in 13..16 -> "sport"
            in 17..21 -> "party"
            else -> "night"
        }
        return moods.firstOrNull { it.id == id } ?: moods[0]
    }

    /**
     * « Pour maintenant » : l'ambiance de l'heure, mêlée de vos titres les plus écoutés,
     * pour que la sélection vous ressemble.
     */
    fun rightNow(all: List<Song>, favourites: Set<Long>, plays: Map<Long, Int>, limit: Int = 30): List<Song> {
        val mood = moodForNow()
        val maxPlays = (plays.values.maxOrNull() ?: 1).toDouble()
        return all.mapNotNull { song ->
            val t = measured(song) ?: return@mapNotNull null
            var score = mood.score(t)
            if (score <= 0.35) return@mapNotNull null
            score += 0.25 * ((plays[song.id] ?: 0) / max(maxPlays, 1.0))
            if (song.id in favourites) score += 0.12
            song to score
        }.sortedByDescending { it.second }.take(limit).map { it.first }
    }

    /**
     * Un parcours : une file dont le tempo monte (ou descend) par petits pas, sans saut
     * brutal, comme le ferait un DJ. `ascending` pour monter en puissance, sinon pour
     * redescendre vers le sommeil.
     */
    fun journey(all: List<Song>, ascending: Boolean, limit: Int = 40): List<Song> {
        val measured = all.mapNotNull { song ->
            measured(song)?.takeIf { it.bpm > 0 }?.let { song to it.bpm }
        }.sortedBy { if (ascending) it.second else -it.second }
        if (measured.size < 3) return emptyList()
        val out = mutableListOf<Song>()
        var last: Double? = null
        for ((song, bpm) in measured) {
            val previous = last
            if (previous != null && abs(bpm - previous) > 8) continue
            out.add(song)
            last = bpm
            if (out.size >= limit) break
        }
        if (out.size < min(limit, 12)) {
            for ((song, _) in measured) {
                if (out.none { it.id == song.id }) out.add(song)
                if (out.size >= limit) break
            }
        }
        return out
    }

    /** Correction de volume à appliquer, en décibels, pour que tout sorte au même niveau. */
    fun gainDb(song: Song, target: Double = -14.0): Double {
        val t = measured(song) ?: return 0.0
        return (target - t.loudness).coerceIn(-8.0, 8.0)
    }

    // ---------- Mesure ----------

    /** Décode jusqu'à 60 s du morceau en mono, puis mesure énergie, brillance et tempo. */
    fun measure(path: String): AudioTraits? {
        val samples = decode(path) ?: return null
        if (samples.size < RATE) return null
        var sumSquares = 0.0
        var crossings = 0
        var previous = 0f
        for (value in samples) {
            sumSquares += (value * value).toDouble()
            if ((value >= 0) != (previous >= 0)) crossings++
            previous = value
        }
        val rms = Math.sqrt(sumSquares / samples.size)
        val energy = min(1.0, max(0.0, (log10(max(rms, 0.0001)) + 3.2) / 2.6))
        val crossRate = crossings.toDouble() / samples.size * RATE
        val brightness = min(1.0, max(0.0, (log10(max(crossRate, 10.0)) - 2.3) / 1.4))
        val loudness = 20 * log10(max(rms, 0.00002))
        return AudioTraits(tempo(samples), energy, brightness, loudness)
    }

    /** Tempo : on suit les montées d'énergie (les frappes), puis la période qui revient. */
    private fun tempo(samples: FloatArray): Double {
        val hop = 512
        val frames = samples.size / hop
        if (frames < 64) return 0.0
        val envelope = DoubleArray(frames)
        for (f in 0 until frames) {
            var sum = 0.0
            val base = f * hop
            for (i in base until base + hop) sum += abs(samples[i]).toDouble()
            envelope[f] = sum / hop
        }
        val onsets = DoubleArray(frames)
        for (f in 1 until frames) onsets[f] = max(0.0, envelope[f] - envelope[f - 1])
        val mean = onsets.sum() / frames
        for (f in 0 until frames) onsets[f] -= mean

        val perFrame = RATE.toDouble() / hop
        val minLag = max(2, (perFrame * 60 / 190).roundToInt())
        val maxLag = min(frames / 2, (perFrame * 60 / 55).roundToInt())
        if (maxLag <= minLag) return 0.0
        var bestLag = 0
        var bestScore = 0.0
        for (lag in minLag..maxLag) {
            var sum = 0.0
            var i = 0
            while (i + lag < frames) {
                sum += onsets[i] * onsets[i + lag]
                i++
            }
            val score = sum / (frames - lag)
            if (score > bestScore) {
                bestScore = score
                bestLag = lag
            }
        }
        if (bestLag <= 0 || bestScore <= 0) return 0.0
        var bpm = 60 * perFrame / bestLag
        while (bpm < 70) bpm *= 2
        while (bpm > 180) bpm /= 2
        return Math.round(bpm * 10) / 10.0
    }

    /** Décodage en PCM mono (valeurs de −1 à 1). Renvoie null si le fichier est illisible. */
    private fun decode(path: String): FloatArray? {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            var trackIndex = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) {
                    trackIndex = i
                    format = f
                    break
                }
            }
            val track = format ?: return null
            extractor.selectTrack(trackIndex)
            extractor.seekTo(SKIP_SECONDS * 1_000_000L, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
            val mime = track.getString(MediaFormat.KEY_MIME) ?: return null
            val rate = track.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            val channels = track.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)
            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(track, null, null, 0)
            codec.start()

            val wanted = RATE * SECONDS
            val out = ArrayList<Float>(wanted)
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var sinceLast = 0.0
            val stride = rate.toDouble() / RATE        // sous-échantillonnage vers 22 050 Hz
            var guard = 0

            while (out.size < wanted && guard++ < 20_000) {
                if (!inputDone) {
                    val index = codec.dequeueInputBuffer(10_000)
                    if (index >= 0) {
                        val buffer = codec.getInputBuffer(index)
                        val size = if (buffer != null) extractor.readSampleData(buffer, 0) else -1
                        if (size < 0) {
                            codec.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val index = codec.dequeueOutputBuffer(info, 10_000)
                if (index >= 0) {
                    val buffer = codec.getOutputBuffer(index)
                    if (buffer != null && info.size > 0) {
                        buffer.order(ByteOrder.nativeOrder())
                        val shorts = buffer.asShortBuffer()
                        var i = 0
                        while (i + channels <= shorts.limit()) {
                            sinceLast += 1.0
                            if (sinceLast >= stride) {
                                sinceLast -= stride
                                var sum = 0f
                                for (c in 0 until channels) sum += shorts.get(i + c) / 32_768f
                                out.add(sum / channels)
                                if (out.size >= wanted) break
                            }
                            i += channels
                        }
                    }
                    codec.releaseOutputBuffer(index, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
            }
            if (out.size < RATE) return null
            return FloatArray(out.size) { out[it] }
        } catch (error: Throwable) {
            return null
        } finally {
            runCatching { codec?.stop() }
            runCatching { codec?.release() }
            runCatching { extractor.release() }
        }
    }
}
