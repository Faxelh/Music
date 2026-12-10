package com.faxel.music.ui

import android.content.Context
import android.content.Intent
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.Hearing
import androidx.compose.material.icons.rounded.Leaderboard
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.faxel.music.R
import com.faxel.music.data.MusicRepository
import com.faxel.music.data.Settings
import com.faxel.music.data.Song
import com.faxel.music.playback.PlayerConnection
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

enum class MusicGame { Duel, Blind, Recap }

private val bg = Color(0xFF0B0B0F)
private val card = Color(0xFF1C1C21)

/** Titres utilisables dans les jeux. */
private fun playableSongs(): List<Song> = MusicRepository.songs.filter { it.duration > 15_000 }

// MARK: Classement « Duel » (système Elo, départ à 1500)

private object DuelStore {
    private const val KEY = "duel_store_v1"
    private val ratings = HashMap<Long, Double>()
    private val seen = HashMap<Long, Int>()
    private var lastPair: Set<Long> = emptySet()
    var total by mutableIntStateOf(0)
        private set
    var version by mutableIntStateOf(0)
        private set
    private var loaded = false

    fun load() {
        if (loaded) return
        loaded = true
        runCatching {
            val raw = Settings.prefs.getString(KEY, null) ?: return
            val root = JSONObject(raw)
            root.optJSONObject("r")?.let { o -> o.keys().forEach { ratings[it.toLong()] = o.getDouble(it) } }
            root.optJSONObject("s")?.let { o -> o.keys().forEach { seen[it.toLong()] = o.getInt(it) } }
            total = root.optInt("t", 0)
        }
    }

    fun rating(id: Long): Double = ratings[id] ?: 1500.0

    fun record(winner: Song, loser: Song) {
        val a = rating(winner.id)
        val b = rating(loser.id)
        val expected = 1.0 / (1.0 + 10.0.pow((b - a) / 400.0))
        ratings[winner.id] = a + 32.0 * (1 - expected)
        ratings[loser.id] = b - 32.0 * (1 - expected)
        seen[winner.id] = (seen[winner.id] ?: 0) + 1
        seen[loser.id] = (seen[loser.id] ?: 0) + 1
        total++
        version++
        save()
    }

    fun reset() {
        ratings.clear()
        seen.clear()
        total = 0
        version++
        save()
    }

    fun ranking(songs: List<Song>): List<Song> =
        songs.filter { (seen[it.id] ?: 0) > 0 }.sortedByDescending { rating(it.id) }

    /** Un nouveau duel : on départage en priorité les titres les moins vus, contre un titre de note proche. */
    fun nextPair(songs: List<Song>): List<Song> {
        if (songs.size < 2) return emptyList()
        repeat(6) {
            val first = songs.sortedBy { seen[it.id] ?: 0 }.take(12).random()
            val second = songs.filter { it.id != first.id }.shuffled().take(10)
                .minByOrNull { abs(rating(it.id) - rating(first.id)) } ?: return emptyList()
            val ids = setOf(first.id, second.id)
            if (ids == lastPair && songs.size > 3) return@repeat
            lastPair = ids
            return listOf(first, second).shuffled()
        }
        return songs.shuffled().take(2)
    }

    private fun save() {
        val root = JSONObject()
        root.put("r", JSONObject().also { o -> ratings.forEach { (k, v) -> o.put(k.toString(), v) } })
        root.put("s", JSONObject().also { o -> seen.forEach { (k, v) -> o.put(k.toString(), v) } })
        root.put("t", total)
        Settings.prefs.edit().putString(KEY, root.toString()).apply()
    }
}

// MARK: Extrait sonore, à part du lecteur principal

