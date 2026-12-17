package com.pigplayer.app.data

import android.Manifest
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import androidx.core.content.ContextCompat
import com.pigplayer.app.model.FolderSortMode
import com.pigplayer.app.model.MusicFolder
import com.pigplayer.app.model.Track
import com.pigplayer.app.model.UserPlaylist
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

class FolderLibraryRepository(private val context: Context) {

    private val prefs = context.getSharedPreferences("pigplayer_library", Context.MODE_PRIVATE)
    private val cacheFile = File(context.filesDir, "pig_library_cache.json")
    val wifiUploadDir: File = File(context.filesDir, "WiFiUploads").apply { mkdirs() }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val _folders = MutableStateFlow<List<MusicFolder>>(emptyList())
    val folders: StateFlow<List<MusicFolder>> = _folders.asStateFlow()

    private val _sortMode = MutableStateFlow(
        FolderSortMode.fromKey(prefs.getString(KEY_SORT_MODE, FolderSortMode.RECENT_FIRST.key))
    )
    val sortMode: StateFlow<FolderSortMode> = _sortMode.asStateFlow()

    private val _favoriteIds = MutableStateFlow<Set<String>>(loadFavoriteIds())
    val favoriteIds: StateFlow<Set<String>> = _favoriteIds.asStateFlow()

    private val _playlists = MutableStateFlow<List<UserPlaylist>>(loadPlaylists())
    val playlists: StateFlow<List<UserPlaylist>> = _playlists.asStateFlow()

    private val _isScanning = MutableStateFlow(false)
    val isScanning: StateFlow<Boolean> = _isScanning.asStateFlow()

    private val _selectedTreeUri = MutableStateFlow<String?>(prefs.getString(KEY_TREE_URI, null))
    val selectedTreeUri: StateFlow<String?> = _selectedTreeUri.asStateFlow()

    private val _statusMessage = MutableStateFlow<String?>(null)
    val statusMessage: StateFlow<String?> = _statusMessage.asStateFlow()

    companion object {
        private const val KEY_TREE_URI = "pig_saf_tree_uri"
        private const val KEY_SORT_MODE = "pig_folder_sort_mode"
        private const val KEY_FAVORITES = "pig_favorite_ids"
        private const val KEY_PLAYLISTS = "pig_user_playlists"

        private val AUDIO_EXTENSIONS = setOf(
            "mp3", "m4a", "aac", "wav", "flac", "ogg", "opus", "aiff", "aif", "wma"
        )
    }

    fun hasAudioReadPermission(): Boolean {
        val perm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return ContextCompat.checkSelfPermission(context, perm) == PackageManager.PERMISSION_GRANTED
    }

    fun loadCachedAndRefresh(onLoaded: ((List<MusicFolder>) -> Unit)? = null) {
        scope.launch {
            val cached = readCacheFile()
            if (cached.isNotEmpty()) {
                val sorted = sortFolders(cached, _sortMode.value)
                _folders.value = sorted
                withContext(Dispatchers.Main) { onLoaded?.invoke(sorted) }
            }
            refreshFoldersInternal(onLoaded)
        }
    }

