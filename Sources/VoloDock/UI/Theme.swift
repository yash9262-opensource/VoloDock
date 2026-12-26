import SwiftUI

struct VoloTheme {
    let isDark: Bool

    var accent: Color {
        isDark
            ? Color(red: 10 / 255, green: 132 / 255, blue: 255 / 255)   // #0a84ff
            : Color(red: 0 / 255, green: 122 / 255, blue: 255 / 255)     // #007aff
    }

    var accentSoft: Color {
        isDark ? accent.opacity(0.22) : accent.opacity(0.16)
    }

    var orange: Color {
        isDark
            ? Color(red: 255 / 255, green: 159 / 255, blue: 10 / 255)    // #ff9f0a
            : Color(red: 255 / 255, green: 149 / 255, blue: 0 / 255)     // #ff9500
    }

    var orangeSoft: Color {
        isDark ? orange.opacity(0.20) : orange.opacity(0.18)
    }

    var red: Color {
        isDark
            ? Color(red: 255 / 255, green: 69 / 255, blue: 58 / 255)     // #ff453a
            : Color(red: 255 / 255, green: 59 / 255, blue: 48 / 255)     // #ff3b30
    }

    var green: Color {
        isDark
            ? Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255)     // #30d158
            : Color(red: 40 / 255, green: 205 / 255, blue: 65 / 255)     // #28cd41
    }

    var greenSoft: Color {
        green.opacity(0.16)
    }

    var popoverBg: Color {
        isDark
            ? Color(red: 26 / 255, green: 26 / 255, blue: 33 / 255).opacity(0.84)
            : Color(red: 245 / 255, green: 246 / 255, blue: 252 / 255).opacity(0.88)
    }

    var cardBg: Color {
        isDark ? Color.white.opacity(0.055) : Color.black.opacity(0.042)
    }

    var cardHover: Color {
        isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.072)
    }

    var cardBorder: Color {
        isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.075)
    }

    var textPrimary: Color {
        isDark ? Color.white.opacity(0.95) : Color(red: 16 / 255, green: 16 / 255, blue: 22 / 255).opacity(0.93)
    }

    var textSecondary: Color {
        isDark ? Color.white.opacity(0.62) : Color(red: 16 / 255, green: 16 / 255, blue: 22 / 255).opacity(0.58)
    }

    var textTertiary: Color {
        isDark ? Color.white.opacity(0.38) : Color(red: 16 / 255, green: 16 / 255, blue: 22 / 255).opacity(0.38)
    }

    var trackBg: Color {
        isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.085)
    }

    var trackBorder: Color {
        isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.085)
    }

    var divider: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.09)
    }
}
