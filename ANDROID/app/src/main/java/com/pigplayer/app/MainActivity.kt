package com.pigplayer.app

import android.Manifest
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import androidx.media3.common.util.UnstableApi
import com.pigplayer.app.ui.MainPlayerScreen
import com.pigplayer.app.ui.theme.PigColors

@UnstableApi
class MainActivity : ComponentActivity() {

    private val app by lazy { application as PigPlayerApp }

    private val folderPickerLauncher = registerForActivityResult(
        ActivityResultContracts.OpenDocumentTree()
    ) { uri ->
        if (uri != null) {
            app.libraryRepository.setSelectedTreeUri(uri)
            app.audioEngine.showToast("Pasta selecionada! Atualizando músicas...")
        }
    }

    private val permissionsLauncher = registerForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) {
        app.libraryRepository.refreshFolders { folders ->
            app.audioEngine.restoreLastSessionIfNeeded(folders)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()

        // Request notification + audio read permissions once on first launch for instant Sua Música / Download discovery
        requestInitialPermissionsIfNeeded()

        setContent {
            val uiState by app.audioEngine.uiState.collectAsState()

            LaunchedEffect(uiState.keepScreenAwake) {
                if (uiState.keepScreenAwake) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
            }

            val darkScheme = darkColorScheme(
                primary = uiState.colorTheme.primary,
                secondary = uiState.colorTheme.secondary,
                background = PigColors.Background,
                surface = PigColors.CardTop,
                onPrimary = Color.Black,
                onSecondary = Color.Black,
                onBackground = Color.White,
                onSurface = Color.White
            )

            MaterialTheme(colorScheme = darkScheme) {
                MainPlayerScreen(
                    engine = app.audioEngine,
                    library = app.libraryRepository,
                    wifiServer = app.wifiServer,
                    onPickFolder = { folderPickerLauncher.launch(null) },
                    onRequestAutoScan = { requestAudioPermissionAndScan() }
                )
            }
        }
    }

    private fun requestInitialPermissionsIfNeeded() {
        val perms = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            perms.add(Manifest.permission.POST_NOTIFICATIONS)
            if (!app.libraryRepository.hasAudioReadPermission()) {
                perms.add(Manifest.permission.READ_MEDIA_AUDIO)
            }
        } else if (!app.libraryRepository.hasAudioReadPermission()) {
            perms.add(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        if (perms.isNotEmpty()) {
            permissionsLauncher.launch(perms.toTypedArray())
        }
    }

    private fun requestAudioPermissionAndScan() {
        val perm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        permissionsLauncher.launch(arrayOf(perm))
    }
}
