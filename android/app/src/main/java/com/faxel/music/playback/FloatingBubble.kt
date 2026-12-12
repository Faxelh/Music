package com.faxel.music.playback

import android.annotation.SuppressLint
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings as AndroidSettings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import com.faxel.music.MainActivity
import com.faxel.music.data.Settings
import kotlin.math.abs

/**
 * Bulle flottante de Music, au-dessus des autres apps quand on quitte Music pendant la lecture.
 * Toucher : lecture / pause. Toucher deux fois : rouvrir Music. Glisser : déplacer.
 * Glisser jusqu'à la croix en bas de l'écran : fermer la bulle.
 */
class FloatingBubble : Service() {

    companion object {
        /** Vrai si Android autorise Music à s'afficher par-dessus les autres apps. */
        fun allowed(context: Context): Boolean =
            Build.VERSION.SDK_INT < 23 || AndroidSettings.canDrawOverlays(context)

        /** Ouvre l'écran d'Android où l'on donne cette autorisation. */
        fun askPermission(context: Context) {
            val intent = Intent(AndroidSettings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:" + context.packageName))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            runCatching { context.startActivity(intent) }
        }

        fun show(context: Context) {
            if (!Settings.floatingBubble.value || !allowed(context)) return
            runCatching { context.startService(Intent(context, FloatingBubble::class.java)) }
        }

        fun hide(context: Context) {
            runCatching { context.stopService(Intent(context, FloatingBubble::class.java)) }
        }
    }

    private lateinit var windows: WindowManager
    private var bubble: FrameLayout? = null
    private var icon: ImageView? = null
    private var trash: TextView? = null
    private val handler = Handler(Looper.getMainLooper())
    private var lastTap = 0L

    private val refresh = object : Runnable {
        override fun run() {
            updateIcon()
            handler.postDelayed(this, 1000)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private val overlayType: Int
        @Suppress("DEPRECATION")
        get() = if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else WindowManager.LayoutParams.TYPE_PHONE

    @SuppressLint("ClickableViewAccessibility")
    override fun onCreate() {
        super.onCreate()
        windows = getSystemService(WINDOW_SERVICE) as WindowManager
        val density = resources.displayMetrics.density
        val size = (64 * density).toInt()

        val round = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            colors = intArrayOf(Color.parseColor("#E8456B"), Color.parseColor("#F08A4B"))
            setStroke((2 * density).toInt(), Color.WHITE)
        }
        val image = ImageView(this).apply {
            setColorFilter(Color.WHITE)
            val pad = (18 * density).toInt()
            setPadding(pad, pad, pad, pad)
        }
        val frame = FrameLayout(this).apply {
            background = round
            elevation = 8 * density
            addView(image, FrameLayout.LayoutParams(size, size))
        }
        val params = WindowManager.LayoutParams(
            size, size, overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = resources.displayMetrics.widthPixels - size - (12 * density).toInt()
            y = (resources.displayMetrics.heightPixels * 0.35f).toInt()
        }

        // Zone de fermeture : une croix qui apparaît en bas pendant le glissement.
        val close = TextView(this).apply {
            text = "✕"
            textSize = 22f
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(Color.parseColor("#CC222222")) }
            visibility = View.GONE
        }
        val closeSize = (60 * density).toInt()
        val closeParams = WindowManager.LayoutParams(
            closeSize, closeSize, overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = (48 * density).toInt()
        }

        var startX = 0; var startY = 0; var touchX = 0f; var touchY = 0f; var moved = false
        frame.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    startX = params.x; startY = params.y; touchX = event.rawX; touchY = event.rawY; moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - touchX
                    val dy = event.rawY - touchY
                    if (abs(dx) > 10 || abs(dy) > 10) {
                        if (!moved) close.visibility = View.VISIBLE
                        moved = true
                    }
                    params.x = startX + dx.toInt()
                    params.y = startY + dy.toInt()
                    runCatching { windows.updateViewLayout(frame, params) }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    close.visibility = View.GONE
                    if (moved) {
                        // Lâchée près de la croix : la bulle se ferme.
                        val bottom = resources.displayMetrics.heightPixels
                        if (params.y > bottom - closeSize * 3 &&
                            abs(params.x + size / 2 - resources.displayMetrics.widthPixels / 2) < closeSize * 1.5) {
                            stopSelf()
                        }
                    } else {
                        val now = System.currentTimeMillis()
                        if (now - lastTap < 350) {
                            openApp()
                        } else {
                            PlayerConnection.toggle()
                            handler.postDelayed({ updateIcon() }, 250)
                        }
                        lastTap = now
                    }
                    true
                }
                else -> false
            }
        }

        runCatching {
            windows.addView(close, closeParams)
            windows.addView(frame, params)
        }
        bubble = frame
        icon = image
        trash = close
        handler.post(refresh)
    }

    private fun updateIcon() {
        icon?.setImageResource(
            if (PlayerConnection.isPlaying) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
        )
    }

    private fun openApp() {
        val intent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        runCatching { startActivity(intent) }
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(refresh)
        runCatching { bubble?.let { windows.removeView(it) } }
        runCatching { trash?.let { windows.removeView(it) } }
        bubble = null
        trash = null
        super.onDestroy()
    }
}