    fun setSelectedTreeUri(uri: Uri) {
        try {
            context.contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (_: Exception) {
            // Some SAF providers grant implicit access
        }
        prefs.edit().putString(KEY_TREE_URI, uri.toString()).apply()
        _selectedTreeUri.value = uri.toString()
        refreshFolders()
    }

    fun clearSelectedTreeUri() {
        prefs.edit().remove(KEY_TREE_URI).apply()
        _selectedTreeUri.value = null
        refreshFolders()
    }

    fun refreshFolders(onLoaded: ((List<MusicFolder>) -> Unit)? = null) {
        scope.launch {
            refreshFoldersInternal(onLoaded)
        }
    }

    private suspend fun refreshFoldersInternal(onLoaded: ((List<MusicFolder>) -> Unit)?) {
        if (_isScanning.value) return
        _isScanning.value = true
        try {
            val collected = linkedMapOf<String, MutableList<Track>>()

            // 1. Scan user-picked SAF root folder (Sua Música, SD Card, Pendrive, etc.)
            val treeStr = _selectedTreeUri.value
            if (!treeStr.isNullOrBlank()) {
                try {
                    scanSafTree(Uri.parse(treeStr), collected)
                } catch (_: Exception) {
                    _statusMessage.value = "Selecione novamente a pasta para renovar a permissão."
                }
            }

            // 2. If MediaStore permission granted (and no SAF or in addition to SAF), ultra-fast MediaStore scan
            if (treeStr.isNullOrBlank() && hasAudioReadPermission()) {
                scanMediaStore(collected)
            }

            // 3. Always include local Wi-Fi Transfer uploads folder
            scanLocalWifiUploads(collected)

            val built = collected.entries
                .filter { it.value.isNotEmpty() }
                .map { (folderKey, trackList) ->
                    val sortedTracks = trackList.sortedWith(
                        compareBy<Track>(String.CASE_INSENSITIVE_ORDER) { it.title }
                    )
                    val first = sortedTracks.first()
                    val latestMod = sortedTracks.maxOfOrNull { it.modifiedAtMs } ?: 0L
                    MusicFolder(
                        id = folderKey,
                        name = first.folderName,
                        path = first.folderPath,
                        tracks = sortedTracks,
                        latestModifiedMs = latestMod
                    )
                }

            val sorted = sortFolders(built, _sortMode.value)
            _folders.value = sorted
            writeCacheFile(sorted)
            _statusMessage.value = null
            withContext(Dispatchers.Main) { onLoaded?.invoke(sorted) }
        } finally {
            _isScanning.value = false
        }
    }

    /** Ultra-fast DocumentsContract cursor traversal (5–10x faster than DocumentFile.listFiles). */
    private fun scanSafTree(treeUri: Uri, bucket: MutableMap<String, MutableList<Track>>) {
        val rootDocId = DocumentsContract.getTreeDocumentId(treeUri)
        val rootName = rootDocId.substringAfterLast('/').substringAfterLast(':').ifBlank { "Pasta Raiz" }

        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_LAST_MODIFIED
        )

        val queue = ArrayDeque<Pair<String, String>>()
        queue.add(rootDocId to rootName)

        while (queue.isNotEmpty()) {
            val (parentDocId, folderName) = queue.removeFirst()
            val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, parentDocId)
            context.contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
                val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
                val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
                val modIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED)

                while (cursor.moveToNext()) {
                    val docId = if (idIdx >= 0) cursor.getString(idIdx) else continue
                    val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: continue else continue
                    if (name.startsWith(".")) continue
                    val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) ?: "" else ""
                    val lastMod = if (modIdx >= 0) cursor.getLong(modIdx) else 0L

