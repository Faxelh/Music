package com.faxel.music.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.faxel.music.R

/** Les applications de Faxel, à installer depuis GitHub (APK) ou SideStore (iPhone). */
object FaxelApps {
    const val ME = "Music"
    const val ME_REPO = "Faxelh/Music"
    const val FEEDBACK_MAIL = "kwadioh@gmail.com"

    fun releases(repo: String) = "https://github.com/$repo/releases"
    fun source(repo: String) = "https://github.com/$repo/releases/download/ios-source/source.json"

    fun open(context: Context, link: String) {
        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }

    /** Toutes les applications de Faxel, par ordre alphabétique. */
    val catalog = listOf(
        CatalogApp("Cinevo", "Faxelh/Cinevo", "com.faxel.app", R.drawable.app_cinevo, R.string.cinevo_pitch, "iPhone · Android · Windows"),
        CatalogApp("Fremote", "Faxelh/fremote", "com.faxel.fremote", R.drawable.app_fremote, R.string.fremote_pitch, "iPhone · Android · Windows"),
        CatalogApp("Music", "Faxelh/Music", "com.faxel.music", R.drawable.app_music, R.string.music_pitch, "iPhone · Android"),
        CatalogApp("Nyx Downloader", "Faxelh/Nyx-Downloader-3.0.0", null, null, R.string.nyx_pitch, "Windows"),
    )

    /** Versions publiées, demandées à GitHub une fois par heure au plus. */
    val published = mutableStateMapOf<String, Published>()
    var loading by mutableStateOf(false)
        private set
    private var asked = 0L

    /** À appeler hors du fil principal. */
    fun refresh() {
        if (loading || System.currentTimeMillis() - asked < 3_600_000L) return
        loading = true
        for (app in catalog) {
            if (app.isMe) continue
            latest(app.repo, if (app.pack != null) ".apk" else ".exe")?.let { published[app.repo] = it }
        }
        if (published.isNotEmpty()) asked = System.currentTimeMillis()
        loading = false
    }

    /**
     * Dernier fichier publié (.apk, .exe) dans les « Releases » GitHub. Les builds publient « android-N »,
     * « ios-N » et « ios-source » séparément : « releases/latest/download/… » tombe souvent sur une version
     * sans ce fichier (erreur 404).
     */
    private fun latest(repo: String, suffix: String): Published? = runCatching {
        val conn = java.net.URL("https://api.github.com/repos/$repo/releases?per_page=40").openConnection() as java.net.HttpURLConnection
        conn.connectTimeout = 10_000
        conn.readTimeout = 12_000
        conn.setRequestProperty("Accept", "application/vnd.github+json")
        try {
            if (conn.responseCode != 200) return@runCatching null
            val releases = org.json.JSONArray(conn.inputStream.bufferedReader().use { it.readText() })
            for (i in 0 until releases.length()) {
                val release = releases.getJSONObject(i)
                if (release.optBoolean("draft")) continue
                val assets = release.optJSONArray("assets") ?: continue
                for (j in 0 until assets.length()) {
                    val asset = assets.getJSONObject(j)
                    val link = asset.optString("browser_download_url")
                    if (link.isNotBlank() && asset.optString("name").lowercase().endsWith(suffix)) {
                        return@runCatching Published(release.optString("name").trim().substringAfterLast(' '), link)
                    }
                }
            }
            null
        } finally {
            conn.disconnect()
        }
    }.getOrNull()

    fun version(context: Context): String = runCatching {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        "${info.versionName}"
    }.getOrDefault("?")
}

/** Une application de Faxel, telle qu'elle est présentée dans « Nos applications ». */
class CatalogApp(val name: String, val repo: String, val pack: String?, val icon: Int?, val pitch: Int, val platforms: String) {
    val isMe: Boolean get() = repo == FaxelApps.ME_REPO
    val page: String get() = "https://github.com/$repo"

    /** Version installée sur ce téléphone, ou null. */
    fun installed(context: Context): String? = pack?.let {
        runCatching { context.packageManager.getPackageInfo(it, 0).versionName }.getOrNull()
    }
}

