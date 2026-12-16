import Foundation
import UIKit

/// Represents a single audio track discovered inside the user's selected folder hierarchy.
struct Track: Identifiable, Hashable {
    let id: String
    let url: URL
    let title: String
    let artist: String
    let album: String
    let folderName: String
    let duration: TimeInterval
    let artworkData: Data?

    var displaySubtitle: String {
        if !artist.isEmpty && !album.isEmpty && artist.lowercased() != album.lowercased() {
            return "\(artist) - \(album)"
        }
        if !artist.isEmpty {
            return artist
        }
        return folderName
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: Track, rhs: Track) -> Bool {
        lhs.id == rhs.id
    }
}

/// Represents a folder (e.g., an album/CD downloaded from Sua Música) containing audio tracks.
struct MusicFolder: Identifiable, Hashable {
    let id: String
    let name: String
    let relativePath: String
    let url: URL
    let tracks: [Track]
    let modifiedDate: Date

    init(
        id: String,
        name: String,
        relativePath: String,
        url: URL,
        tracks: [Track],
        modifiedDate: Date = .distantPast
    ) {
        self.id = id
        self.name = name
        self.relativePath = relativePath
        self.url = url
        self.tracks = tracks
        self.modifiedDate = modifiedDate
    }

    var trackCount: Int { tracks.count }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: MusicFolder, rhs: MusicFolder) -> Bool {
        lhs.id == rhs.id
    }
}

/// Sorting preference for the folder list.
enum FolderSortMode: String, CaseIterable, Identifiable {
    case recentFirst = "recent"
    case alphabetical = "az"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .recentFirst: return "Mais Recentes"
        case .alphabetical: return "A–Z"
        }
    }
}

/// Playback repeat modes.
enum RepeatMode: String, CaseIterable {
    case off
    case all
    case one

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }

    var systemImage: String {
        switch self {
        case .off, .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

/// Visual LED theme options for the real-time stereo VU meter.
enum VUMeterStyle: String, CaseIterable, Identifiable {
    case fireAmber = "fire_amber"
    case sportSpectrum = "sport_spectrum"
    case studioClassic = "studio_classic"
    case rainbowStatic = "rainbow_static"
    case rainbowFlow = "rainbow_flow"
    case customColors = "custom_colors"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fireAmber:     return "Cor do Tema (Assinatura)"
        case .sportSpectrum: return "Esportivo (Gradiente / Clip)"
        case .studioClassic: return "Clássico Estúdio (Verde / Amarelo / Vermelho)"
        case .rainbowStatic: return "Arco-Íris RGB (Fixo)"
        case .rainbowFlow:   return "Arco-Íris Animado (Fluxo RGB)"
        case .customColors:  return "Personalizado (3 Cores)"
        }
    }
}

/// Live stage / Trio Elétrico acoustic reverb ambience modes.
enum LiveReverbMode: String, CaseIterable, Identifiable {
    case off = "OFF"
    case stage = "Palco"
    case trioEletrico = "Trio Elétrico"
    case arena = "Arena"

    var id: String { rawValue }
}

/// User-created custom playlist combining tracks from any folders.
struct UserPlaylist: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var trackIDs: [String]
    var createdAt: Date
}

/// User-saved custom equalizer preset persisted in UserDefaults.
struct CustomEQPreset: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var gains: [Float]
    var bassBoostDB: Float
    var loudnessEnabled: Bool
}

/// Built-in equalizer preset definitions (10 bands: 32..16k Hz).
enum EQPreset: String, CaseIterable, Identifiable {
    case flat = "Flat"
    case paredao = "Paredão"
    case gravePesado = "Grave Pesado"
    case forroPiseiro = "Forró / Piseiro"
    case sertanejo = "Sertanejo"
    case eletronica = "Eletrônica"
    case vozClaro = "Voz / Claro"
    case custom = "Personalizado"

    var id: String { rawValue }

    static let frequencies: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let labels: [String] = ["32", "64", "125", "250", "500", "1K", "2K", "4K", "8K", "16K"]

    var gains: [Float] {
        switch self {
        case .flat:         return [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        case .paredao:      return [9, 8, 5, 1, -1, 0, 3, 5, 6, 5]
        case .gravePesado:  return [10, 9, 6, 2, 0, -1, 0, 1, 2, 2]
        case .forroPiseiro: return [6, 7, 4, 1, 0, 2, 4, 5, 4, 3]
        case .sertanejo:    return [4, 4, 2, 0, 1, 3, 4, 3, 4, 3]
        case .eletronica:   return [7, 6, 3, 0, -2, 0, 2, 5, 6, 7]
        case .vozClaro:     return [-2, -1, 0, 2, 4, 5, 5, 3, 2, 1]
        case .custom:       return [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        }
    }

    var defaultBassBoost: Float {
        switch self {
        case .flat: return 0
        case .paredao: return 8
        case .gravePesado: return 10
        case .forroPiseiro: return 5
        case .sertanejo: return 3
        case .eletronica: return 6
        case .vozClaro: return 0
        case .custom: return 0
        }
    }
}

/// Time formatter helper (MM:SS).
enum TimeFormatterHelper {
    static func format(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
