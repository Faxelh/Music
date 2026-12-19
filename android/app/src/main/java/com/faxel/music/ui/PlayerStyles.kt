package com.faxel.music.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

/** Les 20 pochettes et 20 visualiseurs ajoutés (mêmes styles que sur iPhone). */
object ExtraStyles {
    val covers = listOf(
        "hexagon", "halo", "film", "tv", "phone", "card3d", "fan", "mosaic", "bubble", "heart",
        "star", "diamond", "goldframe", "glass", "split", "orbit", "spinner", "stamp", "sticker", "eclipse",
    )
    val visualizers = listOf(
        "leds", "flame", "ribbons", "heartbeat", "bubbles", "stars", "skyline", "neonwave", "dna", "comet",
        "ripples", "confetti", "steps", "pulse", "matrix", "zigzag", "petals", "blocks", "spectrum", "snake",
    )

    /** Changement automatique : "0" manuel, "-1" à chaque morceau, sinon des secondes. */
    val intervals = listOf("0", "-1", "10", "30", "60", "300")
}


/** Noms (traduits) des styles ajoutés, pour les listes des réglages et des menus. */
val extraCoverLabels: List<Pair<String, Int>> = listOf(
    "hexagon" to com.faxel.music.R.string.st_hexagon,
    "halo" to com.faxel.music.R.string.st_halo,
    "film" to com.faxel.music.R.string.st_film,
    "tv" to com.faxel.music.R.string.st_tv,
    "phone" to com.faxel.music.R.string.st_phone,
    "card3d" to com.faxel.music.R.string.st_card3d,
    "fan" to com.faxel.music.R.string.st_fan,
    "mosaic" to com.faxel.music.R.string.st_mosaic,
    "bubble" to com.faxel.music.R.string.st_bubble,
    "heart" to com.faxel.music.R.string.st_heart,
    "star" to com.faxel.music.R.string.st_star,
    "diamond" to com.faxel.music.R.string.st_diamond,
    "goldframe" to com.faxel.music.R.string.st_goldframe,
    "glass" to com.faxel.music.R.string.st_glass,
    "split" to com.faxel.music.R.string.st_split,
    "orbit" to com.faxel.music.R.string.st_orbit,
    "spinner" to com.faxel.music.R.string.st_spinner,
    "stamp" to com.faxel.music.R.string.st_stamp,
    "sticker" to com.faxel.music.R.string.st_sticker,
    "eclipse" to com.faxel.music.R.string.st_eclipse,
)

val extraVisualizerLabels: List<Pair<String, Int>> = listOf(
    "leds" to com.faxel.music.R.string.st_leds,
    "flame" to com.faxel.music.R.string.st_flame,
    "ribbons" to com.faxel.music.R.string.st_ribbons,
    "heartbeat" to com.faxel.music.R.string.st_heartbeat,
    "bubbles" to com.faxel.music.R.string.st_bubbles,
    "stars" to com.faxel.music.R.string.st_stars,
    "skyline" to com.faxel.music.R.string.st_skyline,
    "neonwave" to com.faxel.music.R.string.st_neonwave,
    "dna" to com.faxel.music.R.string.st_dna,
    "comet" to com.faxel.music.R.string.st_comet,
    "ripples" to com.faxel.music.R.string.st_ripples,
    "confetti" to com.faxel.music.R.string.st_confetti,
    "steps" to com.faxel.music.R.string.st_steps,
    "pulse" to com.faxel.music.R.string.st_pulse,
    "matrix" to com.faxel.music.R.string.st_matrix,
    "zigzag" to com.faxel.music.R.string.st_zigzag,
    "petals" to com.faxel.music.R.string.st_petals,
    "blocks" to com.faxel.music.R.string.st_blocks,
    "spectrum" to com.faxel.music.R.string.st_spectrum,
    "snake" to com.faxel.music.R.string.st_snake,
)

val autoIntervalLabels: List<Pair<String, Int>> = listOf(
    "0" to com.faxel.music.R.string.st_every_0,
    "-1" to com.faxel.music.R.string.st_every_track,
    "10" to com.faxel.music.R.string.st_every_10,
    "30" to com.faxel.music.R.string.st_every_30,
    "60" to com.faxel.music.R.string.st_every_60,
    "300" to com.faxel.music.R.string.st_every_300,
)

/** Style suivant d'une liste (bouton du lecteur). */
fun nextStyle(current: String, ids: List<String>): String {
    val list = ids.filter { it != "none" && it != "photo" }
    val index = list.indexOf(current)
    return list[(index + 1).mod(list.size)]
}

