package com.faxel.music.ui

import androidx.compose.foundation.layout.height
import kotlin.math.roundToInt
import android.net.Uri
import com.faxel.music.data.str
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatDelegate
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.os.LocaleListCompat
import com.faxel.music.R
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import com.faxel.music.data.AudioAnalysis
import com.faxel.music.data.MusicRepository
import com.faxel.music.data.Settings

val coverStyles = listOf(
    "square" to R.string.cover_square,
    "round" to R.string.cover_round,
    "vinyl" to R.string.cover_vinyl,
    "cd" to R.string.cover_cd,
    "floating" to R.string.cover_floating,
) + extraCoverLabels

val backgroundStyles = listOf(
    "artwork" to R.string.bg_artwork,
    "aurora" to R.string.bg_aurora,
    "rainbow" to R.string.bg_rainbow,
    "black" to R.string.bg_black,
    "photo" to R.string.bg_photo,
)

val fontStyles = listOf(
    "default" to R.string.font_default,
    "condensed" to R.string.font_condensed,
    "serif" to R.string.font_serif,
    "mono" to R.string.font_mono,
    "cursive" to R.string.font_cursive,
    "light" to R.string.font_light,
    "thin" to R.string.font_thin,
    "medium" to R.string.font_medium,
    "black" to R.string.font_black,
    "condensed_light" to R.string.font_condensed_light,
    "condensed_medium" to R.string.font_condensed_medium,
    "smallcaps" to R.string.font_smallcaps,
    "casual" to R.string.font_casual,
    "serif_mono" to R.string.font_serif_mono,
)

val visualizerStyles = listOf(
    "bars" to R.string.vis_bars,
    "mirror" to R.string.vis_mirror,
    "wave" to R.string.vis_wave,
    "dots" to R.string.vis_dots,
    "rainbow" to R.string.vis_rainbow,
    "aurora" to R.string.vis_aurora,
    "line" to R.string.vis_line,
) + extraVisualizerLabels + listOf("none" to R.string.vis_none)

private val languages = listOf(
    "" to R.string.lang_system,
    "fr" to R.string.lang_fr,
    "en" to R.string.lang_en,
    "es" to R.string.lang_es,
    "de" to R.string.lang_de,
    "ru" to R.string.lang_ru,
)

