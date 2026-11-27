import SwiftUI

/// Colours and sizes for the falling-notes view.
enum Theme {
    // Note blocks, by hand (staff) and key colour.
    static let rightHandWhite = Color(hex: 0xA8D672)
    static let rightHandBlack = Color(hex: 0x5E9E2E)
    static let leftHandWhite = Color(hex: 0x7EC8F0)
    static let leftHandBlack = Color(hex: 0x2F7FB8)

    static func noteColor(staff: Int, isBlackKey: Bool) -> Color {
        if staff >= 2 {
            return isBlackKey ? leftHandBlack : leftHandWhite
        }
        return isBlackKey ? rightHandBlack : rightHandWhite
    }

    static let laneBackgroundTop = Color(hex: 0x15161A)
    static let laneBackgroundBottom = Color(hex: 0x050506)
    static let laneOctaveLine = Color.white.opacity(0.08)
    static let laneFLine = Color.white.opacity(0.04)
    static let measureLine = Color.white.opacity(0.18)

    static let hitLine = Color(hex: 0xE0322B)
    static let hitLineWidth: CGFloat = 3

    static let whiteKey = Color(hex: 0xF4F4F0)
    static let whiteKeyBottom = Color(hex: 0xD9D9D4)
    static let whiteKeySeparator = Color.black.opacity(0.35)
    static let whiteKeyLabel = Color.black.opacity(0.45)
    static let blackKeyTop = Color(hex: 0x2A2A2E)
    static let blackKeyBottom = Color(hex: 0x0A0A0B)
    static let blackKeyLabel = Color.white.opacity(0.85)

    static let noteOutline = Color.black.opacity(0.55)
    static let noteCornerRadius: CGFloat = 14
    static let noteHorizontalInset: CGFloat = 1.5

    /// Fraction of the screen height used by the keyboard.
    static let keyboardHeightFraction: CGFloat = 0.38
    static let defaultPointsPerBeat: CGFloat = 70
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
