package com.faxel.music.data

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.mutableStateOf

/** Chaque réglage s'inscrit ici tout seul et est relu au démarrage : aucun ne peut plus être oublié. */
interface StoredPref { fun load(p: SharedPreferences) }
val storedPrefs = mutableListOf<StoredPref>()

/** Un réglage gardé dans le téléphone, observé par l'interface. */
class StringPref(private val key: String, default: String) : StoredPref {
    init { storedPrefs += this }

    private val state = mutableStateOf(default)
    var value: String
        get() = state.value
        set(v) {
            state.value = v
            Settings.prefs.edit().putString(key, v).apply()
        }

    override fun load(p: SharedPreferences) {
        state.value = p.getString(key, state.value) ?: state.value
    }
}

class BoolPref(private val key: String, default: Boolean) : StoredPref {
    init { storedPrefs += this }

    private val state = mutableStateOf(default)
    var value: Boolean
        get() = state.value
        set(v) {
            state.value = v
            Settings.prefs.edit().putBoolean(key, v).apply()
        }

    override fun load(p: SharedPreferences) {
        state.value = p.getBoolean(key, state.value)
    }
}

class FloatPref(private val key: String, default: Float) : StoredPref {
    init { storedPrefs += this }

    private val state = mutableStateOf(default)
    var value: Float
        get() = state.value
        set(v) {
            state.value = v
            Settings.prefs.edit().putFloat(key, v).apply()
        }

    override fun load(p: SharedPreferences) {
        state.value = p.getFloat(key, state.value)
    }
}

/** Personnalisation : profil, couleur, pochette, fond, visualiseur, paroles. */
object Settings {
    /** Contexte de l'app : sert à lire les textes traduits hors des écrans Compose. */
    lateinit var appContext: android.content.Context
    lateinit var prefs: SharedPreferences

    val userName = StringPref("userName", "")
    val accent = StringPref("accent", "FF2D60")
    val coverStyle = StringPref("coverStyle", "square")
    val appFont = StringPref("appFont", "default")
    val theme = StringPref("theme", "dark")
    val background = StringPref("background", "aurora")
    /** Photo choisie pour le fond du lecteur (adresse content://). */
    val backgroundPhoto = StringPref("backgroundPhoto", "")
    /** Pochette cachée pour laisser voir le fond (la photo, par exemple). */
    val hideCover = BoolPref("hideCover", false)
    val visualizer = StringPref("visualizer", "bars")
    /** Changement automatique : "0" manuel, "-1" à chaque morceau, sinon des secondes. */
    val autoCover = StringPref("autoCover", "0")
    val autoVisualizer = StringPref("autoVisualizer", "0")
    val autoBackground = StringPref("autoBackground", "0")
    val animations = BoolPref("animations", true)
    /** Mini-lecteur rangé en bulle flottante. */
    val miniCollapsed = BoolPref("miniCollapsed", false)
    val lyricsAuto = BoolPref("lyricsAuto", true)
    /** Volume égalisé entre les morceaux, à partir des mesures de l'analyse. */
    val normalizeVolume = BoolPref("normalizeVolume", true)
    /** Coupe-silence : blancs du début et de la fin des morceaux sautés. */
    val skipSilence = BoolPref("skipSilence", true)
    /** Transitions douces : le morceau finit en fondu et le suivant démarre en fondu (4 s). */
    val softTransitions = BoolPref("softTransitions", false)
    /** Bulle flottante de Music au-dessus des autres apps pendant la lecture. */
    val floatingBubble = BoolPref("floatingBubble", false)
    val lyricsSize = FloatPref("lyricsSize", 26f)
    /** Taille du titre de l'accueil, réglable comme sur iPhone. */
    val homeTitleSize = FloatPref("homeTitleSize", 26f)
    val textScale = FloatPref("textScale", 1f)
    val sortSongs = StringPref("sortSongs", "date")

    val accents = listOf("FF2D60", "FF9500", "FFCC00", "34C759", "00C7BE", "0A84FF", "5E5CE6", "BF5AF2", "FF375F", "A2845E")

    fun init(context: Context) {
        appContext = context.applicationContext
        prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)
        storedPrefs.forEach { it.load(prefs) }
    }
}

/** Texte traduit, utilisable partout (écrans Compose comme code de fond). */
fun str(id: Int, vararg args: Any): String =
    if (args.isEmpty()) Settings.appContext.getString(id) else Settings.appContext.getString(id, *args)
