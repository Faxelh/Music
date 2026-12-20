package com.faxel.music.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.compose.foundation.clickable
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.faxel.music.R

/** Les deux applications : celle-ci et sa sœur, à installer depuis GitHub (APK) ou SideStore (iPhone). */
object FaxelApps {
    const val ME = "Music"
    const val ME_REPO = "Faxelh/Music"
    const val OTHER = "Cinevo"
    const val Cinevo = "Faxelh/OTHER_REPO"
    const val FEEDBACK_MAIL = "kwadioh@gmail.com"

    fun releases(repo: String) = "https://github.com/$repo/releases"
    fun source(repo: String) = "https://github.com/$repo/releases/download/ios-source/source.json"

    fun open(context: Context, link: String) {
        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }

    fun version(context: Context): String = runCatching {
        val info = context.packageManager.getPackageInfo(context.packageName, 0)
        "${info.versionName}"
    }.getOrDefault("?")
}

/** « Nos applications » : installer l'autre app. */
@Composable
fun OtherAppDialog(onClose: () -> Unit) {
    val context = LocalContext.current
    var copied by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onClose,
        title = { Text(stringResource(R.string.apps_title)) },
        text = {
            Column(Modifier.verticalScroll(androidx.compose.foundation.rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(FaxelApps.OTHER, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Text(stringResource(R.string.apps_pitch))
                Button(onClick = { FaxelApps.open(context, FaxelApps.releases(FaxelApps.Cinevo)) }, modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.apps_download_android))
                }
                OutlinedButton(onClick = {
                    val clip = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    clip.setPrimaryClip(ClipData.newPlainText("source", FaxelApps.source(FaxelApps.Cinevo)))
                    copied = true
                }, modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(if (copied) R.string.apps_copied else R.string.apps_copy_ios))
                }
                Text(stringResource(R.string.apps_hint), fontSize = 12.sp, color = Color.Gray)
                // FRemote : télécommande Google TV / Android TV, du même auteur.
                HorizontalDivider(Modifier.padding(vertical = 4.dp))
                Text("FRemote", fontSize = 20.sp, fontWeight = FontWeight.Bold)
                Text(stringResource(R.string.fremote_pitch))
                val launch = remember { context.packageManager.getLaunchIntentForPackage("com.faxel.fremote") }
                if (launch != null) {
                    Button(onClick = { runCatching { context.startActivity(launch) } }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.fremote_open))
                    }
                }
                OutlinedButton(onClick = { FaxelApps.open(context, "https://github.com/Faxelh/fremote/releases/latest/download/FRemote.apk") },
                    modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(if (launch != null) R.string.fremote_update else R.string.fremote_download))
                }
                TextButton(onClick = { FaxelApps.open(context, "https://github.com/Faxelh/fremote/releases") }) {
                    Text(stringResource(R.string.fremote_page))
                }
            }
        },
        confirmButton = { TextButton(onClick = onClose) { Text(stringResource(R.string.close)) } },
    )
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