/** Dernière version publiée : son numéro (dernier mot du titre) et son fichier. */
class Published(val version: String, val link: String)

/** « Nos applications » : toutes les apps de Faxel, avec de quoi les ouvrir, les installer ou les mettre à jour. */
@Composable
fun OtherAppDialog(onClose: () -> Unit) {
    val context = LocalContext.current
    var notFound by remember { mutableStateOf<CatalogApp?>(null) }
    LaunchedEffect(Unit) {
        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { FaxelApps.refresh() }
    }
    notFound?.let { app ->
        AlertDialog(
            onDismissRequest = { notFound = null },
            title = { Text(stringResource(R.string.apps_not_found_title)) },
            text = { Text(stringResource(R.string.apps_not_found, app.name)) },
            confirmButton = {
                TextButton(onClick = {
                    FaxelApps.open(context, FaxelApps.releases(app.repo))
                    notFound = null
                }) { Text(stringResource(R.string.apps_open_github)) }
            },
            dismissButton = { TextButton(onClick = { notFound = null }) { Text(stringResource(R.string.close)) } },
        )
    }
    Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize(), color = Bg) {
            Column(Modifier.fillMaxSize()) {
                Row(Modifier.fillMaxWidth().padding(start = 18.dp, end = 8.dp, top = 12.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.apps_title), color = Ink, fontSize = 24.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    IconButton(onClick = onClose) { Icon(Icons.Rounded.Close, stringResource(R.string.close), tint = Ink) }
                }
                Column(
                    Modifier.weight(1f).verticalScroll(androidx.compose.foundation.rememberScrollState()).padding(horizontal = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    FaxelApps.catalog.forEach { app -> AppCard(app) { notFound = app } }
                    Text(stringResource(R.string.apps_hint), fontSize = 12.sp, color = Color.Gray)
                    Spacer(Modifier.height(24.dp))
                }
            }
        }
    }
}

@Composable
private fun AppCard(app: CatalogApp, onNotFound: () -> Unit) {
    val context = LocalContext.current
    val published = FaxelApps.published[app.repo]
    val installed = remember(app.repo) { app.installed(context) }
    var copied by remember { mutableStateOf(false) }
    fun share(link: String) {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, link)
        runCatching { context.startActivity(Intent.createChooser(send, app.name)) }
    }
    fun install() {
        if (published != null) FaxelApps.open(context, published.link) else onNotFound()
    }
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(Surface1).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            if (app.icon != null) {
                Image(painterResource(app.icon), null, Modifier.size(62.dp).clip(RoundedCornerShape(15.dp)))
            } else {
                Box(
                    Modifier.size(62.dp).clip(RoundedCornerShape(15.dp))
                        .background(Brush.linearGradient(listOf(Color(0xFF5856D6), Color(0xFF111116)))),
                    contentAlignment = Alignment.Center,
                ) { Icon(Icons.Rounded.Download, null, tint = Color.White, modifier = Modifier.size(30.dp)) }
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Text(app.name, color = Ink, fontSize = 19.sp, fontWeight = FontWeight.Bold)
                Text(stringResource(app.pitch), color = Color.Gray, fontSize = 14.sp, lineHeight = 19.sp)
                Text(app.platforms, color = Color.Gray, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                val version = installed ?: published?.version
                val state = when {
                    app.isMe -> stringResource(R.string.apps_this)
                    installed != null -> stringResource(R.string.apps_installed)
                    else -> null
                }
                if (version != null || state != null) {
                    Text(
                        listOfNotNull(state, version?.let { stringResource(R.string.apps_version, it) }).joinToString(" · "),
                        color = if (state != null) accent else Color.Gray, fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                    )
                }
            }
        }
        when {
            app.isMe -> OutlinedButton(onClick = { share(app.page) }, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.apps_share)) }
            app.pack != null -> {
                val launch = remember(app.repo) { context.packageManager.getLaunchIntentForPackage(app.pack) }
                if (launch != null) {
                    Button(onClick = { runCatching { context.startActivity(launch) } }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.apps_open, app.name))
                    }
                }
                if (installed == null) {
                    Button(onClick = { install() }, enabled = !FaxelApps.loading || published != null, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(if (FaxelApps.loading && published == null) R.string.apps_searching else R.string.apps_install))
                    }
                } else if (published != null && published.version != installed) {
                    OutlinedButton(onClick = { install() }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.apps_update, published.version))
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    TextButton(onClick = { FaxelApps.open(context, FaxelApps.releases(app.repo)) }) { Text("GitHub") }
                    TextButton(onClick = {
                        val clip = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                        clip.setPrimaryClip(ClipData.newPlainText("source", FaxelApps.source(app.repo)))
                        copied = true
                    }) { Text(stringResource(if (copied) R.string.apps_copied else R.string.apps_copy_ios)) }
                }
            }
            else -> {
                // Application pour PC : le téléphone peut seulement en envoyer le lien.
                if (published != null) {
                    Button(onClick = { share(published.link) }, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.apps_send_pc)) }
                } else {
                    Text(stringResource(R.string.apps_no_setup), color = Color.Gray, fontSize = 13.sp)
                }
                TextButton(onClick = { FaxelApps.open(context, app.page) }) { Text(stringResource(R.string.apps_open_github)) }
            }
        }
    }
}

