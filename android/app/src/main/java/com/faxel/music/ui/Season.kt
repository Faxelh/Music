package com.faxel.music.ui

import android.content.Context
import android.content.Intent
import android.provider.Settings.Global
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.CardGiftcard
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.NightsStay
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.faxel.music.R
import kotlinx.coroutines.delay
import java.util.Calendar
import java.util.GregorianCalendar
import kotlin.math.sin

/** Vœux des fêtes : trouvés avec la date du téléphone, sans réseau, et de retour chaque année. */
data class Season(val kind: Kind, val year: Int) {
    enum class Kind { Noel, Reveillon, NouvelAn }

    val key: String get() = kind.name + "-" + year

    /** Remplace « Bonjour » sur l'accueil. */
    val hello: Int
        get() = when (kind) {
            Kind.Noel -> R.string.season_noel
            Kind.Reveillon -> R.string.season_reveillon
            Kind.NouvelAn -> R.string.season_nouvelan
        }

    val icon: ImageVector
        get() = when (kind) {
            Kind.Noel -> Icons.Rounded.CardGiftcard
            Kind.Reveillon -> Icons.Rounded.NightsStay
            Kind.NouvelAn -> Icons.Rounded.AutoAwesome
        }

    val colors: List<Color>
        get() = if (kind == Kind.Noel) listOf(Color(0xFF0D5C3D), Color(0xFFB8212E)) else listOf(Color(0xFF29216B), Color(0xFF8C33C7))

    fun title(context: Context): String =
        if (kind == Kind.NouvelAn) context.getString(R.string.season_nouvelan_year, year.toString()) else context.getString(hello)

    fun message(context: Context): String = when (kind) {
        Kind.Noel -> context.getString(R.string.season_noel_text)
        Kind.Reveillon -> context.getString(R.string.season_reveillon_text, FaxelApps.ME, year.toString())
        Kind.NouvelAn -> context.getString(R.string.season_nouvelan_text, FaxelApps.ME)
    }

    companion object {
        /** La fête du jour, s'il y en a une. En russe, Noël est le 7 janvier. */
        fun at(date: Calendar, russian: Boolean): Season? {
            val year = date.get(Calendar.YEAR)
            val month = date.get(Calendar.MONTH)
            val day = date.get(Calendar.DAY_OF_MONTH)
            return when {
                month == Calendar.DECEMBER && day == 31 -> Season(Kind.Reveillon, year + 1)
                month == Calendar.JANUARY && day <= 5 -> Season(Kind.NouvelAn, year)
                russian -> if (month == Calendar.JANUARY && day in 6..8) Season(Kind.Noel, year) else null
                month == Calendar.DECEMBER && day in 24..26 -> Season(Kind.Noel, year)
                else -> null
            }
        }
    }
}

object SeasonCenter {
    var enabled by mutableStateOf(false)
        private set
    var hidden by mutableStateOf("")
        private set
    var shown by mutableStateOf<Season?>(null)
        private set

    private fun prefs(context: Context) = context.getSharedPreferences("season", Context.MODE_PRIVATE)

    fun load(context: Context) {
        hidden = prefs(context).getString("hidden", "").orEmpty()
        enabled = prefs(context).getBoolean("enabled", true)
    }

    fun change(context: Context, on: Boolean) {
        prefs(context).edit().putBoolean("enabled", on).apply()
        enabled = on
    }

    fun current(context: Context): Season? =
        if (!enabled) null else Season.at(GregorianCalendar(), context.resources.configuration.locales[0].language == "ru")

    /** Au premier passage pendant la fête : les vœux s'affichent, une seule fois. */
    fun offer(context: Context) {
        val season = current(context) ?: return
        if (prefs(context).getString("seen", "") == season.key) return
        prefs(context).edit().putString("seen", season.key).apply()
        shown = season
    }

    fun show(season: Season) { shown = season }

    fun close() { shown = null }

    /** La carte de l'accueil est rangée jusqu'à la prochaine fête. */
    fun hide(context: Context, season: Season) {
        prefs(context).edit().putString("hidden", season.key).apply()
        hidden = season.key
    }
}

private class Flake(private val index: Int) {
    private fun part(step: Double) = (((index + 1) * step) % 1.0).toFloat()

    val x = part(0.618034)
    val y = part(0.414214)
    val size = 4f + part(0.732051) * 6f
    val speed = 0.05f + part(0.236068) * 0.09f
    val phase = part(0.302776) * 6.28f
    val hue = part(0.541381)
}

private val flakes = List(48) { Flake(it) }

