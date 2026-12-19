package com.faxel.music.ui

import android.content.Context
import android.os.Build
import android.os.PowerManager

/**
 * Économie d'énergie des animations : jamais plus de 30 images par seconde, et moins quand le
 * téléphone chauffe ou est en mode Économie d'énergie. Le téléphone chauffe moins, la batterie dure plus.
 */
object Energy {
    private var power: PowerManager? = null

    /** Pause entre deux images d'animation (ms). */
    fun frameDelayMs(context: Context): Long {
        val pm = power ?: (context.applicationContext.getSystemService(Context.POWER_SERVICE) as? PowerManager)?.also { power = it }
        var ms = 33L
        if (pm?.isPowerSaveMode == true) ms = 83L
        if (pm != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ms = when {
                pm.currentThermalStatus >= PowerManager.THERMAL_STATUS_SEVERE -> 166L
                pm.currentThermalStatus >= PowerManager.THERMAL_STATUS_MODERATE -> maxOf(ms, 83L)
                pm.currentThermalStatus >= PowerManager.THERMAL_STATUS_LIGHT -> maxOf(ms, 50L)
                else -> ms
            }
        }
        return ms
    }
}