private class SnippetPlayer(private val context: Context) {
    var playingId by mutableStateOf<Long?>(null)
        private set
    private var player: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())

    fun play(song: Song, seconds: Int, fraction: Float? = null) {
        stop()
        val mp = MediaPlayer()
        try {
            mp.setDataSource(context, song.uri)
            mp.prepare()
            val length = mp.duration
            val wanted = (length * (fraction ?: if (length > 40_000) 0.3f else 0f)).toInt()
            mp.seekTo(wanted.coerceIn(0, max(0, length - seconds * 1000 - 500)))
            mp.start()
            player = mp
            playingId = song.id
            handler.postDelayed({ stop() }, seconds * 1000L)
        } catch (e: Exception) {
            runCatching { mp.release() }
            playingId = null
        }
    }

    fun stop() {
        handler.removeCallbacksAndMessages(null)
        runCatching { player?.stop() }
        runCatching { player?.release() }
        player = null
        playingId = null
    }
}

/** Met le lecteur principal en pause pendant un jeu, puis le relance à la fermeture s'il jouait. */
@Composable
private fun PauseMainPlayer() {
    DisposableEffect(Unit) {
        val was = PlayerConnection.isPlaying
        if (was) PlayerConnection.toggle()
        onDispose { if (was && !PlayerConnection.isPlaying) PlayerConnection.toggle() }
    }
}

// MARK: Entrée dans l'onglet Découvrir

@Composable
fun GamesRow(onOpen: (MusicGame) -> Unit) {
    Column {
        SectionTitle(stringResource(R.string.g_games_title), Modifier.padding(top = 10.dp))
        androidx.compose.foundation.lazy.LazyRow(
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item { GameTile(R.string.g_duel, R.string.g_duel_sub, Icons.Rounded.Bolt, listOf(Color(0xFFFF8C1A), Color(0xFFF2334D))) { onOpen(MusicGame.Duel) } }
            item { GameTile(R.string.g_blind, R.string.g_blind_sub, Icons.Rounded.Hearing, listOf(Color(0xFF3399FF), Color(0xFF8040F2))) { onOpen(MusicGame.Blind) } }
            item { GameTile(R.string.g_recap, R.string.g_recap_sub, Icons.Rounded.Share, listOf(Color(0xFFFA4773), Color(0xFF7333F2))) { onOpen(MusicGame.Recap) } }
        }
    }
}

