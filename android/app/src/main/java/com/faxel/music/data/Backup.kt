package com.faxel.music.data

import android.content.Context
import android.net.Uri
import com.faxel.music.playback.AutoQueue
import org.json.JSONArray
import org.json.JSONObject

/**
 * Sauvegarde et restauration de tout ce que vous avez construit dans Music :
 * favoris, playlists, nombres d'écoutes, temps d'écoute et réglages.
 * Les fichiers de musique ne sont pas dedans : seulement vos données.
 */
object MusicBackup {

    /** Le contenu du fichier de sauvegarde. */
    fun export(): String {
        val root = JSONObject()
        root.put("version", 1)
        root.put("date", System.currentTimeMillis())
        root.put("favorites", JSONArray(MusicRepository.favorites.toList()))
        root.put("recent", JSONArray(MusicRepository.recent))
        root.put("counts", JSONObject().also { o ->
            MusicRepository.playCounts.forEach { (k, v) -> o.put(k.toString(), v) }
        })
        root.put("listen", JSONObject().also { o ->
            MusicRepository.listenDays.forEach { (k, v) -> o.put(k, v) }
        })
        root.put("playlists", JSONArray().also { array ->
            MusicRepository.playlists.forEach { list ->
                array.put(
                    JSONObject().put("id", list.id).put("name", list.name)
                        .put("songs", JSONArray(list.songIds)),
                )
            }
        })
        root.put("autoQueue", AutoQueue.enabled)
        root.put("songCount", MusicRepository.songs.size)
        return root.toString(2)
    }

    /** Écrit la sauvegarde dans le fichier choisi. Renvoie vrai si tout s'est bien passé. */
    fun write(context: Context, uri: Uri): Boolean = runCatching {
        context.contentResolver.openOutputStream(uri)?.use { stream ->
            stream.write(export().toByteArray())
        } ?: return false
        true
    }.getOrDefault(false)

    /** Lit un fichier de sauvegarde sans rien changer. Null si ce n'est pas une sauvegarde Music. */
    fun read(context: Context, uri: Uri): JSONObject? = runCatching {
        val text = context.contentResolver.openInputStream(uri)?.use { it.readBytes().decodeToString() }
            ?: return null
        val root = JSONObject(text)
        if (!root.has("favorites") && !root.has("playlists")) return null
        root
    }.getOrNull()

    /** Combien d'éléments contient une sauvegarde (pour l'afficher avant de restaurer). */
    fun summary(root: JSONObject): Triple<Int, Int, Int> = Triple(
        root.optJSONArray("favorites")?.length() ?: 0,
        root.optJSONArray("playlists")?.length() ?: 0,
        root.optJSONObject("counts")?.length() ?: 0,
    )

    /** Remet les données en place. `merge` garde ce qui existe déjà et ajoute le reste. */
    fun restore(root: JSONObject, merge: Boolean) {
        val favorites = HashSet<Long>()
        root.optJSONArray("favorites")?.let { array ->
            for (i in 0 until array.length()) favorites += array.optLong(i)
        }
        val recent = ArrayList<Long>()
        root.optJSONArray("recent")?.let { array ->
            for (i in 0 until array.length()) recent += array.optLong(i)
        }
        val counts = HashMap<Long, Int>()
        root.optJSONObject("counts")?.let { o ->
            o.keys().forEach { key -> key.toLongOrNull()?.let { counts[it] = o.optInt(key) } }
        }
        val listen = HashMap<String, Long>()
        root.optJSONObject("listen")?.let { o ->
            o.keys().forEach { key -> listen[key] = o.optLong(key) }
        }
        val playlists = ArrayList<Playlist>()
        root.optJSONArray("playlists")?.let { array ->
            for (i in 0 until array.length()) {
                val item = array.optJSONObject(i) ?: continue
                val ids = item.optJSONArray("songs") ?: JSONArray()
                playlists += Playlist(
                    item.optString("id"), item.optString("name"),
                    (0 until ids.length()).map { ids.optLong(it) },
                )
            }
        }
        MusicRepository.restore(favorites, recent, counts, listen, playlists, merge)
        if (root.has("autoQueue")) AutoQueue.enabled = root.optBoolean("autoQueue", true)
    }

    /** Nom proposé pour le fichier. */
    fun fileName(): String {
        val c = java.util.Calendar.getInstance()
        return String.format(
            java.util.Locale.US, "Music-sauvegarde-%04d-%02d-%02d.json",
            c.get(java.util.Calendar.YEAR), c.get(java.util.Calendar.MONTH) + 1,
            c.get(java.util.Calendar.DAY_OF_MONTH),
        )
    }
}
