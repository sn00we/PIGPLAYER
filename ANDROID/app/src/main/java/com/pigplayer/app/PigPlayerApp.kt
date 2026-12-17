package com.pigplayer.app

import android.app.Application
import androidx.media3.common.util.UnstableApi
import com.pigplayer.app.audio.PigAudioEngine
import com.pigplayer.app.data.FolderLibraryRepository
import com.pigplayer.app.data.WiFiTransferServer

@UnstableApi
class PigPlayerApp : Application() {
    lateinit var libraryRepository: FolderLibraryRepository
        private set
    lateinit var audioEngine: PigAudioEngine
        private set
    lateinit var wifiServer: WiFiTransferServer
        private set

    override fun onCreate() {
        super.onCreate()
        libraryRepository = FolderLibraryRepository(this)
        audioEngine = PigAudioEngine(this, libraryRepository)
        wifiServer = WiFiTransferServer(this) {
            libraryRepository.refreshFolders()
        }
        libraryRepository.loadCachedAndRefresh { folders ->
            audioEngine.restoreLastSessionIfNeeded(folders)
        }
    }
}