/** Style au hasard, différent de l'actuel (changement automatique). */
fun randomStyle(current: String, ids: List<String>): String =
    ids.filter { it != current && it != "none" && it != "photo" }.randomOrNull() ?: current
/** Horloge en secondes qui avance tant que la musique joue (pour les animations). */
@Composable
fun rememberStyleClock(running: Boolean): Float {
    var time by remember { mutableFloatStateOf(0f) }
    val context = androidx.compose.ui.platform.LocalContext.current
    LaunchedEffect(running) {
        if (!running) return@LaunchedEffect
        var last = 0L
        while (true) {
            withFrameNanos { now ->
                if (last != 0L) time += (now - last) / 1_000_000_000f
                last = now
            }
            // 30 images par seconde au plus (moins si le téléphone chauffe) : l'écran à 120 Hz
            // redessinait les fonds et visualiseurs 4 fois plus souvent que nécessaire.
            kotlinx.coroutines.delay(Energy.frameDelayMs(context))
        }
    }
    return time
}

private val HexagonShape = GenericShape { size, _ ->
    val cx = size.width / 2; val cy = size.height / 2; val r = minOf(cx, cy)
    for (i in 0 until 6) {
        val a = i / 6.0 * 2 * PI - PI / 2
        val x = cx + (cos(a) * r).toFloat(); val y = cy + (sin(a) * r).toFloat()
        if (i == 0) moveTo(x, y) else lineTo(x, y)
    }
    close()
}

private val StarShape = GenericShape { size, _ ->
    val cx = size.width / 2; val cy = size.height / 2; val outer = minOf(cx, cy); val inner = outer * 0.5f
    for (i in 0 until 10) {
        val r = if (i % 2 == 0) outer else inner
        val a = i / 10.0 * 2 * PI - PI / 2
        val x = cx + (cos(a) * r).toFloat(); val y = cy + (sin(a) * r).toFloat()
        if (i == 0) moveTo(x, y) else lineTo(x, y)
    }
    close()
}

private val HeartShape = GenericShape { size, _ ->
    val w = size.width; val h = size.height
    moveTo(w * 0.5f, h * 0.92f)
    cubicTo(w * 0.18f, h * 0.72f, 0f, h * 0.55f, 0f, h * 0.32f)
    cubicTo(0f, h * 0.05f, w * 0.42f, h * 0.0f, w * 0.5f, h * 0.22f)
    cubicTo(w * 0.58f, h * 0.0f, w, h * 0.05f, w, h * 0.32f)
    cubicTo(w, h * 0.55f, w * 0.82f, h * 0.72f, w * 0.5f, h * 0.92f)
    close()
}

/**
 * Pochette supplémentaire. [art] dessine la pochette du morceau (taille, forme, modificateur).
 */
