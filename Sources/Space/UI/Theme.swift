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

    /// Colour says what losing it costs: cool is free, warm is dear.
    static func colour(group: String) -> Color {
        switch group {
        case "dead": return adaptive(0x0F9D8A, 0x3CD3BD)
        case "comes_back": return adaptive(0x2F73E0, 0x5C9DFF)
        case "download_again": return adaptive(0xC47D0E, 0xF0AE45)
        case "only_copy": return adaptive(0xD2453A, 0xFF7468)
        case "not_known": return adaptive(0x7C6BB0, 0xA897D9)
        default: return adaptive(0x8A8F98, 0x6B707A)
        }
    }
    static let outside = adaptive(0xC4C8CF, 0x4A4F59)
    static let track = adaptive(0xE6E8EC, 0x2A2E36)
    static let warn = adaptive(0xB36B00, 0xF2B14C)
    static let danger = adaptive(0xC62F25, 0xFF6B5E)
    static let good = adaptive(0x0F8A5F, 0x45D19A)

    static func symbol(group: String) -> String {
        switch group {
        case "dead": return "xmark.bin"
        case "comes_back": return "arrow.triangle.2.circlepath"
        case "download_again": return "arrow.down.circle"
        case "only_copy": return "exclamationmark.shield"
        case "not_known": return "questionmark.folder"
        default: return "folder"
        }
    }

    static func symbol(kind: String) -> String {
        switch kind {
        case "trash": return "trash"
        case "python-cache": return "chevron.left.forwardslash.chevron.right"
        case "npm", "pnpm", "pip", "uv": return "shippingbox"
        case "homebrew": return "mug"
        case "go-build", "go-modules", "gradle", "node-gyp", "build-output": return "hammer"
        case "project-packages": return "cube"
        case "browser-profiles", "old-browsers": return "globe"
        case "ollama", "huggingface": return "brain"
        case "android-emulators", "android-images": return "iphone"
        case "installers": return "opticaldiscdrive"
        case "claude-transcripts": return "text.bubble"
        case "steam": return "gamecontroller"
        case "other": return "folder.badge.questionmark"
        default: return "folder"
        }
    }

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
                .padding(.horizontal, 8.pt).padding(.vertical, 4.pt)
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
