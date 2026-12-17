package com.pigplayer.app.data

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.net.Inet4Address
import java.net.NetworkInterface
import java.net.ServerSocket
import java.net.Socket
import java.net.URLDecoder
import kotlin.concurrent.thread

/**
 * Zero-dependency local HTTP server for transferring MP3/M4A/FLAC/WAV tracks
 * straight from a PC or another phone over Wi-Fi into PIGPLAYER Android.
 */
class WiFiTransferServer(
    private val context: Context,
    private val onUploadCompleted: () -> Unit
) {
    private val uploadDir = File(context.filesDir, "WiFiUploads").apply { mkdirs() }
    private var serverSocket: ServerSocket? = null
    @Volatile private var running = false

    private val _isRunning = MutableStateFlow(false)
    val isRunning: StateFlow<Boolean> = _isRunning.asStateFlow()

    private val _serverUrl = MutableStateFlow<String?>(null)
    val serverUrl: StateFlow<String?> = _serverUrl.asStateFlow()

    private val _uploadedCount = MutableStateFlow(0)
    val uploadedCount: StateFlow<Int> = _uploadedCount.asStateFlow()

    fun toggle() {
        if (running) stop() else start()
    }

    fun start(port: Int = 8080) {
        if (running) return
        running = true
        thread(name = "PigWiFiServer", isDaemon = true) {
            try {
                val ss = ServerSocket(port)
                serverSocket = ss
                val ip = detectLocalIp() ?: "127.0.0.1"
                _serverUrl.value = "http://$ip:$port"
                _isRunning.value = true

                while (running && !ss.isClosed) {
                    val client = try { ss.accept() } catch (_: Exception) { break }
                    thread(isDaemon = true) { handleClient(client) }
                }
            } catch (_: Exception) {
                stop()
            }
        }
    }

    fun stop() {
        running = false
        try { serverSocket?.close() } catch (_: Exception) {}
        serverSocket = null
        _isRunning.value = false
        _serverUrl.value = null
    }

    private fun handleClient(socket: Socket) {
        socket.use { client ->
            try {
                client.soTimeout = 15000
                val input = BufferedInputStream(client.getInputStream())
                val headerBytes = ByteArrayOutputStream()
                var prev = 0
                var state = 0
                while (true) {
                    val b = input.read()
                    if (b == -1) return
                    headerBytes.write(b)
                    state = when {
                        state == 0 && b == '\r'.code -> 1
                        state == 1 && b == '\n'.code -> 2
                        state == 2 && b == '\r'.code -> 3
                        state == 3 && b == '\n'.code -> 4
                        else -> if (b == '\r'.code) 1 else 0
                    }
                    prev = b
                    if (state == 4 || headerBytes.size() > 32768) break
                }

                val headerText = headerBytes.toString("UTF-8")
                val lines = headerText.split("\r\n")
                val reqLine = lines.firstOrNull() ?: return
                val parts = reqLine.split(" ")
                val method = parts.getOrNull(0) ?: "GET"
                val rawPath = parts.getOrNull(1) ?: "/"

                val headers = mutableMapOf<String, String>()
                for (i in 1 until lines.size) {
                    val idx = lines[i].indexOf(':')
                    if (idx > 0) {
                        headers[lines[i].substring(0, idx).trim().lowercase()] =
                            lines[i].substring(idx + 1).trim()
                    }
                }

                val out = client.getOutputStream()
                if (method == "POST" && rawPath.startsWith("/upload")) {
                    val contentLength = headers["content-length"]?.toLongOrNull() ?: 0L
                    val queryName = rawPath.substringAfter("name=", "")
                    val decodedName = if (queryName.isNotBlank()) {
                        URLDecoder.decode(queryName.substringBefore("&"), "UTF-8")
                    } else {
                        "musica_${System.currentTimeMillis()}.mp3"
                    }
                    val safeName = decodedName.replace(Regex("[^a-zA-Z0-9._\\- ()\\[\\]]"), "_")
                    val dest = File(uploadDir, safeName)

                    FileOutputStream(dest).use { fos ->
                        val buf = ByteArray(16384)
                        var remaining = contentLength
                        while (remaining > 0) {
                            val read = input.read(buf, 0, minOf(buf.size.toLong(), remaining).toInt())
                            if (read == -1) break
                            fos.write(buf, 0, read)
                            remaining -= read
                        }
                    }

                    _uploadedCount.value = _uploadedCount.value + 1
                    onUploadCompleted()

                    val body = "{\"ok\":true,\"file\":\"$safeName\"}".toByteArray()
                    val resp = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: ${body.size}\r\nConnection: close\r\n\r\n"
                    out.write(resp.toByteArray())
                    out.write(body)
                    out.flush()
                } else {
                    val html = UPLOAD_PAGE_HTML.toByteArray(Charsets.UTF_8)
                    val resp = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: ${html.size}\r\nConnection: close\r\n\r\n"
                    out.write(resp.toByteArray())
                    out.write(html)
                    out.flush()
                }
            } catch (_: Exception) {
                // Ignore client disconnect
            }
        }
    }

    private fun detectLocalIp(): String? {
        return try {
            val interfaces = NetworkInterface.getNetworkInterfaces()
            while (interfaces.hasMoreElements()) {
                val iface = interfaces.nextElement()
                if (!iface.isUp || iface.isLoopback) continue
                val addrs = iface.inetAddresses
                while (addrs.hasMoreElements()) {
                    val addr = addrs.nextElement()
                    if (addr is Inet4Address && !addr.isLoopbackAddress) {
                        return addr.hostAddress
                    }
                }
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    private companion object {
        val UPLOAD_PAGE_HTML = """
            <!doctype html>
            <html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
            <title>PIGPLAYER Wi-Fi Transfer</title>
            <style>
            body{margin:0;background:#09090b;color:#fff;font-family:system-ui,-apple-system,sans-serif;display:flex;align-items:center;justify-content:center;min-height:100vh;padding:20px;box-sizing:border-box}
            .card{max-width:440px;width:100%;background:linear-gradient(180deg,#1a1a20,#101014);border:1px solid rgba(255,255,255,.12);border-radius:22px;padding:24px;text-align:center}
            h1{margin:0 0 6px;font-size:22px;letter-spacing:1.4px}
            .accent{color:#ff5c00}
            p{color:#9e9eab;font-size:13.5px;margin:0 0 18px}
            .btn{display:inline-block;width:100%;padding:14px;border-radius:14px;border:none;background:linear-gradient(90deg,#ff5c00,#ff941f);color:#000;font-weight:900;font-size:15px;cursor:pointer}
            #status{margin-top:14px;font-size:13px;color:#ffc752;min-height:20px}
            </style></head><body><div class="card">
            <h1>PIG<span class="accent">PLAYER</span> Wi-Fi</h1>
            <p>Envie MP3, M4A, FLAC ou WAV direto para o seu Android/Tablet.</p>
            <input id="f" type="file" multiple accept="audio/*" style="display:none">
            <button class="btn" onclick="document.getElementById('f').click()">Escolher Músicas para Enviar</button>
            <div id="status"></div></div>
            <script>
            document.getElementById('f').addEventListener('change', async (e) => {
              const files = Array.from(e.target.files || []);
              const st = document.getElementById('status');
              let ok = 0;
              for (const file of files) {
                st.textContent = 'Enviando ' + (ok + 1) + '/' + files.length + ': ' + file.name;
                await fetch('/upload?name=' + encodeURIComponent(file.name), { method: 'POST', body: file });
                ok++;
              }
              st.textContent = ok + ' música(s) enviada(s) com sucesso!';
            });
            </script></body></html>
        """.trimIndent()
    }
}
