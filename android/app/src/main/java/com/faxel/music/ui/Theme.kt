package com.faxel.music.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import com.faxel.music.data.Settings

fun colorFromHex(hex: String): Color {
    val clean = hex.trim().removePrefix("#")
    val value = clean.toLongOrNull(16) ?: 0xFF2D60L
    return Color(0xFF000000 or value)
}

val accent: Color get() = colorFromHex(Settings.accent.value)

/** Palettes des pochettes de secours (selon le morceau). */
val artworkPalettes = listOf(
    listOf(Color(0xFFFF2D60), Color(0xFFFF9500)),
    listOf(Color(0xFF5E5CE6), Color(0xFFBF5AF2)),
    listOf(Color(0xFF0A84FF), Color(0xFF00C7BE)),
    listOf(Color(0xFF34C759), Color(0xFF30B0C7)),
    listOf(Color(0xFFFF9F0A), Color(0xFFFF375F)),
    listOf(Color(0xFFAF52DE), Color(0xFFFF2D55)),
    listOf(Color(0xFF64D2FF), Color(0xFF5E5CE6)),
)

fun paletteFor(seed: Long): List<Color> = artworkPalettes[((seed % artworkPalettes.size + artworkPalettes.size) % artworkPalettes.size).toInt()]

/** Mode clair ou sombre (Réglages › Thème), mis à jour par MusicTheme. */
var isLightTheme by androidx.compose.runtime.mutableStateOf(false)

/** Texte principal, fond, surfaces : suivent le thème clair ou sombre. */
val Ink: Color get() = if (isLightTheme) Color(0xFF111116) else Color.White
val Bg: Color get() = if (isLightTheme) Color(0xFFF4F4F8) else Color.Black
val Surface1: Color get() = if (isLightTheme) Color(0xFFFFFFFF) else Color(0xFF16161A)
val Surface2: Color get() = if (isLightTheme) Color(0xFFEDEDF2) else Color(0xFF1C1C21)

@Composable
fun MusicTheme(content: @Composable () -> Unit) {
    val main = accent
    val light = when (com.faxel.music.data.Settings.theme.value) {
        "light" -> true
        "system" -> !androidx.compose.foundation.isSystemInDarkTheme()
        else -> false
    }
    if (isLightTheme != light) isLightTheme = light
    val view = androidx.compose.ui.platform.LocalView.current
    if (!view.isInEditMode) {
        androidx.compose.runtime.SideEffect {
            val window = (view.context as? android.app.Activity)?.window ?: return@SideEffect
            val bars = androidx.core.view.WindowCompat.getInsetsController(window, view)
            bars.isAppearanceLightStatusBars = light
            bars.isAppearanceLightNavigationBars = light
        }
    }
    val scheme = if (light) androidx.compose.material3.lightColorScheme(
        primary = main,
        secondary = main,
        tertiary = main,
        background = Bg,
        surface = Surface1,
        surfaceVariant = Surface2,
        surfaceContainer = Surface1,
        surfaceContainerHigh = Surface2,
        onBackground = Ink,
        onSurface = Ink,
        onPrimary = Color.White,
    ) else darkColorScheme(
        primary = main,
        secondary = main,
        tertiary = main,
        background = Color.Black,
        surface = Color(0xFF111114),
        surfaceVariant = Color(0xFF1C1C21),
        surfaceContainer = Color(0xFF16161A),
        surfaceContainerHigh = Color(0xFF1E1E24),
        onBackground = Color.White,
        onSurface = Color.White,
        onPrimary = Color.White,
    )
    val density = androidx.compose.ui.platform.LocalDensity.current
    val scale = com.faxel.music.data.Settings.textScale.value.coerceIn(0.85f, 1.25f)
    androidx.compose.runtime.CompositionLocalProvider(
        androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(density.density, density.fontScale * scale),
    ) {
    MaterialTheme(colorScheme = scheme, typography = appTypography(com.faxel.music.data.Settings.appFont.value), content = content)
    }
}

/** Police choisie dans les Réglages, appliquée à tous les textes de l'app. */
fun appTypography(name: String): androidx.compose.material3.Typography {
    val base = androidx.compose.material3.Typography()
    fun sys(name: String) = androidx.compose.ui.text.font.FontFamily(
        android.graphics.Typeface.create(name, android.graphics.Typeface.NORMAL),
    )
    val family = when (name) {
        "serif" -> androidx.compose.ui.text.font.FontFamily.Serif
        "mono" -> androidx.compose.ui.text.font.FontFamily.Monospace
        "cursive" -> androidx.compose.ui.text.font.FontFamily.Cursive
        "condensed" -> sys("sans-serif-condensed")
        "condensed_light" -> sys("sans-serif-condensed-light")
        "condensed_medium" -> sys("sans-serif-condensed-medium")
        "light" -> sys("sans-serif-light")
        "thin" -> sys("sans-serif-thin")
        "medium" -> sys("sans-serif-medium")
        "black" -> sys("sans-serif-black")
        "smallcaps" -> sys("sans-serif-smallcaps")
        "casual" -> sys("casual")
        "serif_mono" -> sys("serif-monospace")
        else -> return base
    }
    return base.copy(
        displayLarge = base.displayLarge.copy(fontFamily = family),
        displayMedium = base.displayMedium.copy(fontFamily = family),
        displaySmall = base.displaySmall.copy(fontFamily = family),
        headlineLarge = base.headlineLarge.copy(fontFamily = family),
        headlineMedium = base.headlineMedium.copy(fontFamily = family),
        headlineSmall = base.headlineSmall.copy(fontFamily = family),
        titleLarge = base.titleLarge.copy(fontFamily = family),
        titleMedium = base.titleMedium.copy(fontFamily = family),
        titleSmall = base.titleSmall.copy(fontFamily = family),
        bodyLarge = base.bodyLarge.copy(fontFamily = family),
        bodyMedium = base.bodyMedium.copy(fontFamily = family),
        bodySmall = base.bodySmall.copy(fontFamily = family),
        labelLarge = base.labelLarge.copy(fontFamily = family),
        labelMedium = base.labelMedium.copy(fontFamily = family),
        labelSmall = base.labelSmall.copy(fontFamily = family),
    )
}