@Composable
fun SettingsScreen() {
    val context = androidx.compose.ui.platform.LocalContext.current
    var naming by remember { mutableStateOf(false) }
    var eqOpen by remember { mutableStateOf(false) }
    var cleanupOpen by remember { mutableStateOf(false) }
    var iconDialog by remember { mutableStateOf(false) }
    val analysisScope = rememberCoroutineScope()
    val currentLang = AppCompatDelegate.getApplicationLocales().toLanguageTags().substringBefore('-')
    // Fond « Ma photo » : choisir une image, ou reprendre celle déjà choisie.
    val photoPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            runCatching { context.contentResolver.takePersistableUriPermission(uri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            Settings.backgroundPhoto.value = uri.toString()
            Settings.background.value = "photo"
        }
    }
    var askingPhoto by remember { mutableStateOf(false) }
    if (askingPhoto) {
        AlertDialog(
            onDismissRequest = { askingPhoto = false },
            title = { Text(stringResource(R.string.bg_photo)) },
            confirmButton = {
                TextButton({ askingPhoto = false; Settings.background.value = "photo" }) { Text(stringResource(R.string.photo_use_current)) }
            },
            dismissButton = {
                TextButton({
                    askingPhoto = false
                    photoPicker.launch(androidx.activity.result.PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                }) { Text(stringResource(R.string.photo_change)) }
            },
        )
    }

    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 32.dp)) {
        item {
            Text(
                stringResource(R.string.tab_settings), color = Ink, fontSize = 30.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.statusBarsPadding().padding(horizontal = 16.dp, vertical = 12.dp),
            )
        }
        item { ThemeQuickPicker(Settings.theme.value) { Settings.theme.value = it } }

        item { Group(stringResource(R.string.profile)) }
        item {
            SettingRow(stringResource(R.string.your_name), Settings.userName.value.ifBlank { "—" }) { naming = true }
            SwitchRow(stringResource(R.string.normalize_volume), Settings.normalizeVolume.value) {
                Settings.normalizeVolume.value = it
            }
            SwitchRow(stringResource(R.string.floating_bubble), Settings.floatingBubble.value) { on ->
                Settings.floatingBubble.value = on
                if (on && !com.faxel.music.playback.FloatingBubble.allowed(context)) {
                    com.faxel.music.playback.FloatingBubble.askPermission(context)
                }
            }
            // Sonnerie du jour : un favori différent chaque jour (Android seulement).
            var daily by remember { mutableStateOf(DailyRingtone.enabled(context)) }
            SwitchRow(stringResource(R.string.rt_daily), daily) { on ->
                daily = on
                DailyRingtone.setEnabled(context, on)
                if (on && !RingtoneMaker.canSet(context)) RingtoneMaker.askPermission(context)
            }
            SwitchRow(stringResource(R.string.soft_transitions), Settings.softTransitions.value) {
                Settings.softTransitions.value = it
                if (!it) com.faxel.music.playback.PlaybackService.player?.volume = 1f
            }
            SwitchRow(stringResource(R.string.skip_silence), Settings.skipSilence.value) {
                Settings.skipSilence.value = it
                com.faxel.music.playback.PlaybackService.player?.skipSilenceEnabled = it
            }
            SettingRow(
                stringResource(R.string.analyze_library),
                if (AudioAnalysis.running) "${(AudioAnalysis.progress * 100).toInt()} %" else "${AudioAnalysis.traits.size}",
            ) {
                if (!AudioAnalysis.running) {
                    analysisScope.launch(Dispatchers.IO) { AudioAnalysis.analyzeAll(MusicRepository.songs) }
                }
            }
        }
        item {
            ChoiceRow(stringResource(R.string.language), languages, currentLang) { tag ->
                AppCompatDelegate.setApplicationLocales(
                    if (tag.isEmpty()) LocaleListCompat.getEmptyLocaleList() else LocaleListCompat.forLanguageTags(tag),
                )
            }
        }

        item { Group(stringResource(R.string.appearance)) }
        item {
            ChoiceRow(
                stringResource(R.string.theme_title),
                listOf("dark" to R.string.theme_dark, "light" to R.string.theme_light, "system" to R.string.theme_system),
                Settings.theme.value,
            ) { Settings.theme.value = it }
        }
        item {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
                Text(stringResource(R.string.accent_color), color = Ink, fontSize = 16.sp)
                Spacer(Modifier.size(10.dp))
                LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    items(Settings.accents) { hex ->
                        val selected = Settings.accent.value.equals(hex, true)
                        Box(
                            Modifier
                                .size(38.dp)
                                .clip(CircleShape)
                                .background(colorFromHex(hex))
                                .border(if (selected) 3.dp else 0.dp, Ink, CircleShape)
                                .clickable { Settings.accent.value = hex },
                        )
                    }
                }
            }
        }
        item { ChoiceRow(stringResource(R.string.font_title), fontStyles, Settings.appFont.value) { Settings.appFont.value = it } }
        item {
            SizeSlider(stringResource(R.string.text_size), Settings.textScale.value, 0.85f..1.25f, 1f, { "${(it * 100).toInt()} %" }) {
                Settings.textScale.value = (it * 20).roundToInt() / 20f
            }
        }
        item { ChoiceRow(stringResource(R.string.cover_style), coverStyles, Settings.coverStyle.value) { Settings.coverStyle.value = it } }
        item {
            ChoiceRow(stringResource(R.string.background), backgroundStyles, Settings.background.value) { value ->
                if (value == "photo") {
                    if (Settings.backgroundPhoto.value.isNotBlank()) askingPhoto = true
                    else photoPicker.launch(androidx.activity.result.PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                } else Settings.background.value = value
            }
        }
        item { SwitchRow(stringResource(R.string.hide_cover), Settings.hideCover.value) { Settings.hideCover.value = it } }
        item { ChoiceRow(stringResource(R.string.visualizer), visualizerStyles, Settings.visualizer.value) { Settings.visualizer.value = it } }
        // Changement automatique : manuel, à chaque morceau, toutes les 10 s, 30 s, 1 min ou 5 min.
        item { ChoiceRow(stringResource(R.string.st_auto_title) + " · " + stringResource(R.string.st_auto_cover), autoIntervalLabels, Settings.autoCover.value) { Settings.autoCover.value = it } }
        item { ChoiceRow(stringResource(R.string.st_auto_title) + " · " + stringResource(R.string.st_auto_visualizer), autoIntervalLabels, Settings.autoVisualizer.value) { Settings.autoVisualizer.value = it } }
        item { ChoiceRow(stringResource(R.string.st_auto_title) + " · " + stringResource(R.string.st_auto_background), autoIntervalLabels, Settings.autoBackground.value) { Settings.autoBackground.value = it } }
        item { SwitchRow(stringResource(R.string.animations), Settings.animations.value) { Settings.animations.value = it } }

        item { Group(stringResource(R.string.playback)) }
        item { SettingRow(stringResource(R.string.equalizer), "") { eqOpen = true } }
        item {
            var auto by remember { mutableStateOf(com.faxel.music.playback.AutoQueue.enabled) }
            SwitchRow(stringResource(R.string.auto_queue), auto) {
                auto = it
                com.faxel.music.playback.AutoQueue.enabled = it
            }
        }
        item { SwitchRow(stringResource(R.string.lyrics_auto), Settings.lyricsAuto.value) { Settings.lyricsAuto.value = it } }
        item {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) {
                Text(stringResource(R.string.lyrics_size) + " : ${Settings.lyricsSize.value.toInt()}", color = Ink, fontSize = 16.sp)
                Slider(Settings.lyricsSize.value, { Settings.lyricsSize.value = it }, valueRange = 10f..40f)
            }
        }

        item {
            Column(Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) {
                Text(stringResource(R.string.home_title_size) + " : ${Settings.homeTitleSize.value.toInt()}", color = Ink, fontSize = 16.sp)
                Slider(Settings.homeTitleSize.value, { Settings.homeTitleSize.value = it }, valueRange = 10f..40f)
            }
        }
        item { SwitchRow(stringResource(R.string.season_setting), SeasonCenter.enabled) { SeasonCenter.change(context, it) } }

        item { Group(stringResource(R.string.backup_group)) }
        item { BackupRows() }

        item { Group(stringResource(R.string.library_group)) }
        item {
            SettingRow(stringResource(R.string.rescan), stringResource(R.string.songs_found, MusicRepository.songs.size)) {
                MusicRepository.refresh()
            }
        }
        item { SettingRow(str(R.string.lc_title), "Doublons") { cleanupOpen = true } }
        // Même ordre que sur iPhone : partager, avis, nouveautés, icône, nom, mises à jour, à propos.
        item { Group(stringResource(R.string.upd_section)) }
        item { SettingRow(stringResource(R.string.share_app), "") { shareApp(context, context.getString(R.string.share_app_text)) } }
        item { SettingRow(stringResource(R.string.send_feedback), "") { sendFeedback(context, "Music") } }
        item {
            var rating by remember { mutableStateOf(false) }
            SettingRow(stringResource(R.string.rate_title), "") { rating = true }
            if (rating) RateAppDialog { rating = false }
        }
        item {
            var apps by remember { mutableStateOf(false) }
            SettingRow(stringResource(R.string.apps_title), "Cinevo") { apps = true }
            if (apps) OtherAppDialog { apps = false }
        }
        item { com.faxel.music.update.ChangelogRow() }
        item { SettingRow(stringResource(R.string.settings_app_icon), "") { iconDialog = true } }
        item { com.faxel.music.update.AppNameRow() }
        item { com.faxel.music.update.UpdateSettingsRow() }
        item {
            Text(
                com.faxel.music.update.AppName.get(androidx.compose.ui.platform.LocalContext.current) + " " + com.faxel.music.update.Updater.currentVersion, color = Color.Gray, fontSize = 13.sp,
                modifier = Modifier.fillMaxWidth().padding(24.dp), textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            )
        }
    }

    if (iconDialog) AppIconDialog { iconDialog = false }

    if (naming) {
        NameDialog(stringResource(R.string.your_name), Settings.userName.value, onDismiss = { naming = false }) {
            Settings.userName.value = it.trim(); naming = false
        }
    }
    if (eqOpen) EqualizerSheet(onDismiss = { eqOpen = false })
    if (cleanupOpen) LibraryCleanupDialog(onDismiss = { cleanupOpen = false })
}

