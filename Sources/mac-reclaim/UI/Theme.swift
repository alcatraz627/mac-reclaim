import AppKit
import ClaudeMacKit
import SwiftUI

/// Every colour, symbol and size. Views take them from here and from nowhere else.
enum Theme {
    /// The text size in use. The root view is made again when it changes.
    nonisolated(unsafe) static var size = SettingsKit.Size.medium

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        func colour(_ rgb: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? colour(dark) : colour(light) })
    }

    static let window = adaptive(0xFFFFFF, 0x232427)
    static let side = adaptive(0xF5F6F8, 0x1D1E21)
    /// The chosen one of a few.
    static let lit = adaptive(0xFFFFFF, 0x4A4C52)
    static let warn = adaptive(0xA96200, 0xF0A33A)
    static let danger = adaptive(0xC93328, 0xF2665C)
    static let good = adaptive(0x16866A, 0x35B08A)

    /// One colour a section, in the strip, the list and the map: green goes freely, grey stays.
    static func colour(_ section: Thing.Section) -> Color {
        switch section {
        case .safe: return good
        case .call: return adaptive(0x6257CF, 0x8F86E6)
        case .yours: return adaptive(0x2F6CAB, 0x5B8FC9)
        case .stays: return adaptive(0xA2A6B0, 0x5A5D66)
        }
    }
    /// The same, dark enough for white words on it.
    static func block(_ section: Thing.Section) -> Color {
        switch section {
        case .safe: return adaptive(0x157A61, 0x278A6B)
        case .call: return adaptive(0x5A50BE, 0x746CBC)
        case .yours: return adaptive(0x2C649E, 0x4A75A5)
        case .stays: return adaptive(0x73777F, 0x4A4C53)
        }
    }

    static let goals: [(String, Int64)] = [("Safe only", 0), ("50 GB", 50_000_000_000), ("100 GB", 100_000_000_000)]
    static let fullDiskAccess = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!

    static func font(_ points: CGFloat, _ weight: Font.Weight = .regular, mono: Bool = false) -> Font {
        .system(size: points.ft, weight: weight, design: mono ? .monospaced : .default)
    }
}

extension CGFloat {
    /// Padding, gaps, corners and drawings at the size in use.
    var pt: CGFloat { self * Theme.size.space(drawnAt: .medium) }
    /// Text at the size in use.
    var ft: CGFloat { self * Theme.size.text(drawnAt: .medium) }
}
extension Int {
    var pt: CGFloat { CGFloat(self).pt }
    var ft: CGFloat { CGFloat(self).ft }
}
extension Double {
    var pt: CGFloat { CGFloat(self).pt }
    var ft: CGFloat { CGFloat(self).ft }
}

/// A plain button: an icon and a word, a shade on hover, and at rest only when it leads its group.
struct QuietButton: ButtonStyle {
    var tint: Color = .accentColor
    var rest: Double = 0
    /// The colour under the pointer, for a button that should not shout until then.
    var over: Color?
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, tint: tint, rest: rest, lit: over) }

    private struct Face: View {
        let configuration: ButtonStyle.Configuration
        let tint: Color
        let rest: Double
        let lit: Color?
        @State private var over = false
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .font(Theme.font(12, .medium))
                .foregroundStyle(enabled ? (over ? lit ?? tint : tint) : Color.secondary.opacity(0.55))
                .padding(.horizontal, 8.pt).frame(minHeight: 24.pt)
                .background(RoundedRectangle(cornerRadius: 6.pt, style: .continuous)
                    .fill(enabled ? (over ? lit ?? tint : tint).opacity(configuration.isPressed ? 0.28 : over ? 0.16 : rest) : .clear))
                .contentShape(Rectangle())
                .onHover { over = $0 }
                .scaleEffect(configuration.isPressed && !KitMotion.still ? 0.96 : 1)
                .animation(KitMotion.fast, value: over)
        }
    }
}

/// A small state word: "In use", "No access".
struct Chip: View {
    let text: String
    var tint: Color = .secondary
    var symbol: String?
    var body: some View {
        HStack(spacing: 3.pt) {
            if let symbol { Image(systemName: symbol) }
            Text(text).lineLimit(1)
        }
        .font(Theme.font(10.5, .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 6.pt).padding(.vertical, 1.5.pt)
        .background(Capsule().fill(tint.opacity(0.14)))
        .fixedSize()
    }
}

/// A command as it will run, ready to copy.
struct CommandBox: View {
    let text: String
    let copy: (String) -> Void
    @State private var copied = false
    var body: some View {
        HStack(alignment: .top, spacing: 8.pt) {
            ScrollView {
                Text(text).font(Theme.font(11.5, mono: true)).foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(height: min(CGFloat(text.split(separator: "\n").map { 1 + $0.count / 64 }.reduce(0, +)), 6) * 15.ft)
            Button { copy(text); copied = true } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                .buttonStyle(QuietButton(tint: .secondary))
                .help("Copy (⌘C)").accessibilityLabel("Copy command")
        }
        .padding(8.pt)
        .background(RoundedRectangle(cornerRadius: 8.pt, style: .continuous).fill(Color.primary.opacity(0.055)))
    }
}