@Composable
fun ExtraCover(
    style: String,
    size: Dp,
    bass: Float,
    playing: Boolean,
    accent: Color,
    art: @Composable (Dp, Shape, Modifier) -> Unit,
) {
    val time = rememberStyleClock(playing)
    val pulse = if (playing) 1f + bass * 0.05f else 1f
    Box(Modifier.size(size), contentAlignment = Alignment.Center) {
        when (style) {
            "hexagon" -> art(size * 0.86f, HexagonShape, Modifier.scale(pulse).shadow(18.dp, HexagonShape).border(4.dp, accent, HexagonShape))
            "halo" -> {
                Canvas(Modifier.fillMaxSize()) {
                    for (ring in 0 until 3) {
                        drawCircle(accent.copy(alpha = 0.5f - ring * 0.14f), radius = this.size.minDimension / 2 * (0.86f + ring * 0.05f + bass * 0.06f), style = Stroke(2.dp.toPx()))
                    }
                }
                art(size * 0.74f, CircleShape, Modifier)
            }
            "film" -> Column(
                Modifier.rotate(if (playing) -2f else 0f).shadow(16.dp).background(Color(0xFF141414)).padding(horizontal = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Sprockets(size)
                art(size * 0.8f, RoundedCornerShape(2.dp), Modifier.height(size * 0.62f))
                Sprockets(size)
            }
            "tv" -> Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.scale(pulse)) {
                Box(Modifier.clip(RoundedCornerShape(26.dp)).background(Color(0xFF5C3824)).padding(12.dp)) {
                    art(size * 0.72f, RoundedCornerShape(18.dp), Modifier.height(size * 0.54f))
                    Canvas(Modifier.width(size * 0.72f).height(size * 0.54f).clip(RoundedCornerShape(18.dp))) {
                        var y = 0f
                        while (y < this.size.height) { drawRect(Color.Black.copy(alpha = 0.18f), Offset(0f, y), Size(this.size.width, 1f)); y += 4f }
                    }
                }
                Row(Modifier.padding(top = 6.dp)) {
                    Box(Modifier.size(8.dp, 24.dp).rotate(-25f).background(Color(0xFF333333), RoundedCornerShape(4.dp)))
                    Spacer(Modifier.width(size * 0.3f))
                    Box(Modifier.size(8.dp, 24.dp).rotate(25f).background(Color(0xFF333333), RoundedCornerShape(4.dp)))
                }
            }
            "phone" -> Box(Modifier.scale(pulse).shadow(22.dp, RoundedCornerShape(32.dp)).background(Color.Black, RoundedCornerShape(32.dp)).padding(6.dp)) {
                art(size * 0.5f, RoundedCornerShape(26.dp), Modifier.height(size * 0.86f))
                Box(Modifier.align(Alignment.TopCenter).padding(top = 10.dp).size(size * 0.16f, 10.dp).background(Color.Black, RoundedCornerShape(5.dp)))
            }
            "card3d" -> art(size * 0.78f, RoundedCornerShape(20.dp), Modifier.graphicsLayer {
                rotationY = sin(time * 0.6f) * 18f
                cameraDistance = 12 * density
            }.shadow(24.dp, RoundedCornerShape(20.dp)))
            "fan" -> listOf(-14f, 0f, 14f).forEach { angle ->
                art(size * 0.62f, RoundedCornerShape(16.dp), Modifier.graphicsLayer {
                    rotationZ = angle * (if (playing) 1f + bass * 0.4f else 0.6f)
                    transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0.5f, 1f)
                }.shadow(10.dp, RoundedCornerShape(16.dp)))
            }
            "mosaic" -> {
                val whole = size * 0.84f
                val tile = whole / 3
                Column {
                    for (row in 0 until 3) {
                        Row {
                            for (column in 0 until 3) {
                                Box(Modifier.padding(2.dp).size(tile - 4.dp).clipToBounds().scale(if ((row + column) % 2 == 0) 1f + bass * 0.06f else 1f)) {
                                    art(whole, RoundedCornerShape(0.dp), Modifier.requiredSize(whole).graphicsLayer {
                                        translationX = (whole.toPx() / 2 - tile.toPx() * (column + 0.5f))
                                        translationY = (whole.toPx() / 2 - tile.toPx() * (row + 0.5f))
                                    })
                                }
                            }
                        }
                    }
                }
            }
            "bubble" -> Box(contentAlignment = Alignment.Center) {
                art(size * 0.8f, CircleShape, Modifier.graphicsLayer {
                    scaleX = pulse * (1f + sin(time * 2f) * 0.03f); scaleY = pulse * (1f - sin(time * 2f) * 0.03f)
                })
                Box(Modifier.size(size * 0.8f).clip(CircleShape).background(Brush.linearGradient(listOf(Color.White.copy(alpha = 0.4f), Color.Transparent), end = Offset(200f, 200f))))
            }
            "heart" -> art(size * 0.86f, HeartShape, Modifier.scale(pulse * (1f + if (playing) abs(sin(time * 2.4f)) * 0.04f else 0f)).shadow(16.dp, HeartShape))
            "star" -> art(size * 0.9f, StarShape, Modifier.rotate(if (playing) time * 8f else 0f))
            "diamond" -> art(size * 0.64f, RoundedCornerShape(6.dp), Modifier.rotate(45f).scale(pulse).border(3.dp, accent, RoundedCornerShape(6.dp)))
            "goldframe" -> Box(Modifier.shadow(18.dp).background(Brush.linearGradient(listOf(Color(0xFFF2CC66), Color(0xFF99691F), Color(0xFFFAE08C)))).padding(size * 0.06f)) {
                art(size * 0.7f, RoundedCornerShape(0.dp), Modifier)
            }
            "glass" -> Box(contentAlignment = Alignment.Center, modifier = Modifier.scale(pulse)) {
                art(size * 0.86f, RoundedCornerShape(28.dp), Modifier.graphicsLayer { alpha = 0.55f })
                art(size * 0.66f, RoundedCornerShape(20.dp), Modifier.border(1.5.dp, Color.White.copy(alpha = 0.5f), RoundedCornerShape(20.dp)))
            }
            "split" -> Row {
                Box(Modifier.size(size * 0.42f, size * 0.84f).clipToBounds().offset(y = (-bass * 18).dp)) {
                    art(size * 0.84f, RoundedCornerShape(0.dp), Modifier.requiredSize(size * 0.84f).graphicsLayer { translationX = (size * 0.21f).toPx() })
                }
                Spacer(Modifier.width((6 + bass * 30).dp))
                Box(Modifier.size(size * 0.42f, size * 0.84f).clipToBounds().offset(y = (bass * 18).dp)) {
                    art(size * 0.84f, RoundedCornerShape(0.dp), Modifier.requiredSize(size * 0.84f).graphicsLayer { translationX = -(size * 0.21f).toPx() })
                }
            }
            "orbit" -> {
                art(size * 0.7f, CircleShape, Modifier)
                Canvas(Modifier.fillMaxSize()) {
                    val r = this.size.minDimension * 0.46f
                    drawCircle(Color.White.copy(alpha = 0.18f), r, style = Stroke(1.dp.toPx()))
                    drawCircle(accent, 7.dp.toPx(), center + Offset(cos(time * 1.4f) * r, sin(time * 1.4f) * r))
                }
            }
            "spinner" -> {
                art(size * 0.72f, CircleShape, Modifier)
                Canvas(Modifier.size(size * 0.88f).rotate(time * 60f)) {
                    drawArc(Brush.sweepGradient(listOf(accent, Color.White, accent)), 0f, 270f, false,
                        style = Stroke(6.dp.toPx(), cap = StrokeCap.Round, pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(4f, 22f))))
                }
            }
            "stamp" -> Box(Modifier.rotate(3f).shadow(12.dp).background(Color(0xFFF5F5F5)).padding(10.dp)) {
                art(size * 0.68f, RoundedCornerShape(0.dp), Modifier)
            }
            "sticker" -> Box(Modifier.rotate(-6f + sin(time) * 2f).shadow(10.dp, RoundedCornerShape(30.dp)).background(Color.White, RoundedCornerShape(30.dp)).padding(8.dp)) {
                art(size * 0.74f, RoundedCornerShape(24.dp), Modifier)
            }
            else -> { // éclipse
                Box(Modifier.size(size * 0.9f).background(accent.copy(alpha = 0.3f), CircleShape))
                Box(Modifier.size(size * 0.76f).clip(CircleShape)) {
                    art(size * 0.76f, CircleShape, Modifier)
                    Box(Modifier.size(size * 0.76f).graphicsLayer { translationX = sin(time * 0.4f) * (size * 0.5f).toPx() }.background(Color.Black.copy(alpha = 0.75f), CircleShape))
                }
            }
        }
    }
}

