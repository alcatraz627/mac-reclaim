import AppKit
import ClaudeMacKit
import SwiftUI

typealias Paint = KitPaint

/// What the sections and the things in them look like. Greys, tints, type and every control come
/// from the kit's `KitLook`; only what belongs to a disk is here.
enum Theme {
    /// The text size in use. The root view is made again when it changes.
    static var size: SettingsKit.Size {
        get { Paint.size }
        set { Paint.size = newValue }
    }

    /// One colour a section, in the ring, the list and the map: green goes freely, grey stays.
    static func colour(_ section: Thing.Section) -> Color {
        switch section {
        case .safe: return Paint.green
        case .call: return Paint.violet
        case .yours: return Paint.blue
        case .stays: return Paint.slate
        }
    }
    /// The same for a drawing, where a line of text would be too strong or too faint.
    /// Amber for a bar: words need it darker on white than a bar does.
    static let amberFill = Paint.both(0xD98F1F, 0xE3AE58)
    static func fill(_ section: Thing.Section) -> Color {
        switch section {
        case .safe: return Paint.both(0x35A873, 0x4DB981)
        case .call: return Paint.both(0x8069DE, 0x9682E4)
        case .yours: return Paint.both(0x4C87E0, 0x5C93E6)
        case .stays: return Paint.both(0xB3BAC6, 0x5A6170)
        }
    }
    static func symbol(_ section: Thing.Section) -> String {
        switch section {
        case .safe: return "arrow.triangle.2.circlepath"
        case .call: return "hand.raised"
        case .yours: return "folder"
        case .stays: return "lock"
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
        default: return "archivebox"
        }
    }

    /// A folder by its name, a file by its ending.
    static func symbol(path: String, folder: Bool) -> String {
        let name = (path as NSString).lastPathComponent.lowercased()
        if folder {
            switch name {
            case "movies", "screen recordings", "tv", "videos": return "film"
            case "music": return "music.note"
            case "pictures", "photos": return "photo"
            case "downloads": return "arrow.down.circle"
            case "documents": return "doc.text"
            case "desktop": return "menubar.dock.rectangle"
            case "library", "application support", "containers": return "building.columns"
            case "applications": return "square.grid.2x2"
            case "code", "projects", "src", "developer": return "curlybraces"
            default: return name.hasPrefix(".") ? "folder.badge.gearshape" : "folder"
            }
        }
        switch (name as NSString).pathExtension {
        case "mov", "mp4", "mkv", "avi", "m4v", "webm": return "film"
        case "mp3", "m4a", "wav", "flac", "aac": return "music.note"
        case "jpg", "jpeg", "png", "heic", "gif", "tiff", "webp", "raw": return "photo"
        case "zip", "gz", "tar", "7z", "rar", "xz": return "doc.zipper"
        case "dmg", "iso", "pkg", "img": return "opticaldiscdrive"
        case "gguf", "safetensors", "bin", "onnx": return "brain"
        case "pdf", "doc", "docx", "txt", "md": return "doc.text"
        case "sqlite", "db": return "cylinder"
        default: return "doc"
        }
    }

    static func symbol(_ thing: Thing) -> String {
        if thing.id == Thing.outside { return "macwindow" }
        if thing.id.hasPrefix("k:") { return symbol(kind: String(thing.id.dropFirst(2))) }
        if thing.id.hasPrefix("i:") { return symbol(kind: String(thing.id.dropFirst(2).prefix { $0 != "\u{0}" })) }
        return symbol(path: thing.path ?? thing.name, folder: thing.folder)
    }

    static let goals: [(String, Int64)] = [("Safe only", 0), ("50 GB", 50_000_000_000), ("100 GB", 100_000_000_000)]
    static let fullDiskAccess = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!

    static func font(_ points: CGFloat, _ weight: Font.Weight = .regular, mono: Bool = false) -> Font { Paint.font(points, weight, mono: mono) }
}

extension CGFloat {
    /// Padding, gaps, corners and drawings at the size in use.
    var pt: CGFloat { Paint.s(self) }
    /// Text at the size in use.
    var ft: CGFloat { Paint.t(self) }
}
extension Int {
    var pt: CGFloat { CGFloat(self).pt }
    var ft: CGFloat { CGFloat(self).ft }
}
extension Double {
    var pt: CGFloat { CGFloat(self).pt }
    var ft: CGFloat { CGFloat(self).ft }
}

extension Thing {
    /// Its symbol on the tint of its section.
    func tile(_ side: CGFloat = 28) -> KitTile { KitTile(Theme.symbol(self), Theme.colour(section), side: side) }
    /// What its row says it is worth: what comes back, or what it takes when nothing would.
    var weight: Int64 { stays == nil && gives > 0 ? gives : disk }
}

/// Slanted lines, for what is ticked to go.
struct Stripes: Shape {
    var gap: CGFloat = 8
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += gap
        }
        return p
    }
}
