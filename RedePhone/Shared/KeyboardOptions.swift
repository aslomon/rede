import Foundation
import SwiftUI

enum KeySize: String, CaseIterable, Codable {
    case compact = "kompakt"
    case regular = "normal"
    case large = "groß"

    func height(short: Bool) -> CGFloat {
        switch self {
        case .compact: short ? 156 : 168
        case .regular: short ? 168 : 184
        case .large: short ? 180 : 196
        }
    }
}

enum ThumbLayout: String, CaseIterable, Codable {
    case automatic = "automatisch"
    case full = "durchgehend"
    case left = "links"
    case right = "rechts"
}

struct KeyboardOptions: Codable, Equatable {
    var size = KeySize.compact
    var layout = ThumbLayout.automatic
    var suggestions = true
    var capitals = true
    var doubleSpace = true
    var feedback = true
    var terms: [String] = []
    var language = "de-DE"

    var railHeight: CGFloat { 38 }
}

enum Ink {
    static let violet = Color(red: 110 / 255, green: 86 / 255, blue: 248 / 255)
    static let lime = Color(red: 204 / 255, green: 1, blue: 26 / 255)
    static let dark = Color(red: 14 / 255, green: 11 / 255, blue: 26 / 255)
}