@Composable
private fun Sprockets(size: Dp) {
    Row(Modifier.padding(vertical = 6.dp)) {
        repeat(8) {
            Box(Modifier.padding(horizontal = 3.dp).size(12.dp, 9.dp).background(Color.White.copy(alpha = 0.85f), RoundedCornerShape(2.dp)))
        }
    }
}

private fun hue(i: Int, count: Int): Color = Color.hsv((i.toFloat() / count.coerceAtLeast(1)) * 360f, 0.85f, 1f)

/** Dessine l'un des 20 visualiseurs ajoutés à partir des niveaux (0 à 1). */
fun DrawScope.drawExtraVisualizer(style: String, levels: List<Float>, time: Float, bass: Float, accent: Color) {
    if (levels.isEmpty()) return
    val count = levels.size
    val w = size.width; val h = size.height
    val step = w / count
    when (style) {
        "leds" -> levels.forEachIndexed { i, v ->
            val lit = (v * 6).toInt()
            for (level in 0 until 6) {
                val tint = if (level > 4) Color.Red else if (level > 2) Color.Yellow else Color.Green
                drawRoundRect(tint.copy(alpha = if (level < lit) 0.95f else 0.12f), Offset(i * step + 1, h - (level + 1) * h / 6 + 1), Size(step - 2, h / 6 - 2), CornerRadius(1f))
            }
        }
        "flame" -> levels.forEachIndexed { i, v ->
            val height = (v * h * (0.8f + 0.2f * sin(time * 9 + i))).coerceAtLeast(3f)
            drawRoundRect(Brush.verticalGradient(listOf(Color.Red.copy(alpha = 0.6f), Color(0xFFFF9500), Color.Yellow), startY = h - height, endY = h),
                Offset(i * step + 1, h - height), Size(step - 2, height), CornerRadius(step / 2))
        }
        "ribbons" -> for (ribbon in 0 until 3) {
            val path = Path()
            var x = 0f
            while (x <= w) {
                val y = h / 2 + sin(x / 22 + time * (1.5f + ribbon) + ribbon) * h * 0.35f * (0.3f + bass)
                if (x == 0f) path.moveTo(x, y) else path.lineTo(x, y)
                x += 3f
            }
            drawPath(path, hue(ribbon, 3).copy(alpha = 0.85f), style = Stroke(2.dp.toPx()))
        }
        "heartbeat" -> {
            val path = Path()
            val shift = (time * 80) % w
            var x = 0f
            while (x <= w) {
                val local = (x + shift) % 70
                var y = h / 2
                if (local > 30 && local < 34) y -= h * 0.45f * (0.4f + bass)
                if (local >= 34 && local < 38) y += h * 0.3f * (0.4f + bass)
                if (x == 0f) path.moveTo(x, y) else path.lineTo(x, y)
                x += 2f
            }
            drawPath(path, Color.Green, style = Stroke(2.dp.toPx()))
        }
        "bubbles" -> levels.forEachIndexed { i, v ->
            val rise = (time * 18 + i * 13) % (h + 20)
            val r = 2 + v * 7
            drawCircle(hue(i, count).copy(alpha = 0.8f), r, Offset(i * step + r, h - rise + r), style = Stroke(1.2f))
        }
        "stars" -> for (i in 0 until 14) {
            val x = (time * 60 + i * 47) % (w + 40) - 20
            val y = i / 14f * h
            drawLine(Brush.horizontalGradient(listOf(Color.Transparent, Color.White), startX = x - 30, endX = x), Offset(x, y), Offset(x - 14 - bass * 30, y), 1.5f)
        }
        "skyline" -> levels.forEachIndexed { i, v ->
            val height = (v * h).coerceAtLeast(6f)
            drawRect(Color(0xFF262626), Offset(i * step, h - height), Size(step - 1, height))
            var row = h - height + 4
            while (row < h - 2 && height > 12) {
                drawRect(Color.Yellow.copy(alpha = if (v > 0.3f) 0.9f else 0.3f), Offset(i * step + 2, row), Size((step - 5).coerceAtLeast(1f), 2f))
                row += 5
            }
        }
        "neonwave" -> {
            val path = Path()
            levels.forEachIndexed { i, v -> val p = Offset(i * step + step / 2, h - v * h * 0.9f - 2); if (i == 0) path.moveTo(p.x, p.y) else path.lineTo(p.x, p.y) }
            drawPath(path, Color.Cyan.copy(alpha = 0.35f), style = Stroke(7f))
            drawPath(path, Color.Cyan, style = Stroke(2f))
        }
        "dna" -> levels.forEachIndexed { i, v ->
            val x = i * step + step / 2
            val phase = i / 3f + time * 3
            val a = h / 2 + sin(phase) * h * 0.4f
            val b = h / 2 - sin(phase) * h * 0.4f
            drawLine(Color.White.copy(alpha = 0.25f + v * 0.6f), Offset(x, a), Offset(x, b), 1f)
            drawCircle(Color(0xFFFF4F9A), 2.5f, Offset(x, a)); drawCircle(Color.Cyan, 2.5f, Offset(x, b))
        }
        "comet" -> {
            val x = (time * 0.4f % 1f) * w
            val y = h / 2 + sin(time * 3) * h * 0.3f
            for (tail in 0 until 20) drawCircle(Color(0xFFFF9500).copy(alpha = 1f - tail / 20f), (5f - tail * 0.25f).coerceAtLeast(0.5f), Offset(x - tail * (4 + bass * 6), y))
        }
        "ripples" -> for (ring in 0 until 4) {
            val grow = (time * 0.8f + ring * 0.25f) % 1f
            val r = grow * w / 2 * (0.6f + bass)
            drawOval(Color.Cyan.copy(alpha = 1f - grow), Offset(w / 2 - r, h / 2 - r * 0.25f), Size(r * 2, r * 0.5f), style = Stroke(1.5f))
        }
        "confetti" -> for (i in 0 until 36) {
            val fall = (time * 25 + i * 17) % (h + 10) - 5
            drawRect(hue(i, 36), Offset(((i * 37) % w.toInt().coerceAtLeast(1)).toFloat(), fall), Size(4f, 2f + bass * 4))
        }
        "steps" -> {
            val path = Path().apply {
                moveTo(0f, h)
                levels.forEachIndexed { i, v -> lineTo(i * step, h - v * h); lineTo((i + 1) * step, h - v * h) }
                lineTo(w, h); close()
            }
            drawPath(path, Brush.horizontalGradient(listOf(Color(0xFFAF52DE), Color(0xFF0A84FF))))
        }
        "pulse" -> {
            val r = (0.2f + bass * 0.8f) * h
            for (ring in 0 until 3) drawCircle(Color.White.copy(alpha = 0.6f - ring * 0.18f), r + ring * 6, Offset(w / 2, h / 2), style = Stroke(2f))
        }
        "matrix" -> levels.forEachIndexed { i, v ->
            for (d in 0 until (2 + v * 6).toInt()) {
                drawCircle(Color.Green.copy(alpha = 0.4f + v * 0.6f), 1.5f, Offset(i * step + step / 2, (time * 30 + d * 9 + i * 5) % h))
            }
        }
        "zigzag" -> {
            val path = Path()
            levels.forEachIndexed { i, v ->
                val y = if (i % 2 == 0) h / 2 - v * h * 0.48f else h / 2 + v * h * 0.48f
                if (i == 0) path.moveTo(i * step, y) else path.lineTo(i * step, y)
            }
            drawPath(path, Color.Yellow.copy(alpha = 0.4f), style = Stroke(5f))
            drawPath(path, Color.White, style = Stroke(1.5f))
        }
        "petals" -> levels.forEachIndexed { i, v ->
            val angle = i.toFloat() / count * 2 * PI.toFloat() + time * 0.5f
            val length = h * 0.15f + v * h * 0.45f
            drawLine(hue(i, count).copy(alpha = 0.8f), Offset(w / 2, h / 2), Offset(w / 2 + cos(angle) * length * 3, h / 2 + sin(angle) * length), 2f)
        }
        "blocks" -> levels.forEachIndexed { i, v ->
            val side = (v * h).coerceAtLeast(3f)
            val bw = minOf(step - 1, side)
            drawRoundRect(hue(i, count), Offset(i * step + (step - bw) / 2, (h - side) / 2), Size(bw, side), CornerRadius(2f))
        }
        "spectrum" -> {
            val path = Path().apply {
                moveTo(0f, h)
                levels.forEachIndexed { i, v -> lineTo(i * step + step / 2, h - v * h) }
                lineTo(w, h); close()
            }
            drawPath(path, Brush.horizontalGradient(listOf(Color.Red, Color(0xFFFF9500), Color.Yellow, Color.Green, Color.Cyan, Color.Blue, Color(0xFFAF52DE))))
        }
        else -> { // serpent
            val path = Path()
            levels.forEachIndexed { i, v ->
                val p = Offset(i * step + step / 2, h / 2 + sin(time * 4 + i / 2f) * h * 0.3f * (0.4f + v))
                if (i == 0) path.moveTo(p.x, p.y) else path.lineTo(p.x, p.y)
            }
            drawPath(path, Brush.horizontalGradient(listOf(Color.Green, Color.Yellow)), style = Stroke(5f, cap = StrokeCap.Round))
        }
    }
}

