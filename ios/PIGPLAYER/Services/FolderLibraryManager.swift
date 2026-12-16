import AVFoundation
import Combine
import Foundation

/// Lightweight Codable mirror for instant cold-start library loading from disk cache.
private struct CachedTrack: Codable {
    let id: String
    let path: String
    let title: String
    let artist: String
    let album: String
    let folderName: String
    let duration: TimeInterval
}

private struct CachedFolder: Codable {
    let id: String
    let name: String
    let relativePath: String
    let path: String
    let tracks: [CachedTrack]
}

/// Manages the user's selected iPhone music folder with:
/// - Instant JSON disk cache on app launch (< 0.05s)
/// - Ultra-fast filename-first directory scanning (no slow AVURLAsset during scan)
/// - On-demand lazy ID3/artwork loading when a track plays
/// - Persistent Favorites across all folders
final class FolderLibraryManager: ObservableObject {
    @Published var folders: [MusicFolder] = []
    @Published var rootFolderName: String?
    @Published var isScanning: Bool = false
    @Published var statusMessage: String?
    @Published var favoriteTrackIDs: Set<String> = []

    /// Notifies AudioEngineManager once folders are loaded so the last session can be restored.
    var onLibraryLoaded: (([MusicFolder]) -> Void)?

    private var activeRootURL: URL?
    private let supportedExtensions: Set<String> = [
        "mp3", "m4a", "wav", "aac", "flac", "aif", "aiff", "caf", "alac"
    ]

    private let bookmarkKey = "pigplayer_root_folder_bookmark"
    private let favoritesKey = "pigplayer_favorite_track_ids"
    private let scanQueue = DispatchQueue(label: "com.pigplayer.library.scan", qos: .userInitiated)
    private let metadataQueue = DispatchQueue(label: "com.pigplayer.library.metadata", qos: .utility)
    private var artworkCache: [String: Data] = [:]

    init() {
        loadFavorites()
        loadCacheInstantly()
    }

    deinit {
        releaseRootScope()
    }

    var totalTrackCount: Int {
        folders.reduce(0) { $0 + $1.trackCount }
    }

    /// All favorited tracks gathered from every indexed folder.
    var favoriteTracks: [Track] {
        guard !favoriteTrackIDs.isEmpty else { return [] }
        var seen = Set<String>()
        var result: [Track] = []
        for folder in folders {
            for track in folder.tracks where favoriteTrackIDs.contains(track.id) {
                if seen.insert(track.id).inserted {
                    result.append(track)
                }
            }
        }
        return result
    }

    var favoritesFolder: MusicFolder? {
        let favs = favoriteTracks
        guard !favs.isEmpty else { return nil }
        return MusicFolder(
            id: "__favorites__",
            name: "Favoritas",
            relativePath: "Favoritas",
            url: Self.localImportsDirectory,
            tracks: favs
        )
    }

    static var localImportsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("PIGPLAYER_Recebidas", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static var cacheFileURL: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("PIGPLAYER_LibraryCache_v2.json")
    }

    // MARK: - Favorites
    func isFavorite(_ track: Track?) -> Bool {
        guard let id = track?.id else { return false }
        return favoriteTrackIDs.contains(id)
    }

    func toggleFavorite(_ track: Track) {
        if favoriteTrackIDs.contains(track.id) {
            favoriteTrackIDs.remove(track.id)
        } else {
            favoriteTrackIDs.insert(track.id)
        }
        UserDefaults.standard.set(Array(favoriteTrackIDs), forKey: favoritesKey)
    }

    private func loadFavorites() {
        if let saved = UserDefaults.standard.array(forKey: favoritesKey) as? [String] {
            favoriteTrackIDs = Set(saved)
        }
    }

    // MARK: - Disk Cache (Instant Startup)
    private func loadCacheInstantly() {
        guard let data = try? Data(contentsOf: Self.cacheFileURL),
              let cachedFolders = try? JSONDecoder().decode([CachedFolder].self, from: data) else {
            return
        }

        let hydrated: [MusicFolder] = cachedFolders.map { cf in
            let tracks = cf.tracks.map { ct in
                Track(
                    id: ct.id,
                    url: URL(fileURLWithPath: ct.path),
                    title: ct.title,
                    artist: ct.artist,
                    album: ct.album,
                    folderName: ct.folderName,
                    duration: ct.duration,
                    artworkData: nil
                )
            }
            return MusicFolder(
                id: cf.id,
                name: cf.name,
                relativePath: cf.relativePath,
                url: URL(fileURLWithPath: cf.path),
                tracks: tracks
            )
        }

        if !hydrated.isEmpty {
            self.folders = hydrated
        }
    }

    private func saveCache(_ folders: [MusicFolder]) {
        let payload: [CachedFolder] = folders.map { f in
            CachedFolder(
                id: f.id,
                name: f.name,
                relativePath: f.relativePath,
                path: f.url.path,
                tracks: f.tracks.map { t in
                    CachedTrack(
                        id: t.id,
                        path: t.url.path,
                        title: t.title,
                        artist: t.artist,
                        album: t.album,
                        folderName: t.folderName,
                        duration: t.duration
                    )
                }
            )
        }
        if let encoded = try? JSONEncoder().encode(payload) {
            try? encoded.write(to: Self.cacheFileURL, options: .atomic)
        }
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

        // Notify listeners immediately if cache already populated folders.
        if !folders.isEmpty {
            onLibraryLoaded?(folders)
        }
        scanAllSources()
    }

