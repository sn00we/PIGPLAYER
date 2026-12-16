import SwiftUI

/// Original PIGPLAYER visual design tokens: Carbon Black & Fire Orange automotive console palette.
enum PigTheme {
    // Backgrounds
    static let bgCarbon = Color(red: 0.035, green: 0.035, blue: 0.043)
    static let bgElevated = Color(red: 0.075, green: 0.075, blue: 0.090)
    static let bgSurface = Color(red: 0.105, green: 0.105, blue: 0.125)
    static let borderSubtle = Color.white.opacity(0.085)

    // Signature Brand Accents (Fire Orange / Amber)
    static let fireOrange = Color(red: 1.00, green: 0.36, blue: 0.00)
    static let amberGlow = Color(red: 1.00, green: 0.58, blue: 0.12)
    static let warmGold = Color(red: 1.00, green: 0.78, blue: 0.32)
    static let clipRed = Color(red: 1.00, green: 0.22, blue: 0.24)

    // Text
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.60)
    static let textMuted = Color.white.opacity(0.38)

    // Gradients
    static let fireGradient = LinearGradient(
        colors: [fireOrange, amberGlow],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let fireVerticalGradient = LinearGradient(
        colors: [amberGlow, fireOrange],
        startPoint: .top,
        endPoint: .bottom
    )

    static let carbonCardGradient = LinearGradient(
        colors: [
            Color(red: 0.095, green: 0.095, blue: 0.112),
            Color(red: 0.058, green: 0.058, blue: 0.070)
        ],
        startPoint: .top,
        endPoint: .bottom
    )
}
