import SwiftUI
import UIKit

/// Selectable dashboard LED accent themes for PIGPLAYER (configured in Settings).
enum AppColorTheme: String, CaseIterable, Identifiable {
    case fireOrange = "fire_orange"
    case sportRed = "sport_red"
    case emeraldNeon = "emerald_neon"
    case luxuryGold = "luxury_gold"
    case cyberPurple = "cyber_purple"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .fireOrange:  return "Laranja Fogo (Original)"
        case .sportRed:    return "Vermelho Esportivo"
        case .emeraldNeon: return "Verde Esmeralda"
        case .luxuryGold:  return "Dourado Luxo"
        case .cyberPurple: return "Roxo Cyber"
        }
    }

    var primary: Color {
        switch self {
        case .fireOrange:  return Color(red: 1.00, green: 0.36, blue: 0.00)
        case .sportRed:    return Color(red: 0.96, green: 0.14, blue: 0.22)
        case .emeraldNeon: return Color(red: 0.00, green: 0.78, blue: 0.48)
        case .luxuryGold:  return Color(red: 0.88, green: 0.66, blue: 0.16)
        case .cyberPurple: return Color(red: 0.64, green: 0.24, blue: 1.00)
        }
    }

    var secondary: Color {
        switch self {
        case .fireOrange:  return Color(red: 1.00, green: 0.58, blue: 0.12)
        case .sportRed:    return Color(red: 1.00, green: 0.38, blue: 0.34)
        case .emeraldNeon: return Color(red: 0.20, green: 0.96, blue: 0.68)
        case .luxuryGold:  return Color(red: 1.00, green: 0.84, blue: 0.40)
        case .cyberPurple: return Color(red: 0.88, green: 0.42, blue: 1.00)
        }
    }

    var highlight: Color {
        switch self {
        case .fireOrange:  return Color(red: 1.00, green: 0.78, blue: 0.32)
        case .sportRed:    return Color(red: 1.00, green: 0.65, blue: 0.52)
        case .emeraldNeon: return Color(red: 0.62, green: 1.00, blue: 0.84)
        case .luxuryGold:  return Color(red: 1.00, green: 0.93, blue: 0.68)
        case .cyberPurple: return Color(red: 0.96, green: 0.70, blue: 1.00)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [primary, secondary], startPoint: .leading, endPoint: .trailing)
    }

    var verticalGradient: LinearGradient {
        LinearGradient(colors: [secondary, primary], startPoint: .top, endPoint: .bottom)
    }
}

/// Core Carbon Black design tokens + dynamic active accent bridge.
enum PigTheme {
    static var active: AppColorTheme = .fireOrange

    static let bgCarbon = Color(red: 0.035, green: 0.035, blue: 0.043)
    static let bgElevated = Color(red: 0.075, green: 0.075, blue: 0.090)
    static let bgSurface = Color(red: 0.105, green: 0.105, blue: 0.125)
    static let borderSubtle = Color.white.opacity(0.085)

    // Dynamic Accent Properties (respond automatically to Settings theme changes)
    static var fireOrange: Color { active.primary }
    static var amberGlow: Color { active.secondary }
    static var warmGold: Color { active.highlight }
    static let clipRed = Color(red: 1.00, green: 0.22, blue: 0.24)

    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.60)
    static let textMuted = Color.white.opacity(0.38)

    static var fireGradient: LinearGradient { active.gradient }
    static var fireVerticalGradient: LinearGradient { active.verticalGradient }

    static let carbonCardGradient = LinearGradient(
        colors: [
            Color(red: 0.095, green: 0.095, blue: 0.112),
            Color(red: 0.058, green: 0.058, blue: 0.070)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// Color hex persistence and smooth RGB interpolation helpers for custom VU Meter palettes.
extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    func toHexString() -> String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }

    static func interpolate(from c1: Color, to c2: Color, t: Double) -> Color {
        let clamped = max(0, min(1, t))
        let u1 = UIColor(c1), u2 = UIColor(c2)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        u1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        u2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(
            red: Double(r1 + (r2 - r1) * clamped),
            green: Double(g1 + (g2 - g1) * clamped),
            blue: Double(b1 + (b2 - b1) * clamped)
        )
    }
}
