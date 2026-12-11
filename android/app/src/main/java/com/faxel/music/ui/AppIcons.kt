package com.faxel.music.ui

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.faxel.music.R

/**
 * Icône de l'application au choix. Android ne sait pas changer l'icône d'une app installée :
 * on active l'« alias » correspondant dans le manifeste et on désactive les autres.
 */
object AppIcons {

    data class Option(val alias: String, val nameRes: Int, val image: Int)

    private const val PACKAGE = "com.faxel.music"

    val all = listOf(
        Option("Original", R.string.icon_original, R.drawable.ic_launcher_foreground),
        Option("Barres", R.string.icon_barres, R.drawable.ic_icone_barres),
        Option("Note", R.string.icon_note, R.drawable.ic_icone_note),
        Option("Vinyle", R.string.icon_vinyle, R.drawable.ic_icone_vinyle),
        Option("Onde", R.string.icon_onde, R.drawable.ic_icone_onde),
        Option("Egaliseur", R.string.icon_egaliseur, R.drawable.ic_icone_egaliseur),
        Option("Casque", R.string.icon_casque, R.drawable.ic_icone_casque),
        Option("Coeur", R.string.icon_coeur, R.drawable.ic_icone_coeur),
        Option("Lecture", R.string.icon_lecture, R.drawable.ic_icone_lecture),
        Option("Spectre", R.string.icon_spectre, R.drawable.ic_icone_spectre),
        Option("Cassette", R.string.icon_cassette, R.drawable.ic_icone_cassette),
        Option("Micro", R.string.icon_micro, R.drawable.ic_icone_micro),
        Option("Duonotes", R.string.icon_duonotes, R.drawable.ic_icone_duonotes),
        Option("Neon", R.string.icon_neon, R.drawable.ic_icone_neon),
        Option("Contour", R.string.icon_contour, R.drawable.ic_icone_contour),
        Option("Graphite", R.string.icon_graphite, R.drawable.ic_icone_graphite),
        Option("Clair", R.string.icon_clair, R.drawable.ic_icone_clair),
    )

    private fun component(context: Context, alias: String) =
        ComponentName(context.packageName, "$PACKAGE.IconeAlias$alias")

    /** L'icône active en ce moment (Original si aucune autre n'est activée). */
    fun current(context: Context): String {
        val manager = context.packageManager
        for (option in all) {
            if (option.alias == "Original") continue
            val state = runCatching { manager.getComponentEnabledSetting(component(context, option.alias)) }
                .getOrDefault(PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
            if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) return option.alias
        }
        return "Original"
    }

    /** Active la nouvelle icône d'abord, puis désactive les autres : jamais d'app sans icône. */
    fun choose(context: Context, alias: String) {
        val manager = context.packageManager
        runCatching {
            manager.setComponentEnabledSetting(
                component(context, alias),
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
        for (option in all) {
            if (option.alias == alias) continue
            runCatching {
                manager.setComponentEnabledSetting(
                    component(context, option.alias),
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
        }
    }
}

/** Réglages › Icône de l'application : grille d'icônes. */
@Composable
fun AppIconDialog(onClose: () -> Unit) {
    val context = LocalContext.current
    var current by remember { mutableStateOf(AppIcons.current(context)) }
    val tint = accent
    AlertDialog(
        onDismissRequest = onClose,
        confirmButton = { TextButton(onClose) { Text(stringResource(R.string.cancel)) } },
        title = { Text(stringResource(R.string.settings_app_icon)) },
        text = {
            Column {
                LazyVerticalGrid(
                    columns = GridCells.Adaptive(84.dp),
                    contentPadding = PaddingValues(vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
                    modifier = Modifier.heightIn(max = 380.dp),
                ) {
                    items(AppIcons.all) { option ->
                        val picked = option.alias == current
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier.clickable {
                                AppIcons.choose(context, option.alias)
                                current = option.alias
                            },
                        ) {
                            Box {
                                Image(
                                    painter = painterResource(option.image),
                                    contentDescription = null,
                                    contentScale = ContentScale.Crop,
                                    modifier = Modifier
                                        .size(72.dp)
                                        .clip(RoundedCornerShape(17.dp))
                                        .background(Color.Black.copy(alpha = 0.2f))
                                        .border(
                                            if (picked) 3.dp else 1.dp,
                                            if (picked) tint else Color.White.copy(alpha = 0.15f),
                                            RoundedCornerShape(17.dp),
                                        ),
                                )
                                if (picked) {
                                    Text(
                                        "✓",
                                        color = tint,
                                        fontSize = 18.sp,
                                        fontWeight = FontWeight.Bold,
                                        modifier = Modifier.align(Alignment.BottomEnd).padding(4.dp),
                                    )
                                }
                            }
                            Text(
                                stringResource(option.nameRes),
                                color = if (picked) tint else Color.White,
                                fontSize = 12.sp,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.fillMaxWidth().padding(top = 6.dp),
                            )
                        }
                    }
                }
                Text(
                    stringResource(R.string.icon_hint),
                    color = Color.Gray,
                    fontSize = 12.sp,
                    modifier = Modifier.padding(top = 10.dp),
                )
            }
        },
    )
}
