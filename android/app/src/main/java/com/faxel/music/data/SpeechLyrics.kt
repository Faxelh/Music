package com.faxel.music.data

import android.content.Context
import android.content.Intent
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import com.faxel.music.R
import java.nio.ByteOrder
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Paroles générées à partir de la voix du morceau, sur le téléphone (même moteur que Cinevo).
 *
 * Le son est décodé, découpé en phrases chantées (entre deux silences), nettoyé, puis chaque
 * phrase passe au moteur de reconnaissance « sur l'appareil » d'Android (Android 13+).
 * Le minutage vient du découpage : chaque ligne garde sa place exacte dans le morceau.
 */
object SpeechLyrics {

    private const val RATE = 16_000
    private const val MAX_SPEECH_MS = 9_000L   // une ligne plus longue est coupée
    private const val MIN_SPEECH_MS = 600L
    private const val SILENCE_MS = 350L
    private const val SLOT_MS = 50L

    /** Une ligne transcrite, en millisecondes. */
    data class Line(val start: Long, val text: String)

    fun available(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return false
        return runCatching { SpeechRecognizer.isOnDeviceRecognitionAvailable(context) }.getOrDefault(false)
    }

    @Volatile
    private var cancelled = false

    @Volatile
    var lastReason: String? = null
        private set

    @Volatile
    private var lastError: Int = -1

    fun stop() { cancelled = true }

    /** Transcrit le morceau en lignes minutées. Appelez-la hors du fil principal. */
    fun transcribe(context: Context, uri: android.net.Uri, language: String, progress: (Float) -> Unit = {}): List<Line>? {
        cancelled = false
        lastReason = null
        lastError = -1
        if (!available(context)) {
            lastReason = context.getString(R.string.lyrics_gen_unavailable)
            return null
        }
        val speech = segments(context, uri)
        if (speech.isNullOrEmpty()) {
            lastReason = context.getString(R.string.lyrics_gen_nothing)
            return null
        }
        val lines = mutableListOf<Line>()
        for ((index, segment) in speech.withIndex()) {
            if (cancelled) break
            val text = recognize(context, clean(segment.samples), language)
            if (!text.isNullOrBlank()) lines.add(Line(segment.start, text.trim().replaceFirstChar { it.uppercase() }))
            progress((index + 1).toFloat() / speech.size)
        }
        if (lines.isEmpty()) {
            lastReason = context.getString(
                if (lastError == 12 || lastError == 13) R.string.lyrics_gen_language else R.string.lyrics_gen_nothing
            )
            return null
        }
        return lines
    }

    // ---------- Découpage en répliques ----------

    private class Speech(val start: Long, val end: Long, val samples: ShortArray)

    /**
     * Décode tout le son en 16 kHz mono et le coupe en répliques : un passage parlé encadré
     * de silences. C'est ce découpage qui donne le minutage des sous-titres.
     */
    private fun segments(context: Context, uri: android.net.Uri): List<Speech>? {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(context, uri, null)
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
            val mime = track.getString(MediaFormat.KEY_MIME) ?: return null
            val rate = track.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            val channels = track.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)
            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(track, null, null, 0)
            codec.start()

            val stride = rate.toDouble() / RATE
            val samplesPerSlot = (RATE * SLOT_MS / 1000).toInt()
            val out = mutableListOf<Speech>()
            val slot = ShortArray(samplesPerSlot)
            var slotCount = 0
            var slotIndex = 0L
            var current = ArrayList<Short>(RATE * 8)
            var currentStart = 0L
            var silentSlots = 0
            var sinceLast = 0.0
            val levels = ArrayList<Double>(4096)
            var cachedThreshold = 0.0

