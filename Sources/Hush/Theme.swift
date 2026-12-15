import AppKit
import SwiftUI

enum Theme {
    static let bg = Color(red: 0.07, green: 0.08, blue: 0.10)
    static let panel = Color(red: 0.11, green: 0.13, blue: 0.16)
    static let card = Color(red: 0.15, green: 0.17, blue: 0.21)
    static let ink = Color(red: 0.93, green: 0.94, blue: 0.95)
    static let muted = Color(red: 0.62, green: 0.67, blue: 0.73)
    static let faint = Color(red: 0.28, green: 0.32, blue: 0.38)
    static let accent = Color(red: 0.55, green: 0.73, blue: 0.82)
    static let ok = Color(red: 0.55, green: 0.78, blue: 0.62)
    static let warn = Color(red: 0.90, green: 0.74, blue: 0.42)
    static let danger = Color(red: 0.90, green: 0.45, blue: 0.40)

    static let windowNS = NSColor(srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 1)

    static let title = Font.system(size: 18, weight: .semibold, design: .rounded)
    static let section = Font.system(size: 13, weight: .semibold, design: .rounded)
    static let body = Font.system(size: 13)
    static let small = Font.system(size: 11, weight: .medium)
    static let mono = Font.system(size: 12, design: .monospaced)
}