@Composable
private fun GameTile(title: Int, subtitle: Int, icon: androidx.compose.ui.graphics.vector.ImageVector, colors: List<Color>, onClick: () -> Unit) {
    Column(
        Modifier.width(190.dp).height(128.dp).clip(RoundedCornerShape(20.dp)).background(Brush.linearGradient(colors))
            .clickable(onClick = onClick).padding(14.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Icon(icon, null, tint = Color.White, modifier = Modifier.size(26.dp))
        Column {
            Text(stringResource(title), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 17.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(stringResource(subtitle), color = Color.White.copy(alpha = 0.9f), fontSize = 12.sp, maxLines = 3, overflow = TextOverflow.Ellipsis)
        }
    }
}

/** Affiche le jeu choisi par-dessus l'onglet. */
@Composable
fun GameHost(game: MusicGame?, onClose: () -> Unit) {
    if (game == null) return
    BackHandler(onBack = onClose)
    Box(Modifier.fillMaxSize().background(bg).pointerInput(Unit) { detectTapGestures { } }) {
        PauseMainPlayer()
        when (game) {
            MusicGame.Duel -> DuelScreen(onClose)
            MusicGame.Blind -> BlindScreen(onClose)
            MusicGame.Recap -> RecapScreen(onClose)
        }
    }
}

@Composable
private fun GameHeader(title: String, onClose: () -> Unit, trailing: @Composable () -> Unit = {}) {
    Row(Modifier.fillMaxWidth().statusBarsPadding().padding(4.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onClose) { Icon(Icons.Rounded.Close, null, tint = Color.White) }
        Text(title, color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
        trailing()
    }
}

// MARK: Duel

@Composable
private fun DuelScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    val snippet = remember { SnippetPlayer(context) }
    val pool = remember(MusicRepository.songs) { playableSongs() }
    var pair by remember { mutableStateOf<List<Song>>(emptyList()) }
    var chosen by remember { mutableStateOf<Long?>(null) }
    var ranking by remember { mutableStateOf(false) }
    val handler = remember { Handler(Looper.getMainLooper()) }
    DisposableEffect(Unit) {
        onDispose {
            snippet.stop()
            handler.removeCallbacksAndMessages(null)
        }
    }
    LaunchedEffect(pool) {
        DuelStore.load()
        if (pair.isEmpty() && pool.size >= 2) pair = DuelStore.nextPair(pool)
    }

    Column(Modifier.fillMaxSize()) {
        GameHeader(stringResource(R.string.g_duel), onClose) {
            IconButton(onClick = { snippet.stop(); ranking = true }, enabled = DuelStore.total > 0) {
                Icon(Icons.Rounded.Leaderboard, null, tint = if (DuelStore.total > 0) Color.White else Color.Gray)
            }
        }
        if (pool.size < 2) {
            EmptyState(stringResource(R.string.g_not_enough), stringResource(R.string.g_not_enough_duel))
            return@Column
        }
        Column(Modifier.padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Text(stringResource(R.string.g_which), color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.g_duel_hint), color = Color.Gray, fontSize = 13.sp, textAlign = TextAlign.Center)
            pair.forEach { song ->
                val isChosen = chosen == song.id
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(if (isChosen) MaterialTheme.colorScheme.primary.copy(alpha = 0.35f) else card)
                        .clickable(enabled = chosen == null) {
                            val other = pair.firstOrNull { it.id != song.id } ?: return@clickable
                            chosen = song.id
                            snippet.stop()
                            DuelStore.record(song, other)
                            handler.postDelayed({
                                chosen = null
                                pair = DuelStore.nextPair(pool)
                            }, 500)
                        }
                        .padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Artwork(song, 84.dp, RoundedCornerShape(14.dp))
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text(song.title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text(if (song.hasArtist) song.artist else "", color = Color.Gray, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                    IconButton(onClick = { if (snippet.playingId == song.id) snippet.stop() else snippet.play(song, 10) }) {
                        Icon(
                            if (snippet.playingId == song.id) Icons.Rounded.Stop else Icons.Rounded.PlayArrow,
                            null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(34.dp),
                        )
                    }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedButton(onClick = { snippet.stop(); pair = DuelStore.nextPair(pool) }) { Text(stringResource(R.string.g_skip)) }
                Text(stringResource(R.string.g_duels_count, DuelStore.total), color = Color.Gray, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
    if (ranking) RankingScreen(pool) { ranking = false }
}

@Composable
private fun RankingScreen(pool: List<Song>, onClose: () -> Unit) {
    val ranked = remember(DuelStore.version) { DuelStore.ranking(pool) }
    var confirm by remember { mutableStateOf(false) }
    var created by remember { mutableStateOf(false) }
    val name = stringResource(R.string.g_playlist_name)
    BackHandler(onBack = onClose)
    Column(Modifier.fillMaxSize().background(bg).pointerInput(Unit) { detectTapGestures { } }.verticalScroll(rememberScrollState())) {
        GameHeader(stringResource(R.string.g_ranking), onClose)
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (ranked.isEmpty()) {
                Text(stringResource(R.string.g_ranking_empty), color = Color.Gray)
            } else {
                Button(onClick = { PlayerConnection.play(ranked.take(30)); onClose() }, modifier = Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.g_play_ranking))
                }
                OutlinedButton(
                    onClick = { MusicRepository.createPlaylist(name, ranked.take(20).map { it.id }); created = true },
                    enabled = !created, modifier = Modifier.fillMaxWidth(),
                ) { Text(stringResource(if (created) R.string.g_playlist_done else R.string.g_make_playlist)) }
                Text(stringResource(R.string.g_your_top), color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 6.dp))
                ranked.take(30).forEachIndexed { index, song ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("${index + 1}", color = if (index < 3) MaterialTheme.colorScheme.primary else Color.Gray, fontWeight = FontWeight.Bold, fontSize = 16.sp, modifier = Modifier.width(30.dp))
                        Artwork(song, 44.dp, RoundedCornerShape(8.dp))
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(song.title, color = Color.White, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(if (song.hasArtist) song.artist else "", color = Color.Gray, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                        Text("${DuelStore.rating(song.id).toInt()}", color = Color.Gray, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    }
                }
                TextButton(onClick = { confirm = true }) { Text(stringResource(R.string.g_reset), color = Color(0xFFFF453A)) }
            }
        }
    }
    if (confirm) {
        AlertDialog(
            onDismissRequest = { confirm = false },
            title = { Text(stringResource(R.string.g_reset_confirm)) },
            confirmButton = { TextButton(onClick = { DuelStore.reset(); confirm = false }) { Text(stringResource(R.string.g_reset_ok)) } },
            dismissButton = { TextButton(onClick = { confirm = false }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

// MARK: Blind test

private class Question(val song: Song, val options: List<Song>, val fraction: Float)

private fun makeQuestions(songs: List<Song>, count: Int): List<Question> {
    if (songs.size < 4) return emptyList()
    return songs.shuffled().take(count).map { song ->
        val title = song.title.lowercase()
        val wrong = songs.filter { it.id != song.id && it.title.lowercase() != title }.shuffled().take(3)
        Question(song, (wrong + song).shuffled(), 0.15f + kotlin.random.Random.nextFloat() * 0.45f)
    }
}

@Composable
private fun BlindScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    val snippet = remember { SnippetPlayer(context) }
    DisposableEffect(Unit) { onDispose { snippet.stop() } }
    val pool = remember(MusicRepository.songs) { playableSongs() }
    val levels = listOf(12, 8, 4)
    val names = listOf(R.string.g_easy, R.string.g_normal, R.string.g_hard)
    var phase by remember { mutableIntStateOf(0) } // 0 intro, 1 question, 2 fin
    var level by remember { mutableIntStateOf(1) }
    var questions by remember { mutableStateOf<List<Question>>(emptyList()) }
    var index by remember { mutableIntStateOf(0) }
    var answer by remember { mutableStateOf<Song?>(null) }
    var score by remember { mutableIntStateOf(0) }
    var streak by remember { mutableIntStateOf(0) }
    var best by remember { mutableIntStateOf(0) }
    var missed by remember { mutableStateOf<List<Song>>(emptyList()) }

    fun playCurrent(list: List<Question>, i: Int) {
        if (i in list.indices) snippet.play(list[i].song, levels[level], list[i].fraction)
    }
    fun start() {
        snippet.stop()
        val list = makeQuestions(pool, 10)
        if (list.isEmpty()) return
        questions = list; index = 0; score = 0; streak = 0; best = 0; missed = emptyList(); answer = null; phase = 1
        playCurrent(list, 0)
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        GameHeader(stringResource(R.string.g_blind), { snippet.stop(); onClose() })
        Column(Modifier.padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
            when (phase) {
                0 -> {
                    Icon(Icons.Rounded.Hearing, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(54.dp))
                    Text(stringResource(R.string.g_blind_title2), color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
                    Text(stringResource(R.string.g_blind_intro), color = Color.Gray, fontSize = 14.sp, textAlign = TextAlign.Center)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        levels.forEachIndexed { i, seconds ->
                            Text(
                                stringResource(R.string.g_level_fmt, stringResource(names[i]), seconds),
                                color = Color.White, fontSize = 13.sp,
                                modifier = Modifier.clip(RoundedCornerShape(20.dp))
                                    .background(if (i == level) MaterialTheme.colorScheme.primary else card)
                                    .clickable { level = i }.padding(horizontal = 12.dp, vertical = 8.dp),
                            )
                        }
                    }
                    if (pool.size < 4) Text(stringResource(R.string.g_need_four), color = Color(0xFFFF9F0A), fontSize = 13.sp)
                    Button(onClick = { start() }, enabled = pool.size >= 4, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.g_start)) }
                }
                1 -> {
                    val current = questions[min(index, questions.size - 1)]
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(R.string.g_question_n, index + 1, questions.size), color = Color.White, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                        Text("★ $score", color = Color(0xFFFFD60A), fontWeight = FontWeight.Bold)
                        if (streak > 1) Text("  🔥 $streak", color = Color(0xFFFF9F0A), fontWeight = FontWeight.Bold)
                    }
                    LinearProgressIndicator(progress = { index.toFloat() / questions.size }, modifier = Modifier.fillMaxWidth())
                    Column(Modifier.fillMaxWidth().height(200.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                        val given = answer
                        if (given != null) {
                            Artwork(current.song, 120.dp, RoundedCornerShape(18.dp))
                            Spacer(Modifier.height(8.dp))
                            Text(current.song.title, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 17.sp, maxLines = 2, textAlign = TextAlign.Center)
                            Text(if (given.id == current.song.id) stringResource(R.string.g_correct) else stringResource(R.string.g_wrong),
                                color = if (given.id == current.song.id) Color(0xFF34C759) else Color(0xFFFF453A), fontWeight = FontWeight.Bold)
                        } else {
                            Icon(Icons.Rounded.Hearing, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(64.dp))
                            Spacer(Modifier.height(8.dp))
                            OutlinedButton(onClick = { playCurrent(questions, index) }) { Text(stringResource(R.string.g_replay)) }
                        }
                    }
                    current.options.forEach { option ->
                        Row(
                            Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(card)
                                .clickable(enabled = answer == null) {
                                    answer = option
                                    snippet.stop()
                                    if (option.id == current.song.id) {
                                        streak++
                                        best = max(best, streak)
                                        score += 100 * (level + 1) + min(streak, 5) * 10
                                    } else {
                                        streak = 0
                                        missed = missed + current.song
                                    }
                                }.padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(option.title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(if (option.hasArtist) option.artist else "", color = Color.Gray, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                            if (answer != null && option.id == current.song.id) Icon(Icons.Rounded.CheckCircle, null, tint = Color(0xFF34C759))
                            else if (answer != null && option.id == answer?.id) Icon(Icons.Rounded.Cancel, null, tint = Color(0xFFFF453A))
                        }
                    }
                    if (answer != null) {
                        Button(
                            onClick = {
                                answer = null
                                if (index + 1 >= questions.size) phase = 2 else { index++; playCurrent(questions, index) }
                            },
                            modifier = Modifier.fillMaxWidth(),
                        ) { Text(stringResource(if (index + 1 >= questions.size) R.string.g_see_result else R.string.g_next)) }
                    }
                }
                else -> {
                    val correct = questions.size - missed.size
                    val ratio = correct.toFloat() / max(1, questions.size)
                    Text("🏆", fontSize = 52.sp)
                    Text(stringResource(R.string.g_score_fmt, correct, questions.size), color = Color.White, fontSize = 34.sp, fontWeight = FontWeight.Bold)
                    Text(
                        stringResource(when { ratio >= 0.9f -> R.string.g_verdict_gold; ratio >= 0.6f -> R.string.g_verdict_good; ratio >= 0.3f -> R.string.g_verdict_ok; else -> R.string.g_verdict_low }),
                        color = Color.Gray, fontSize = 15.sp, textAlign = TextAlign.Center,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("$score", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold)
                            Text(stringResource(R.string.g_points), color = Color.Gray, fontSize = 12.sp)
                        }
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Text("$best", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold)
                            Text(stringResource(R.string.g_best_streak), color = Color.Gray, fontSize = 12.sp)
                        }
                    }
                    if (missed.isNotEmpty()) {
                        Text(stringResource(R.string.g_to_replay), color = Color.White, fontSize = 17.sp, fontWeight = FontWeight.Bold, modifier = Modifier.fillMaxWidth())
                        missed.forEach { song ->
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Artwork(song, 40.dp, RoundedCornerShape(8.dp))
                                Spacer(Modifier.width(10.dp))
                                Column {
                                    Text(song.title, color = Color.White, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(if (song.hasArtist) song.artist else "", color = Color.Gray, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                }
                            }
                        }
                    }
                    Button(onClick = { start() }, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.g_play_again)) }
                }
            }
        }
    }
}

// MARK: Récap à partager

private fun gameMinutes(minutes: Double): String {
    val total = minutes.toInt()
    return if (total >= 60) "${total / 60} h ${"%02d".format(total % 60)}" else "$total min"
}

@Composable
private fun RecapScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    var days by remember { mutableIntStateOf(7) }
    val minutes = MusicRepository.listeningMinutes(days).sumOf { it.second }
    val counts = MusicRepository.playCounts
    val plays = counts.values.sum()
    val streak = MusicRepository.listeningStreak
    val top = MusicRepository.mostPlayed.take(3)
    val topArtist = remember(counts) {
        val per = HashMap<String, Int>()
        counts.forEach { (id, n) -> MusicRepository.song(id)?.takeIf { it.hasArtist }?.let { per[it.artist] = (per[it.artist] ?: 0) + n } }
        per.maxByOrNull { it.value }?.key
    }
    val periodLabel = stringResource(if (days == 7) R.string.g_week else R.string.g_30d)
    val title = stringResource(R.string.g_recap_title)
    val listening = stringResource(R.string.g_of_listening)
    val shareText = buildString {
        append(title).append(" · ").append(periodLabel).append('\n')
        append(gameMinutes(minutes)).append(' ').append(listening).append(" · ").append(plays).append(' ').append(stringResource(R.string.plays)).append('\n')
        topArtist?.let { append(stringResource(R.string.g_top_artist)).append(" : ").append(it).append('\n') }
        top.forEachIndexed { i, s -> append(i + 1).append(". ").append(s.title).append(if (s.hasArtist) " — " + s.artist else "").append('\n') }
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        GameHeader(stringResource(R.string.g_recap), onClose)
        Column(Modifier.padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(7 to R.string.g_7d, 30 to R.string.g_30dshort).forEach { (value, label) ->
                    Text(
                        stringResource(label), color = Color.White, fontSize = 14.sp,
                        modifier = Modifier.clip(RoundedCornerShape(20.dp)).background(if (days == value) MaterialTheme.colorScheme.primary else card)
                            .clickable { days = value }.padding(horizontal = 16.dp, vertical = 8.dp),
                    )
                }
            }
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(28.dp))
                    .background(Brush.linearGradient(listOf(Color(0xFFFA4773), Color(0xFF7333F2)))).padding(24.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Row {
                    Text(title, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 17.sp, modifier = Modifier.weight(1f))
                    Text(periodLabel, color = Color.White.copy(alpha = 0.85f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }
                Column {
                    Text(gameMinutes(minutes), color = Color.White, fontSize = 54.sp, fontWeight = FontWeight.ExtraBold)
                    Text(listening, color = Color.White.copy(alpha = 0.85f), fontSize = 15.sp)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) {
                    Column {
                        Text("$plays", color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Bold)
                        Text(stringResource(R.string.plays), color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp)
                    }
                    Column {
                        Text("$streak", color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Bold)
                        Text(stringResource(R.string.streak_days), color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp)
                    }
                }
                topArtist?.let {
                    Column {
                        Text(stringResource(R.string.g_top_artist), color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp)
                        Text(it, color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
                if (top.isNotEmpty()) {
                    Text(stringResource(R.string.g_my_songs), color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp)
                    top.forEachIndexed { i, song ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.size(26.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.25f)), contentAlignment = Alignment.Center) {
                                Text("${i + 1}", color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 14.sp)
                            }
                            Spacer(Modifier.width(10.dp))
                            Column {
                                Text(song.title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(if (song.hasArtist) song.artist else "", color = Color.White.copy(alpha = 0.8f), fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    }
                }
            }
            Button(
                onClick = {
                    val send = Intent(Intent.ACTION_SEND).apply { type = "text/plain"; putExtra(Intent.EXTRA_TEXT, shareText) }
                    context.startActivity(Intent.createChooser(send, title))
                },
                modifier = Modifier.fillMaxWidth(),
            ) {
                Icon(Icons.Rounded.Share, null)
                Spacer(Modifier.width(8.dp))
                Text(stringResource(R.string.g_share))
            }
        }
    }
}
