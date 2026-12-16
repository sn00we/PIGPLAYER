import SwiftUI

@main
struct PIGPLAYERApp: App {
    @StateObject private var libraryManager = FolderLibraryManager()
    @StateObject private var audioEngine = AudioEngineManager()
    @StateObject private var wifiServer = WiFiTransferServer()

    var body: some Scene {
        WindowGroup {
            MainPlayerView()
                .environmentObject(libraryManager)
                .environmentObject(audioEngine)
                .environmentObject(wifiServer)
                .preferredColorScheme(.dark)
                .onAppear {
                    audioEngine.configure(library: libraryManager)
                    libraryManager.onLibraryLoaded = { [weak audioEngine] loadedFolders in
                        audioEngine?.restoreLastSessionIfNeeded(from: loadedFolders)
                    }
                    libraryManager.restoreSavedFolderAndScan()
                    wifiServer.onFileReceived = { [weak libraryManager] in
                        libraryManager?.scanAllSources()
                    }
                }
                .onOpenURL { url in
                    // Allows opening MP3/audio files shared from Files, Safari, or WhatsApp directly in PIGPLAYER.
                    libraryManager.importSingleExternalFile(url: url) { importedTrack in
                        if let track = importedTrack {
                            audioEngine.play(track: track, inQueue: [track])
                        }
                    }
                }
        }
    }
}
