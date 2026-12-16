import AVFoundation
import Combine
import Foundation

/// Manages the user's selected iPhone music folder (via persistent security-scoped bookmarks),
/// discovers all nested album/CD folders and audio tracks, and indexes local Wi-Fi uploads.
final class FolderLibraryManager: ObservableObject {
    @Published var folders: [MusicFolder] = []
    @Published var rootFolderName: String?
    @Published var isScanning: Bool = false
    @Published var statusMessage: String?

    private var activeRootURL: URL?
    private let supportedExtensions: Set<String> = [
        "mp3", "m4a", "wav", "aac", "flac", "aif", "aiff", "caf", "alac"
    ]

    private let bookmarkKey = "pigplayer_root_folder_bookmark"
    private let scanQueue = DispatchQueue(label: "com.pigplayer.library.scan", qos: .userInitiated)

    deinit {
        releaseRootScope()
    }

    var totalTrackCount: Int {
        folders.reduce(0) { $0 + $1.trackCount }
    }

    /// Directory inside the app's Documents folder used for Wi-Fi transfers and shared files.
    static var localImportsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("PIGPLAYER_Recebidas", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    // MARK: - Bookmark Persistence
    func selectRootFolder(url: URL) {
        releaseRootScope()

        let didStart = url.startAccessingSecurityScopedResource()
        do {
            let bookmark = try url.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
            activeRootURL = url
            if !didStart {
                _ = url.startAccessingSecurityScopedResource()
            }
            DispatchQueue.main.async {
                self.rootFolderName = url.lastPathComponent
                self.statusMessage = nil
            }
            scanAllSources()
        } catch {
            if didStart {
                url.stopAccessingSecurityScopedResource()
            }
            DispatchQueue.main.async {
                self.statusMessage = "Não foi possível salvar acesso à pasta: \(error.localizedDescription)"
            }
        }
    }

    func restoreSavedFolderAndScan() {
        if let data = UserDefaults.standard.data(forKey: bookmarkKey) {
            var isStale = false
            do {
                let resolved = try URL(
                    resolvingBookmarkData: data,
                    options: [],
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )
                if resolved.startAccessingSecurityScopedResource() {
                    activeRootURL = resolved
                    DispatchQueue.main.async {
                        self.rootFolderName = resolved.lastPathComponent
                    }
                    if isStale {
                        if let fresh = try? resolved.bookmarkData(
                            options: .minimalBookmark,
                            includingResourceValuesForKeys: nil,
                            relativeTo: nil
                        ) {
                            UserDefaults.standard.set(fresh, forKey: bookmarkKey)
                        }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.statusMessage = "Selecione novamente sua pasta de músicas no iPhone."
                }
            }
        }
        scanAllSources()
    }

    func clearSavedFolder() {
        releaseRootScope()
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        DispatchQueue.main.async {
            self.rootFolderName = nil
        }
        scanAllSources()
    }

    private func releaseRootScope() {
        if let url = activeRootURL {
            url.stopAccessingSecurityScopedResource()
            activeRootURL = nil
        }
    }

    // MARK: - Recursive Folder & Track Scanning
    func scanAllSources() {
        DispatchQueue.main.async {
            self.isScanning = true
        }

        let externalRoot = activeRootURL
        let localRoot = Self.localImportsDirectory

        scanQueue.async { [weak self] in
            guard let self = self else { return }

            var discovered: [MusicFolder] = []

            if let root = externalRoot {
                let externalFolders = self.collectFolders(under: root, rootLabel: root.lastPathComponent)
                discovered.append(contentsOf: externalFolders)
            }

            let localFolders = self.collectFolders(under: localRoot, rootLabel: "Recebidas (Wi-Fi / Compartilhadas)")
            discovered.append(contentsOf: localFolders)

            discovered.sort {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }

            DispatchQueue.main.async {
                self.folders = discovered
                self.isScanning = false
            }
        }
    }

    private func collectFolders(under rootURL: URL, rootLabel: String) -> [MusicFolder] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: rootURL.path) else { return [] }

        var folderMap: [URL: [URL]] = [:]

        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isHiddenKey]
        if let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) {
            for case let fileURL as URL in enumerator {
                let values = try? fileURL.resourceValues(forKeys: Set(keys))
                guard values?.isRegularFile == true else { continue }

                let ext = fileURL.pathExtension.lowercased()
                guard supportedExtensions.contains(ext) else { continue }

                let parentDir = fileURL.deletingLastPathComponent()
                folderMap[parentDir, default: []].append(fileURL)
            }
        }

        var result: [MusicFolder] = []
        let rootStandardPath = rootURL.standardizedFileURL.path

        for (dirURL, fileURLs) in folderMap {
            let sortedFiles = fileURLs.sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }

            let isRootDir = dirURL.standardizedFileURL.path == rootStandardPath
            let folderDisplayName = isRootDir ? rootLabel : dirURL.lastPathComponent
            let relPath = isRootDir
                ? rootLabel
                : dirURL.standardizedFileURL.path.replacingOccurrences(of: rootStandardPath + "/", with: "")

            let tracks = sortedFiles.map { url in
                self.buildTrack(from: url, folderName: folderDisplayName)
            }

            if !tracks.isEmpty {
                result.append(
                    MusicFolder(
                        id: dirURL.standardizedFileURL.path,
                        name: folderDisplayName,
                        relativePath: relPath,
                        url: dirURL,
                        tracks: tracks
                    )
                )
            }
        }

        return result
    }

    private func buildTrack(from url: URL, folderName: String) -> Track {
        let asset = AVURLAsset(url: url)
        let metadata = asset.commonMetadata

        var title = Self.extractString(from: metadata, key: .commonKeyTitle)
        let artist = Self.extractString(from: metadata, key: .commonKeyArtist)
        let album = Self.extractString(from: metadata, key: .commonKeyAlbumName)
        let artworkData = metadata
            .first(where: { $0.commonKey == .commonKeyArtwork })?
            .dataValue

        if title.isEmpty {
            title = url.deletingPathExtension().lastPathComponent
        }

        let cmDuration = asset.duration
        let seconds = CMTimeGetSeconds(cmDuration)
        let validDuration = (seconds.isFinite && seconds > 0) ? seconds : 0

        return Track(
            id: url.standardizedFileURL.path,
            url: url,
            title: title,
            artist: artist,
            album: album,
            folderName: folderName,
            duration: validDuration,
            artworkData: artworkData
        )
    }

    private static func extractString(from items: [AVMetadataItem], key: AVMetadataKey) -> String {
        guard let item = items.first(where: { $0.commonKey == key }),
              let raw = item.stringValue else {
            return ""
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Single File Import ("Open In PIGPLAYER")
    func importSingleExternalFile(url: URL, completion: @escaping (Track?) -> Void) {
        scanQueue.async { [weak self] in
            guard let self = self else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }

            let destination = Self.localImportsDirectory.appendingPathComponent(url.lastPathComponent)
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: url, to: destination)
                let track = self.buildTrack(from: destination, folderName: "Recebidas (Wi-Fi / Compartilhadas)")
                self.scanAllSources()
                DispatchQueue.main.async {
                    completion(track)
                }
            } catch {
                DispatchQueue.main.async {
                    self.statusMessage = "Erro ao importar arquivo: \(error.localizedDescription)"
                    completion(nil)
                }
            }
        }
    }
}