/** « Évaluer l'application » : note et avis, par e-mail, sur GitHub ou partagés. */
@Composable
fun RateAppDialog(onClose: () -> Unit) {
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("rating", Context.MODE_PRIVATE) }
    var stars by remember { mutableIntStateOf(prefs.getInt("stars", 0)) }
    var comment by remember { mutableStateOf("") }
    val subject = stringResource(R.string.rate_subject, FaxelApps.ME, stars)
    val text = "★".repeat(stars) + "☆".repeat(5 - stars) + "\n\n" + comment + "\n\n— " + FaxelApps.ME + " " +
        FaxelApps.version(context) + " · " + Build.MANUFACTURER + " " + Build.MODEL + ", Android " + Build.VERSION.RELEASE
    AlertDialog(
        onDismissRequest = onClose,
        title = { Text(stringResource(R.string.rate_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
                    (1..5).forEach { value ->
                        Icon(
                            if (value <= stars) Icons.Rounded.Star else Icons.Rounded.StarBorder, null,
                            tint = if (value <= stars) Color(0xFFFFC107) else Color.Gray,
                            modifier = Modifier.size(40.dp).clickable { stars = value; prefs.edit().putInt("stars", value).apply() },
                        )
                    }
                }
                OutlinedTextField(comment, { comment = it }, modifier = Modifier.fillMaxWidth().heightIn(min = 110.dp),
                    placeholder = { Text(stringResource(R.string.rate_hint)) })
                Text(stringResource(R.string.rate_about), fontSize = 12.sp, color = Color.Gray)
                Button(enabled = stars > 0, modifier = Modifier.fillMaxWidth(), onClick = {
                    val uri = Uri.parse("mailto:" + FaxelApps.FEEDBACK_MAIL + "?subject=" + Uri.encode(subject) + "&body=" + Uri.encode(text))
                    runCatching { context.startActivity(Intent(Intent.ACTION_SENDTO, uri)) }
                }) { Text(stringResource(R.string.rate_mail)) }
                OutlinedButton(enabled = stars > 0, modifier = Modifier.fillMaxWidth(), onClick = {
                    FaxelApps.open(context, "https://github.com/" + FaxelApps.ME_REPO + "/issues/new?title=" + Uri.encode(subject) + "&body=" + Uri.encode(text))
                }) { Text(stringResource(R.string.rate_github)) }
                OutlinedButton(enabled = stars > 0, modifier = Modifier.fillMaxWidth(), onClick = {
                    val share = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, subject + "\n\n" + text)
                    runCatching { context.startActivity(Intent.createChooser(share, subject)) }
                }) { Text(stringResource(R.string.rate_share)) }
            }
        },
        confirmButton = { TextButton(onClick = onClose) { Text(stringResource(R.string.close)) } },
    )
}
