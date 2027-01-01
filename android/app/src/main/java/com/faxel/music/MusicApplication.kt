package com.faxel.music

import android.app.Application
import com.faxel.music.data.LyricsStore
import com.faxel.music.data.AudioAnalysis
import com.faxel.music.data.MusicRepository
import com.faxel.music.data.Settings
import com.faxel.music.playback.AudioFx

class MusicApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        com.faxel.music.data.StartGuard.install(this)
        Settings.init(this)
        MusicRepository.init(this)
        AudioAnalysis.init(this)
        LyricsStore.init(this)
        AudioFx.init(this)
    }
}
