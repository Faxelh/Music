package com.faxel.music.data

import java.text.Normalizer

/**
 * Recherche dans la bibliothèque : tous les mots tapés, dans n'importe quel ordre, sans tenir compte
 * des accents, des majuscules ni de la forme de l'apostrophe (« beyonce halo » trouve « Halo – Beyoncé »).
 */
class Find(query: String) {
    private val words = plain(query).split(' ', '\t', '\u00A0').filter { it.isNotBlank() }
    val isEmpty: Boolean get() = words.isEmpty()

    fun hits(vararg fields: String?): Boolean {
        if (words.isEmpty()) return true
        val text = plain(fields.filterNotNull().joinToString(" "))
        return words.all { it in text }
    }

    companion object {
        private val marks = Regex("\\p{M}+")
        fun plain(text: String): String =
            Normalizer.normalize(text, Normalizer.Form.NFD).replace(marks, "").replace('’', '\'').lowercase()
    }
}
