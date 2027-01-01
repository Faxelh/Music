package com.faxel.music.data

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.io.File
import java.util.Date

/**
 * Démarrage protégé. Si Music plante deux fois de suite juste après l'ouverture, la troisième repart de
 * l'Accueil, sans rouvrir l'écran en cause. Aucun fichier ni réglage n'est touché.
 */
object StartGuard {
    private const val CALM = 20_000L
    private const val KEY = "startCrashes"
    private var report: File? = null

    /** Cette ouverture-ci est protégée. */
    var safe = false
        private set
    var notice by mutableStateOf(false)

    /** Le tout premier geste de l'app. */
    fun install(context: Context) {
        val prefs = context.getSharedPreferences("demarrage", Context.MODE_PRIVATE)
        val file = File(context.filesDir, "plantages.txt").also { report = it }
        val opened = SystemClock.elapsedRealtime()
        val next = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            runCatching {
                if (file.length() > 200_000) file.delete()
                file.appendText("${Date()} ${thread.name}\n${error.stackTraceToString().take(8_000)}\n\n")
                if (SystemClock.elapsedRealtime() - opened < CALM) prefs.edit().putInt(KEY, prefs.getInt(KEY, 0) + 1).commit()
            }
            next?.uncaughtException(thread, error)
        }
        if (prefs.getInt(KEY, 0) >= 2) {
            safe = true
            notice = true
            prefs.edit().putInt(KEY, 0).apply()
        }
        Handler(Looper.getMainLooper()).postDelayed({ prefs.edit().putInt(KEY, 0).apply() }, CALM)
    }

    fun details(): String? = runCatching { report?.readText()?.takeLast(20_000) }.getOrNull()?.ifBlank { null }
}