/**
 * Changement automatique de la pochette, du visualiseur et du fond :
 * "0" manuel, "-1" à chaque morceau, sinon toutes les N secondes.
 */
@Composable
fun AutoStyleRotation(
    trackKey: Any?,
    coverEvery: String,
    visualizerEvery: String,
    backgroundEvery: String,
    onCover: () -> Unit,
    onVisualizer: () -> Unit,
    onBackground: () -> Unit,
) {
    var first by remember { androidx.compose.runtime.mutableStateOf(true) }
    LaunchedEffect(trackKey) {
        if (first) { first = false; return@LaunchedEffect }
        if (coverEvery == "-1") onCover()
        if (visualizerEvery == "-1") onVisualizer()
        if (backgroundEvery == "-1") onBackground()
    }
    LaunchedEffect(coverEvery, visualizerEvery, backgroundEvery) {
        var seconds = 0
        while (true) {
            kotlinx.coroutines.delay(1000)
            seconds++
            coverEvery.toIntOrNull()?.takeIf { it > 0 && seconds % it == 0 }?.let { onCover() }
            visualizerEvery.toIntOrNull()?.takeIf { it > 0 && seconds % it == 0 }?.let { onVisualizer() }
            backgroundEvery.toIntOrNull()?.takeIf { it > 0 && seconds % it == 0 }?.let { onBackground() }
        }
    }
}