            fun closeSegment() {
                val length = current.size.toLong() * 1000 / RATE
                if (length >= MIN_SPEECH_MS) {
                    val samples = ShortArray(current.size) { current[it] }
                    out.add(Speech(currentStart, currentStart + length, samples))
                }
                current = ArrayList(RATE * 8)
            }

            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var guard = 0
            while (!cancelled && guard++ < 2_000_000) {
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
                                var sum = 0
                                for (c in 0 until channels) sum += shorts.get(i + c).toInt()
                                val value = (sum / channels).toShort()
                                slot[slotCount++] = value
                                if (slotCount == samplesPerSlot) {
                                    // Un pas de 50 ms est prêt : parlé ou silencieux ?
                                    var energy = 0.0
                                    for (v in slot) energy += abs(v.toInt()).toDouble()
                                    energy /= samplesPerSlot
                                    levels.add(energy)
                                    if (levels.size % 40 == 0 || cachedThreshold <= 0) {
                                        cachedThreshold = speechThreshold(levels)
                                    }
                                    val threshold = cachedThreshold
                                    val loud = energy > threshold
                                    val at = slotIndex * SLOT_MS
                                    if (loud) {
                                        if (current.isEmpty()) currentStart = max(0L, at - SLOT_MS)
                                        silentSlots = 0
                                        for (v in slot) current.add(v)
                                    } else if (current.isNotEmpty()) {
                                        silentSlots++
                                        // On garde un peu de silence : la fin des mots n'est pas coupée.
                                        if (silentSlots * SLOT_MS <= 200) for (v in slot) current.add(v)
                                        if (silentSlots * SLOT_MS >= SILENCE_MS) {
                                            closeSegment()
                                            silentSlots = 0
                                        }
                                    }
                                    if (current.size.toLong() * 1000 / RATE >= MAX_SPEECH_MS) {
                                        closeSegment()
                                        silentSlots = 0
                                    }
                                    slotCount = 0
                                    slotIndex++
                                }
                            }
                            i += channels
                        }
                    }
                    codec.releaseOutputBuffer(index, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                }
            }
            if (current.isNotEmpty()) closeSegment()
            return out
        } catch (error: Throwable) {
            return null
        } finally {
            runCatching { codec?.stop() }
            runCatching { codec?.release() }
            runCatching { extractor.release() }
        }
    }

    /** Seuil de parole : au-dessus du fond sonore du film, recalculé au fil de la lecture. */
    private fun speechThreshold(levels: List<Double>): Double {
        if (levels.size < 40) return 300.0
        val sample = if (levels.size > 4_000) levels.subList(levels.size - 4_000, levels.size) else levels
        val sorted = sample.sorted()
        val floorLevel = sorted[(sorted.size * 0.25).toInt().coerceAtMost(sorted.size - 1)]
        val high = sorted[(sorted.size * 0.9).toInt().coerceAtMost(sorted.size - 1)]
        return max(150.0, min(floorLevel * 2.2 + 60, high * 0.45))
    }

    /**
     * Passe-haut 120 Hz, passe-bas 6 kHz et remontée du niveau : la voix ressort de la
     * musique et des bruits, et la reconnaissance se trompe beaucoup moins.
     */
    private fun clean(samples: ShortArray): ShortArray {
        val n = samples.size
        if (n < 32) return samples
        val x = FloatArray(n) { samples[it] / 32_768f }
        // Passe-haut
        val dt = 1f / RATE
        var rc = (1.0 / (2 * Math.PI * 120)).toFloat()
        var alpha = rc / (rc + dt)
        var prevIn = x[0]
        var prevOut = 0f
        for (i in 0 until n) {
            val input = x[i]
            val out = alpha * (prevOut + input - prevIn)
            prevIn = input
            prevOut = out
            x[i] = out
        }
        // Passe-bas
        rc = (1.0 / (2 * Math.PI * 6_000)).toFloat()
        alpha = dt / (rc + dt)
        var prev = x[0]
        for (i in 0 until n) {
            prev += alpha * (x[i] - prev)
            x[i] = prev
        }
        // Niveau
        var sum = 0.0
        var peak = 0f
        for (v in x) {
            sum += (v * v).toDouble()
            if (abs(v) > peak) peak = abs(v)
        }
        val rms = Math.sqrt(sum / n).toFloat()
        if (rms > 0.00001f) {
            var gain = min(12f, 0.12f / rms)
            if (peak * gain > 0.97f) gain = 0.97f / max(peak, 0.0001f)
            if (gain > 1.02f || gain < 0.98f) for (i in 0 until n) x[i] *= gain
        }
        return ShortArray(n) { (max(-1f, min(1f, x[it])) * 32_767).toInt().toShort() }
    }

    // ---------- Reconnaissance d'une réplique ----------

    /**
     * Donne une réplique au moteur du système par un tuyau et attend son texte.
     * Le moteur doit être piloté depuis le fil principal : on y saute le temps de l'appel.
     */
    private fun recognize(context: Context, samples: ShortArray, language: String): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
        val pipe = runCatching { ParcelFileDescriptor.createPipe() }.getOrNull() ?: return null
        val read = pipe[0]
        val write = pipe[1]
        val latch = CountDownLatch(1)
        var text: String? = null
        var recognizer: SpeechRecognizer? = null

        val main = Handler(Looper.getMainLooper())
        main.post {
            // Seul le moteur « sur l'appareil » accepte un fichier son par tuyau :
            // le moteur en ligne écoute le micro et ne donnerait jamais rien ici.
            recognizer = runCatching {
                SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
            }.getOrNull()
            if (recognizer == null) {
                latch.countDown()
                return@post
            }
            recognizer?.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {}
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {}
                override fun onEndOfSpeech() {}
                override fun onError(error: Int) {
                    lastError = error
                    latch.countDown()
                }
                override fun onPartialResults(partialResults: Bundle?) {}
                override fun onEvent(eventType: Int, params: Bundle?) {}
                override fun onResults(results: Bundle?) {
                    text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                    latch.countDown()
                }
            })
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, Locale(language).toLanguageTag())
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, read)
                putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, RATE)
                putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
            }
            runCatching { recognizer?.startListening(intent) }
        }

        // Le son part dans le tuyau pendant que le moteur écoute.
        val writer = Thread {
            runCatching {
                ParcelFileDescriptor.AutoCloseOutputStream(write).use { stream ->
                    val bytes = ByteArray(samples.size * 2)
                    var j = 0
                    for (value in samples) {
                        bytes[j++] = (value.toInt() and 0xFF).toByte()
                        bytes[j++] = ((value.toInt() shr 8) and 0xFF).toByte()
                    }
                    stream.write(bytes)
                    stream.flush()
                }
            }
        }
        writer.start()

        val finished = runCatching { latch.await(30, TimeUnit.SECONDS) }.getOrDefault(false)
        runCatching { writer.join(1_000) }
        main.post { runCatching { recognizer?.destroy() } }
        runCatching { read.close() }
        return if (finished) text else null
    }
}