/** Neige à Noël, confettis au Nouvel An. S'arrête au bout de quelques secondes : le téléphone ne chauffe pas. */
@Composable
private fun SeasonParticles(snow: Boolean, modifier: Modifier) {
    val context = LocalContext.current
    var time by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(Unit) {
        val scale = runCatching { Global.getFloat(context.contentResolver, Global.ANIMATOR_DURATION_SCALE, 1f) }.getOrDefault(1f)
        if (scale == 0f) return@LaunchedEffect
        val start = withFrameNanos { it }
        while (time < 14f) withFrameNanos { time = (it - start) / 1_000_000_000f }
    }
    Canvas(modifier) {
        for (flake in flakes) {
            val fall = (flake.y + time * flake.speed) % 1.1f - 0.05f
            val center = Offset((flake.x + sin(time * 0.9f + flake.phase) * 0.025f) * size.width, fall * size.height)
            val side = flake.size.dp.toPx()
            if (snow) {
                drawCircle(Color.White.copy(alpha = 0.45f + flake.hue * 0.45f), side / 2f, center)
            } else {
                rotate((time * 2f + flake.phase) * 57.3f, center) {
                    drawRect(Color.hsv(flake.hue * 359f, 0.8f, 1f), Offset(center.x - side * 0.65f, center.y - side * 0.3f), Size(side * 1.3f, side * 0.6f))
                }
            }
        }
    }
}

/** Les vœux en plein écran, au premier passage ou en touchant la carte de l'accueil. */
@Composable
private fun SeasonCard(season: Season) {
    val context = LocalContext.current
    Dialog(onDismissRequest = { SeasonCenter.close() }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            SeasonParticles(season.kind == Season.Kind.Noel, Modifier.fillMaxSize())
            Column(
                Modifier.padding(24.dp).widthIn(max = 360.dp).clip(RoundedCornerShape(28.dp))
                    .background(Brush.linearGradient(season.colors)).verticalScroll(rememberScrollState()).padding(24.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(Modifier.size(84.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.16f)), contentAlignment = Alignment.Center) {
                    Icon(season.icon, null, tint = Color.White, modifier = Modifier.size(42.dp))
                }
                Text(season.title(context), color = Color.White, fontSize = 28.sp, lineHeight = 34.sp, fontWeight = FontWeight.ExtraBold, textAlign = TextAlign.Center)
                Text(season.message(context), color = Color.White, fontSize = 16.sp, lineHeight = 23.sp, textAlign = TextAlign.Center)
                Text(
                    stringResource(R.string.season_sign, FaxelApps.ME),
                    color = Color.White.copy(alpha = 0.8f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold,
                )
                Button(
                    onClick = { SeasonCenter.close() },
                    modifier = Modifier.fillMaxWidth().height(48.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = season.colors.first()),
                ) { Text(stringResource(R.string.season_thanks), fontWeight = FontWeight.Bold, fontSize = 16.sp) }
                TextButton(onClick = {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, season.title(context) + " !\n" + season.message(context))
                    runCatching { context.startActivity(Intent.createChooser(send, null)) }
                }) { Text(stringResource(R.string.season_share), color = Color.White, fontWeight = FontWeight.SemiBold) }
            }
        }
    }
}

/** Carte discrète de l'accueil pendant les fêtes : la toucher rouvre les vœux, la croix la range. */
@Composable
fun SeasonBanner(season: Season, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Brush.linearGradient(season.colors))
            .clickable { SeasonCenter.show(season) }.padding(start = 14.dp, end = 6.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(46.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.18f)), contentAlignment = Alignment.Center) {
            Icon(season.icon, null, tint = Color.White, modifier = Modifier.size(24.dp))
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(season.title(context), color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(season.message(context), color = Color.White.copy(alpha = 0.9f), fontSize = 13.sp, lineHeight = 17.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        Box(
            Modifier.size(40.dp).clip(CircleShape).clickable { SeasonCenter.hide(context, season) },
            contentAlignment = Alignment.Center,
        ) { Icon(Icons.Rounded.Close, stringResource(R.string.close), tint = Color.White, modifier = Modifier.size(18.dp)) }
    }
}

/** À poser une fois à la racine. `busy` : lecture en plein écran, les vœux attendent. */
@Composable
fun SeasonWishes(busy: Boolean) {
    val context = LocalContext.current
    LaunchedEffect(busy) {
        SeasonCenter.load(context)
        while (!busy) {
            delay(1_600)
            SeasonCenter.offer(context)
            // Minuit peut passer pendant que l'app est ouverte.
            delay(300_000)
        }
    }
    SeasonCenter.shown?.let { SeasonCard(it) }
}