@Composable
private fun Group(title: String) {
    Text(
        title.uppercase(), color = MaterialTheme.colorScheme.primary, fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
        modifier = Modifier.padding(start = 16.dp, top = 22.dp, bottom = 4.dp),
    )
}

@Composable
private fun SettingRow(title: String, value: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, color = Ink, fontSize = 16.sp, modifier = Modifier.weight(1f))
        Text(value, color = Color.Gray, fontSize = 15.sp)
        Spacer(Modifier.width(6.dp))
        Text("›", color = Color.Gray, fontSize = 20.sp)
    }
}

@Composable
private fun SwitchRow(title: String, value: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable { onChange(!value) }.padding(horizontal = 16.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, color = Ink, fontSize = 16.sp, modifier = Modifier.weight(1f))
        Switch(value, onChange)
    }
}

@Composable
fun ChoiceRow(title: String, options: List<Pair<String, Int>>, selected: String, onSelect: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val label = options.firstOrNull { it.first == selected }?.second ?: options.first().second
    Box {
        SettingRow(title, stringResource(label)) { open = true }
        DropdownMenu(open, onDismissRequest = { open = false }, modifier = Modifier.clip(RoundedCornerShape(12.dp))) {
            options.forEach { (key, text) ->
                DropdownMenuItem(
                    text = { Text((if (key == selected) "✓ " else "") + stringResource(text)) },
                    onClick = { onSelect(key); open = false },
                )
            }
        }
    }
}


