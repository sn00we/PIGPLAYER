import Combine
import Darwin
import Foundation
import Network

/// Lightweight local Wi-Fi HTTP server built on Network.framework (no external dependencies)
/// allowing the user to send MP3/audio files from a Windows PC browser directly into PIGPLAYER.
final class WiFiTransferServer: ObservableObject {
    @Published var isRunning: Bool = false
    @Published var serverURL: String = ""
    @Published var lastReceivedFile: String = ""
    @Published var errorMessage: String?

    var onFileReceived: (() -> Void)?

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.pigplayer.wifi.server", qos: .utility)
    private let port: NWEndpoint.Port = 8080

    func start() {
        guard !isRunning else { return }
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let nwListener = try NWListener(using: params, on: port)

            nwListener.stateUpdateHandler = { [weak self] state in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.errorMessage = nil
                        let ip = Self.localWiFiIPAddress() ?? "localhost"
                        self.serverURL = "http://\(ip):\(self.port.rawValue)"
                    case .failed(let error):
                        self.isRunning = false
                        self.errorMessage = "Erro no servidor Wi-Fi: \(error.localizedDescription)"
                    case .cancelled:
                        self.isRunning = false
                        self.serverURL = ""
                    default:
                        break
                    }
                }
            }

            nwListener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }

            listener = nwListener
            nwListener.start(queue: queue)
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = "Não foi possível iniciar o Wi-Fi Transfer: \(error.localizedDescription)"
            }
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        DispatchQueue.main.async {
            self.isRunning = false
            self.serverURL = ""
        }
    }

    // MARK: - HTTP Connection Handling
    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveHTTPRequest(on: connection, accumulated: Data(), expectedTotalLength: nil, headerEndIndex: nil)
    }

    private func receiveHTTPRequest(
        on connection: NWConnection,
        accumulated: Data,
        expectedTotalLength: Int?,
        headerEndIndex: Int?
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if error != nil {
                connection.cancel()
                return
            }

            var buffer = accumulated
            if let chunk = data {
                buffer.append(chunk)
            }

            var resolvedHeaderEnd = headerEndIndex
            var resolvedExpected = expectedTotalLength

            if resolvedHeaderEnd == nil,
               let range = buffer.range(of: Data("\r\n\r\n".utf8)) {
                resolvedHeaderEnd = range.upperBound
                let headerText = String(data: buffer.subdata(in: 0..<range.lowerBound), encoding: .utf8) ?? ""
                let contentLength = Self.parseContentLength(from: headerText)
                resolvedExpected = range.upperBound + contentLength
            }

            if let expected = resolvedExpected, buffer.count >= expected {
                self.processCompleteRequest(buffer, headerEnd: resolvedHeaderEnd ?? 0, on: connection)
                return
            }

            if isComplete {
                if let hEnd = resolvedHeaderEnd {
                    self.processCompleteRequest(buffer, headerEnd: hEnd, on: connection)
                } else {
                    connection.cancel()
                }
                return
            }

            self.receiveHTTPRequest(
                on: connection,
                accumulated: buffer,
                expectedTotalLength: resolvedExpected,
                headerEndIndex: resolvedHeaderEnd
            )
        }
    }

    private func processCompleteRequest(_ data: Data, headerEnd: Int, on connection: NWConnection) {
        let headerData = data.subdata(in: 0..<max(0, headerEnd - 4))
        let headerText = String(data: headerData, encoding: .utf8) ?? ""
        let requestLine = headerText.components(separatedBy: "\r\n").first ?? ""
        let parts = requestLine.split(separator: " ")

        guard parts.count >= 2 else {
            sendResponse(status: "400 Bad Request", contentType: "text/plain", body: Data("Bad Request".utf8), on: connection)
            return
        }

        let method = String(parts[0])
        let rawPath = String(parts[1])

        if method == "GET" {
            let html = Self.uploadPortalHTML()
            sendResponse(status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(html.utf8), on: connection)
            return
        }

        if method == "POST", rawPath.hasPrefix("/upload") {
            let bodyData = headerEnd < data.count ? data.subdata(in: headerEnd..<data.count) : Data()
            let comps = URLComponents(string: "http://local\(rawPath)")
            let rawFile = comps?.queryItems?.first(where: { $0.name == "filename" })?.value ?? "musica.mp3"
            let rawFolder = comps?.queryItems?.first(where: { $0.name == "folder" })?.value ?? ""

            let safeFile = Self.sanitizeName(rawFile, fallback: "musica.mp3")
            let safeFolder = Self.sanitizeName(rawFolder, fallback: "")

            var targetDir = FolderLibraryManager.localImportsDirectory
            if !safeFolder.isEmpty {
                targetDir = targetDir.appendingPathComponent(safeFolder, isDirectory: true)
                try? FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
            }

            let fileURL = targetDir.appendingPathComponent(safeFile)
            do {
                try bodyData.write(to: fileURL, options: .atomic)
                DispatchQueue.main.async {
                    self.lastReceivedFile = safeFile
                    self.onFileReceived?()
                }
                let okJSON = Data("{\"ok\":true,\"file\":\"\(safeFile)\"}".utf8)
                sendResponse(status: "200 OK", contentType: "application/json", body: okJSON, on: connection)
            } catch {
                let errBody = Data("Erro ao salvar: \(error.localizedDescription)".utf8)
                sendResponse(status: "500 Internal Server Error", contentType: "text/plain", body: errBody, on: connection)
            }
            return
        }

        sendResponse(status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8), on: connection)
    }

    private func sendResponse(status: String, contentType: String, body: Data, on connection: NWConnection) {
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        var response = Data(header.utf8)
        response.append(body)
        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    // MARK: - Helpers
    private static func parseContentLength(from headers: String) -> Int {
        for line in headers.components(separatedBy: "\r\n") {
            let lower = line.lowercased()
            if lower.hasPrefix("content-length:") {
                let val = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                return Int(val) ?? 0
            }
        }
        return 0
    }

    private static func sanitizeName(_ raw: String, fallback: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: "..", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? fallback : cleaned
    }

    private static func localWiFiIPAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let interface = current.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    )
                    address = String(cString: hostname)
                    break
                }
            }
            ptr = interface.ifa_next
        }
        return address
    }

    private static func uploadPortalHTML() -> String {
        """
        <!DOCTYPE html>
        <html lang="pt-BR">
        <head>
          <meta charset="UTF-8" />
          <meta name="viewport" content="width=device-width,initial-scale=1" />
          <title>PIGPLAYER — Enviar Músicas via Wi-Fi</title>
          <style>
            body { margin:0; font-family:-apple-system,Segoe UI,sans-serif; background:#09090b; color:#f4f4f6; display:flex; align-items:center; justify-content:center; min-height:100vh; padding:20px; }
            .card { width:100%; max-width:460px; background:#141418; border:1px solid rgba(255,106,0,.35); border-radius:22px; padding:26px; box-shadow:0 20px 60px rgba(0,0,0,.65); }
            h1 { margin:0 0 6px; font-size:24px; letter-spacing:1px; font-weight:900; }
            h1 span { color:#ff6a00; }
            p { color:#a0a0ad; font-size:14px; margin:0 0 18px; }
            label { display:block; font-size:12px; color:#9a9aa6; margin-bottom:6px; text-transform:uppercase; font-weight:700; }
            input[type=text] { width:100%; box-sizing:border-box; padding:12px; border-radius:12px; border:1px solid #2b2b33; background:#0b0b0e; color:#fff; margin-bottom:14px; }
            input[type=file] { width:100%; color:#c6c6d0; margin-bottom:16px; }
            button { width:100%; padding:14px; border:none; border-radius:12px; background:linear-gradient(135deg,#ff5a00,#ff941a); color:#000; font-weight:900; font-size:15px; cursor:pointer; }
            #status { margin-top:14px; font-size:13px; color:#ff9d2e; min-height:20px; }
          </style>
        </head>
        <body>
          <div class="card">
            <h1>PIG<span>PLAYER</span> Wi-Fi</h1>
            <p>Envie seus MP3s ou CDs do computador direto para o iPhone.</p>
            <label>Nome da Pasta / CD (opcional)</label>
            <input id="folder" type="text" placeholder="Ex: Wesley Safadao - Ao Vivo" />
            <label>Selecione as músicas</label>
            <input id="files" type="file" multiple accept="audio/*" />
            <button onclick="sendFiles()">Enviar para o iPhone</button>
            <div id="status"></div>
          </div>
          <script>
            async function sendFiles() {
              const files = document.getElementById('files').files;
              const folder = document.getElementById('folder').value.trim();
              const status = document.getElementById('status');
              if (!files.length) { status.textContent = 'Selecione pelo menos uma música.'; return; }
              for (let i = 0; i < files.length; i++) {
                const f = files[i];
                status.textContent = 'Enviando (' + (i+1) + '/' + files.length + '): ' + f.name + '...';
                const q = '?filename=' + encodeURIComponent(f.name) + '&folder=' + encodeURIComponent(folder);
                const res = await fetch('/upload' + q, { method: 'POST', body: f });
                if (!res.ok) { status.textContent = 'Erro ao enviar ' + f.name; return; }
              }
              status.textContent = 'Pronto! ' + files.length + ' música(s) enviadas para o PIGPLAYER.';
            }
          </script>
        </body>
        </html>
        """
    }
}