    func clearSavedFolder() {
        releaseRootScope()
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        try? FileManager.default.removeItem(at: Self.cacheFileURL)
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

    // MARK: - Ultra-Fast Recursive Folder Scan (Filename-First)
    func scanAllSources(completion: (() -> Void)? = nil) {
        let shouldShowSpinner = folders.isEmpty
        DispatchQueue.main.async {
            if shouldShowSpinner {
                self.isScanning = true
            }
        }

        let externalRoot = activeRootURL
        let localRoot = Self.localImportsDirectory

        // Snapshot existing tracks to reuse any cached durations/metadata instantly.
        var existingByID: [String: Track] = [:]
        for folder in folders {
            for t in folder.tracks {
                existingByID[t.id] = t
            }
        }

        scanQueue.async { [weak self] in
            guard let self = self else { return }

            var discovered: [MusicFolder] = []

            if let root = externalRoot {
                let externalFolders = self.collectFoldersFast(
                    under: root,
                    rootLabel: root.lastPathComponent,
                    existingByID: existingByID
                )
                discovered.append(contentsOf: externalFolders)
            }

            let localFolders = self.collectFoldersFast(
                under: localRoot,
                rootLabel: "Recebidas (Wi-Fi / Compartilhadas)",
                existingByID: existingByID
            )
            discovered.append(contentsOf: localFolders)

            discovered.sort {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }

            self.saveCache(discovered)

            DispatchQueue.main.async {
                self.folders = discovered
                self.isScanning = false
                self.onLibraryLoaded?(discovered)
                completion?()
            }
        }
    }

    /// Async wrapper for SwiftUI `.refreshable` pull-to-refresh.
    func refreshAsync() async {
        await withCheckedContinuation { continuation in
            scanAllSources {
                continuation.resume()
            }
        }
    }

    /// Scans thousands of files in milliseconds without opening AVURLAsset per file.
    private func collectFoldersFast(
        under rootURL: URL,
        rootLabel: String,
        existingByID: [String: Track]
    ) -> [MusicFolder] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: rootURL.path) else { return [] }

        var folderMap: [URL: [URL]] = [:]
        let keys: [URLResourceKey] = [.isRegularFileKey, .isHiddenKey]

        if let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) {
            for case let fileURL as URL in enumerator {
                let ext = fileURL.pathExtension.lowercased()
                guard supportedExtensions.contains(ext) else { continue }

                let values = try? fileURL.resourceValues(forKeys: Set(keys))
                guard values?.isRegularFile == true else { continue }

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

            let tracks = sortedFiles.map { url -> Track in
                let trackID = url.standardizedFileURL.path
                if let cached = existingByID[trackID] {
                    return cached
                }
                return Self.buildFastTrack(from: url, folderName: folderDisplayName)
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

    /// Parses filename cleanly ("01 - Artist - Title.mp3" or "Title.mp3") in microseconds.
    private static func buildFastTrack(from url: URL, folderName: String) -> Track {
        let rawName = url.deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var artist = ""
        var title = rawName

        let parts = rawName.components(separatedBy: " - ")
        if parts.count >= 2 {
            let first = parts[0].trimmingCharacters(in: .whitespaces)
            // Skip purely numeric track prefixes like "01 - Track Name"
            if Int(first) != nil {
                if parts.count >= 3 {
                    artist = parts[1].trimmingCharacters(in: .whitespaces)
                    title = parts.dropFirst(2).joined(separator: " - ").trimmingCharacters(in: .whitespaces)
                } else {
                    title = parts[1].trimmingCharacters(in: .whitespaces)
                }
            } else {
                artist = first
                title = parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces)
            }
        }

        return Track(
            id: url.standardizedFileURL.path,
            url: url,
            title: title.isEmpty ? rawName : title,
            artist: artist,
            album: folderName,
            folderName: folderName,
            duration: 0,
            artworkData: nil
        )
    }

    // MARK: - On-Demand Lazy ID3 / Artwork Loading
    func loadRichMetadata(for track: Track, completion: @escaping (Track) -> Void) {
        if let cachedArt = artworkCache[track.id], track.artworkData != nil {
            let enriched = Track(
                id: track.id,
                url: track.url,
                title: track.title,
                artist: track.artist,
                album: track.album,
                folderName: track.folderName,
                duration: track.duration,
                artworkData: cachedArt
            )
            DispatchQueue.main.async { completion(enriched) }
            return
        }

        metadataQueue.async { [weak self] in
            guard let self = self else { return }
            let accessed = track.url.startAccessingSecurityScopedResource()
            defer {
                if accessed { track.url.stopAccessingSecurityScopedResource() }
            }

            let asset = AVURLAsset(url: track.url)
            let metadata = asset.commonMetadata

            let tagTitle = Self.extractString(from: metadata, key: .commonKeyTitle)
            let tagArtist = Self.extractString(from: metadata, key: .commonKeyArtist)
            let tagAlbum = Self.extractString(from: metadata, key: .commonKeyAlbumName)
            let artData = metadata.first(where: { $0.commonKey == .commonKeyArtwork })?.dataValue

            let sec = CMTimeGetSeconds(asset.duration)
            let duration = (sec.isFinite && sec > 0) ? sec : track.duration

            let enriched = Track(
                id: track.id,
                url: track.url,
                title: tagTitle.isEmpty ? track.title : tagTitle,
                artist: tagArtist.isEmpty ? track.artist : tagArtist,
                album: tagAlbum.isEmpty ? track.album : tagAlbum,
                folderName: track.folderName,
                duration: duration,
                artworkData: artData
            )

            DispatchQueue.main.async {
                if let art = artData {
                    if self.artworkCache.count > 40 {
                        self.artworkCache.removeAll()
                    }
                    self.artworkCache[track.id] = art
                }
                completion(enriched)
            }
        }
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
                let track = Self.buildFastTrack(from: destination, folderName: "Recebidas (Wi-Fi / Compartilhadas)")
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