/** Sauvegarde et restauration des favoris, playlists et statistiques. */
@Composable
private fun BackupRows() {
    val context = LocalContext.current
    var message by remember { mutableStateOf<String?>(null) }
    var pending by remember { mutableStateOf<org.json.JSONObject?>(null) }
    val savedText = stringResource(R.string.backup_saved)
    val failedText = stringResource(R.string.backup_failed)
    val badText = stringResource(R.string.backup_bad)
    val doneText = stringResource(R.string.backup_restored)

    val create = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/json"),
    ) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        message = if (com.faxel.music.data.MusicBackup.write(context, uri)) savedText else failedText
    }
    val open = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument(),
    ) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        val root = com.faxel.music.data.MusicBackup.read(context, uri)
        if (root == null) message = badText else pending = root
    }

    Column {
        SettingRow(stringResource(R.string.backup_create), "") {
            create.launch(com.faxel.music.data.MusicBackup.fileName())
        }
        SettingRow(stringResource(R.string.backup_restore), "") {
            open.launch(arrayOf("application/json", "text/plain", "*/*"))
        }
        message?.let {
            Text(it, color = Color.Gray, fontSize = 13.sp, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
        }
        Text(
            stringResource(R.string.backup_note), color = Color.Gray, fontSize = 12.sp,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
        )
    }

    val root = pending
    if (root != null) {
        val (favorites, lists, counts) = com.faxel.music.data.MusicBackup.summary(root)
        AlertDialog(
            onDismissRequest = { pending = null },
            title = { Text(stringResource(R.string.backup_restore_q)) },
            text = { Text(stringResource(R.string.backup_summary, favorites, lists, counts)) },
            confirmButton = {
                TextButton(onClick = {
                    com.faxel.music.data.MusicBackup.restore(root, merge = true)
                    pending = null
                    message = doneText
                }) { Text(stringResource(R.string.backup_merge)) }
            },
            dismissButton = {
                TextButton(onClick = {
                    com.faxel.music.data.MusicBackup.restore(root, merge = false)
                    pending = null
                    message = doneText
                }) { Text(stringResource(R.string.backup_replace)) }
            },
        )
    }
}


/** Curseur de taille : titre, valeur affichée et remise à zéro. */
@Composable
fun SizeSlider(
    title: String,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    default: Float,
    label: (Float) -> String,
    onChange: (Float) -> Unit,
) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(title, color = Ink, fontSize = 15.sp, modifier = Modifier.weight(1f))
            Text(label(value), color = Ink.copy(alpha = 0.6f), fontSize = 15.sp)
        }
        Slider(value = value.coerceIn(range.start, range.endInclusive), onValueChange = onChange, valueRange = range)
        if (kotlin.math.abs(value - default) > 0.01f) {
            Text(
                stringResource(R.string.size_reset), color = MaterialTheme.colorScheme.primary, fontSize = 14.sp,
                modifier = Modifier.clickable { onChange(default) }.padding(vertical = 6.dp),
            )
        }
    }
}

/** Choix du thème bien visible, tout en haut des Réglages : Sombre, Clair ou Comme le téléphone. */
@Composable
fun ThemeQuickPicker(current: String, onChange: (String) -> Unit) {
    val options = listOf(
        "dark" to stringResource(R.string.theme_dark),
        "light" to stringResource(R.string.theme_light),
        "system" to stringResource(R.string.theme_system),
    )
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
        Text(stringResource(R.string.theme_title), color = Ink, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(8.dp))
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Surface2).padding(4.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            options.forEach { (key, label) ->
                val selected = current == key
                Box(
                    Modifier.weight(1f).clip(RoundedCornerShape(11.dp))
                        .background(if (selected) MaterialTheme.colorScheme.primary else Color.Transparent)
                        .clickable { onChange(key) }
                        .padding(vertical = 10.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(label, color = if (selected) Color.White else Ink, fontSize = 14.sp,
                        fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium, maxLines = 1)
                }
            }
        }
    }
}

private fun shareApp(context: android.content.Context, text: String) {
    val send = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
        type = "text/plain"
        putExtra(android.content.Intent.EXTRA_TEXT, text)
    }
    runCatching { context.startActivity(android.content.Intent.createChooser(send, null)) }
}

private fun sendFeedback(context: android.content.Context, app: String) {
    val mail = android.content.Intent(android.content.Intent.ACTION_SENDTO, android.net.Uri.parse("mailto:kwadioh@gmail.com?subject=" + android.net.Uri.encode(app)))
    runCatching { context.startActivity(mail) }
}