                    if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                        queue.add(docId to name)
                    } else {
                        val ext = name.substringAfterLast('.', "").lowercase()
                        if (ext in AUDIO_EXTENSIONS || mime.startsWith("audio/")) {
                            val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                            val (parsedArtist, parsedTitle) = parseFilename(name)
                            val track = Track(
                                id = docUri.toString(),
                                title = parsedTitle,
                                artist = parsedArtist.ifBlank { folderName },
                                album = folderName,
                                durationSec = 0.0,
                                uriString = docUri.toString(),
                                folderName = folderName,
                                folderPath = parentDocId,
                                fileExtension = ext.uppercase().ifBlank { "MP3" },
                                modifiedAtMs = lastMod
                            )
                            bucket.getOrPut(parentDocId) { mutableListOf() }.add(track)
                        }
                    }
                }
            }
        }
    }

    /** Instant Android MediaStore scan (reads Sua Música, Download, Music, Pendrive in milliseconds). */
    private fun scanMediaStore(bucket: MutableMap<String, MutableList<Track>>) {
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }

        val projection = buildList {
            add(MediaStore.Audio.Media._ID)
            add(MediaStore.Audio.Media.DISPLAY_NAME)
            add(MediaStore.Audio.Media.TITLE)
            add(MediaStore.Audio.Media.ARTIST)
            add(MediaStore.Audio.Media.ALBUM)
            add(MediaStore.Audio.Media.DURATION)
            add(MediaStore.Audio.Media.DATE_MODIFIED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                add(MediaStore.Audio.Media.RELATIVE_PATH)
            } else {
                @Suppress("DEPRECATION")
                add(MediaStore.Audio.Media.DATA)
            }
        }.toTypedArray()

        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0 OR ${MediaStore.Audio.Media.DURATION} >= 15000"

        context.contentResolver.query(collection, projection, selection, null, null)?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
            val titleCol = cursor.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val artistCol = cursor.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val albumCol = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val durCol = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION)
            val modCol = cursor.getColumnIndex(MediaStore.Audio.Media.DATE_MODIFIED)
            val pathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                cursor.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
            } else {
                @Suppress("DEPRECATION")
                cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
            }

            while (cursor.moveToNext()) {
                val id = cursor.getLong(idCol)
                val displayName = cursor.getString(nameCol) ?: continue
                val ext = displayName.substringAfterLast('.', "").lowercase()
                if (ext !in AUDIO_EXTENSIONS) continue

                val rawPath = if (pathCol >= 0) cursor.getString(pathCol) ?: "" else ""
                val folderPath = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    rawPath.trimEnd('/')
                } else {
                    File(rawPath).parent ?: "Músicas"
                }
                val folderName = folderPath.substringAfterLast('/').ifBlank { "Músicas" }
                // Skip system ringtones/notifications/WhatsApp voice notes
                val lowerPath = folderPath.lowercase()
                if ("whatsapp voice" in lowerPath || "ringtones" in lowerPath || "notifications" in lowerPath || "alarms" in lowerPath) {
                    continue
                }

                val contentUri = ContentUris.withAppendedId(collection, id)
                val (fnArtist, fnTitle) = parseFilename(displayName)
                val metaTitle = if (titleCol >= 0) cursor.getString(titleCol) else null
                val metaArtist = if (artistCol >= 0) cursor.getString(artistCol) else null
                val metaAlbum = if (albumCol >= 0) cursor.getString(albumCol) else null
                val durMs = if (durCol >= 0) cursor.getLong(durCol) else 0L
                val modSec = if (modCol >= 0) cursor.getLong(modCol) else 0L

                val cleanArtist = metaArtist?.takeIf { it.isNotBlank() && it != "<unknown>" }
                    ?: fnArtist.ifBlank { folderName }
                val cleanTitle = metaTitle?.takeIf { it.isNotBlank() } ?: fnTitle

                val track = Track(
                    id = contentUri.toString(),
                    title = cleanTitle,
                    artist = cleanArtist,
                    album = metaAlbum?.takeIf { it.isNotBlank() && it != "<unknown>" } ?: folderName,
                    durationSec = durMs / 1000.0,
                    uriString = contentUri.toString(),
                    folderName = folderName,
                    folderPath = folderPath,
                    fileExtension = ext.uppercase(),
                    modifiedAtMs = modSec * 1000L
                )
                bucket.getOrPut(folderPath) { mutableListOf() }.add(track)
            }
        }
    }

    private fun scanLocalWifiUploads(bucket: MutableMap<String, MutableList<Track>>) {
        val files = wifiUploadDir.listFiles() ?: return
        val folderKey = "wifi_uploads"
        val folderName = "Transferidas via Wi-Fi"
        for (file in files) {
            if (!file.isFile) continue
            val ext = file.extension.lowercase()
            if (ext !in AUDIO_EXTENSIONS) continue
            val uri = Uri.fromFile(file)
            val (artist, title) = parseFilename(file.name)
            val track = Track(
                id = uri.toString(),
                title = title,
                artist = artist.ifBlank { folderName },
                album = folderName,
                durationSec = 0.0,
                uriString = uri.toString(),
                folderName = folderName,
                folderPath = wifiUploadDir.absolutePath,
                fileExtension = ext.uppercase(),
                modifiedAtMs = file.lastModified()
            )
            bucket.getOrPut(folderKey) { mutableListOf() }.add(track)
        }
    }

    private fun parseFilename(filename: String): Pair<String, String> {
        val base = filename.substringBeforeLast('.')
            .replace('_', ' ')
            .replace(Regex("^\\d{1,3}[\\s.\\-_]+"), "")
            .trim()
        val parts = base.split(" - ", limit = 2)
        return if (parts.size == 2 && parts[0].isNotBlank() && parts[1].isNotBlank()) {
            parts[0].trim() to parts[1].trim()
        } else {
            "" to base.ifBlank { filename }
        }
    }

    // MARK: - Sorting & Favorites
    fun toggleSortMode() {
        val next = if (_sortMode.value == FolderSortMode.RECENT_FIRST) {
            FolderSortMode.ALPHABETICAL
        } else {
            FolderSortMode.RECENT_FIRST
        }
        _sortMode.value = next
        prefs.edit().putString(KEY_SORT_MODE, next.key).apply()
        _folders.value = sortFolders(_folders.value, next)
    }

    private fun sortFolders(list: List<MusicFolder>, mode: FolderSortMode): List<MusicFolder> {
        return when (mode) {
            FolderSortMode.RECENT_FIRST -> list.sortedWith(
                compareByDescending<MusicFolder> { it.latestModifiedMs }
                    .thenBy(String.CASE_INSENSITIVE_ORDER) { it.name }
            )
            FolderSortMode.ALPHABETICAL -> list.sortedWith(
                compareBy(String.CASE_INSENSITIVE_ORDER) { it.name }
            )
        }
    }

    fun isFavorite(trackId: String): Boolean = trackId in _favoriteIds.value

    fun toggleFavorite(trackId: String) {
        val next = _favoriteIds.value.toMutableSet()
        if (!next.add(trackId)) next.remove(trackId)
        _favoriteIds.value = next
        prefs.edit().putStringSet(KEY_FAVORITES, next).apply()
    }

    fun favoriteTracks(): List<Track> {
        val favs = _favoriteIds.value
        if (favs.isEmpty()) return emptyList()
        return _folders.value.flatMap { it.tracks }.filter { it.id in favs }
    }

    // MARK: - Smart Custom Playlists
    fun createPlaylist(name: String, initialTrack: Track? = null): UserPlaylist? {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return null
        val created = UserPlaylist(
            id = System.currentTimeMillis().toString(),
            name = trimmed,
            trackIDs = if (initialTrack != null) listOf(initialTrack.id) else emptyList()
        )
        val next = listOf(created) + _playlists.value
        _playlists.value = next
        persistPlaylists(next)
        return created
    }

    fun renamePlaylist(playlistId: String, newName: String) {
        val trimmed = newName.trim()
        if (trimmed.isEmpty()) return
        val next = _playlists.value.map { if (it.id == playlistId) it.copy(name = trimmed) else it }
        _playlists.value = next
        persistPlaylists(next)
    }

    fun deletePlaylist(playlistId: String) {
        val next = _playlists.value.filterNot { it.id == playlistId }
        _playlists.value = next
        persistPlaylists(next)
    }

    fun toggleTrackInPlaylist(track: Track, playlistId: String): Boolean {
        var added = false
        val next = _playlists.value.map { pl ->
            if (pl.id != playlistId) pl
            else if (track.id in pl.trackIDs) {
                added = false
                pl.copy(trackIDs = pl.trackIDs.filterNot { it == track.id })
            } else {
                added = true
                pl.copy(trackIDs = pl.trackIDs + track.id)
            }
        }
        _playlists.value = next
        persistPlaylists(next)
        return added
    }

    fun addTracksToPlaylist(tracks: List<Track>, playlistId: String): Int {
        var addedCount = 0
        val next = _playlists.value.map { pl ->
            if (pl.id != playlistId) pl
            else {
                val existing = pl.trackIDs.toHashSet()
                val newIds = tracks.map { it.id }.filter { it !in existing }
                addedCount = newIds.size
                pl.copy(trackIDs = pl.trackIDs + newIds)
            }
        }
        if (addedCount > 0) {
            _playlists.value = next
            persistPlaylists(next)
        }
        return addedCount
    }

    fun removeTrackFromPlaylist(trackId: String, playlistId: String) {
        val next = _playlists.value.map { pl ->
            if (pl.id == playlistId) pl.copy(trackIDs = pl.trackIDs.filterNot { it == trackId }) else pl
        }
        _playlists.value = next
        persistPlaylists(next)
    }

    fun moveTrackToTop(trackId: String, playlistId: String) {
        val next = _playlists.value.map { pl ->
            if (pl.id != playlistId) pl
            else {
                val ids = pl.trackIDs.toMutableList()
                val idx = ids.indexOf(trackId)
                if (idx > 0) {
                    ids.removeAt(idx)
                    ids.add(0, trackId)
                }
                pl.copy(trackIDs = ids)
            }
        }
        _playlists.value = next
        persistPlaylists(next)
    }

    fun moveTrackToBottom(trackId: String, playlistId: String) {
        val next = _playlists.value.map { pl ->
            if (pl.id != playlistId) pl
            else {
                val ids = pl.trackIDs.toMutableList()
                val idx = ids.indexOf(trackId)
                if (idx >= 0 && idx < ids.size - 1) {
                    ids.removeAt(idx)
                    ids.add(trackId)
                }
                pl.copy(trackIDs = ids)
            }
        }
        _playlists.value = next
        persistPlaylists(next)
    }

    fun moveTrack(trackId: String, offset: Int, playlistId: String) {
        val next = _playlists.value.map { pl ->
            if (pl.id != playlistId) pl
            else {
                val ids = pl.trackIDs.toMutableList()
                val idx = ids.indexOf(trackId)
                if (idx >= 0) {
                    val target = (idx + offset).coerceIn(0, ids.size - 1)
                    if (target != idx) {
                        ids.removeAt(idx)
                        ids.add(target, trackId)
                    }
                }
                pl.copy(trackIDs = ids)
            }
        }
        _playlists.value = next
        persistPlaylists(next)
    }

    fun shufflePlaylistOrder(playlistId: String) {
        val next = _playlists.value.map { pl ->
            if (pl.id == playlistId && pl.trackIDs.size > 1) pl.copy(trackIDs = pl.trackIDs.shuffled()) else pl
        }
        _playlists.value = next
        persistPlaylists(next)
    }

    fun tracksForPlaylist(playlist: UserPlaylist): List<Track> {
        val lookup = HashMap<String, Track>()
        for (folder in _folders.value) {
            for (t in folder.tracks) lookup[t.id] = t
        }
        return playlist.trackIDs.mapNotNull { lookup[it] }
    }

    // MARK: - Persistence & Cache
    private fun loadFavoriteIds(): Set<String> =
        prefs.getStringSet(KEY_FAVORITES, emptySet())?.toSet() ?: emptySet()

    private fun loadPlaylists(): List<UserPlaylist> {
        val raw = prefs.getString(KEY_PLAYLISTS, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    val idsArr = o.getJSONArray("trackIDs")
                    val ids = List(idsArr.length()) { idsArr.getString(it) }
                    add(
                        UserPlaylist(
                            id = o.getString("id"),
                            name = o.getString("name"),
                            trackIDs = ids,
                            createdAtMs = o.optLong("createdAtMs", 0L)
                        )
                    )
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun persistPlaylists(list: List<UserPlaylist>) {
        val arr = JSONArray()
        for (pl in list) {
            val o = JSONObject()
            o.put("id", pl.id)
            o.put("name", pl.name)
            o.put("createdAtMs", pl.createdAtMs)
            val ids = JSONArray()
            pl.trackIDs.forEach { ids.put(it) }
            o.put("trackIDs", ids)
            arr.put(o)
        }
        prefs.edit().putString(KEY_PLAYLISTS, arr.toString()).apply()
    }

    private fun writeCacheFile(folders: List<MusicFolder>) {
        try {
            val root = JSONArray()
            for (f in folders) {
                val fo = JSONObject()
                fo.put("id", f.id)
                fo.put("name", f.name)
                fo.put("path", f.path)
                fo.put("latestModifiedMs", f.latestModifiedMs)
                val tArr = JSONArray()
                for (t in f.tracks) {
                    val to = JSONObject()
                    to.put("id", t.id)
                    to.put("title", t.title)
                    to.put("artist", t.artist)
                    to.put("album", t.album)
                    to.put("durationSec", t.durationSec)
                    to.put("uriString", t.uriString)
                    to.put("folderName", t.folderName)
                    to.put("folderPath", t.folderPath)
                    to.put("fileExtension", t.fileExtension)
                    to.put("modifiedAtMs", t.modifiedAtMs)
                    tArr.put(to)
                }
                fo.put("tracks", tArr)
                root.put(fo)
            }
            cacheFile.writeText(root.toString())
        } catch (_: Exception) {
            // Non-critical cache write failure
        }
    }

    private fun readCacheFile(): List<MusicFolder> {
        if (!cacheFile.exists()) return emptyList()
        return try {
            val root = JSONArray(cacheFile.readText())
            buildList {
                for (i in 0 until root.length()) {
                    val fo = root.getJSONObject(i)
                    val tArr = fo.getJSONArray("tracks")
                    val tracks = buildList {
                        for (j in 0 until tArr.length()) {
                            val to = tArr.getJSONObject(j)
                            add(
                                Track(
                                    id = to.getString("id"),
                                    title = to.getString("title"),
                                    artist = to.getString("artist"),
                                    album = to.getString("album"),
                                    durationSec = to.optDouble("durationSec", 0.0),
                                    uriString = to.getString("uriString"),
                                    folderName = to.getString("folderName"),
                                    folderPath = to.getString("folderPath"),
                                    fileExtension = to.optString("fileExtension", "MP3"),
                                    modifiedAtMs = to.optLong("modifiedAtMs", 0L)
                                )
                            )
                        }
                    }
                    add(
                        MusicFolder(
                            id = fo.getString("id"),
                            name = fo.getString("name"),
                            path = fo.getString("path"),
                            tracks = tracks,
                            latestModifiedMs = fo.optLong("latestModifiedMs", 0L)
                        )
                    )
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
