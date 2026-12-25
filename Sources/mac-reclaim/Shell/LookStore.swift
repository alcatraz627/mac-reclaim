import ClaudeMacKit
import SwiftUI

/// Light or dark, and the text size, kept between launches.
@MainActor
final class LookStore: ObservableObject {
    static let sizes: [SettingsKit.Size] = [.small, .medium, .large]
    static let lookKey = "look", sizeKey = "textSize"

    @Published var look: SettingsKit.Look { didSet { defaults.set(look.rawValue, forKey: Self.lookKey); look.apply() } }
    @Published var size: SettingsKit.Size {
        willSet { Theme.size = newValue }    // before SwiftUI draws anything with it
        didSet { defaults.set(size.rawValue, forKey: Self.sizeKey) }
    }
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        look = defaults.string(forKey: Self.lookKey).flatMap(SettingsKit.Look.init) ?? .system
        let kept = defaults.string(forKey: Self.sizeKey).flatMap(SettingsKit.Size.init) ?? .medium
        size = Self.sizes.contains(kept) ? kept : .medium
        Theme.size = size
    }

    /// ⌘+ and ⌘−, stopping at either end.
    func step(_ by: Int) {
        let at = Self.sizes.firstIndex(of: size) ?? 1
        size = Self.sizes[min(max(at + by, 0), Self.sizes.count - 1)]
    }
}
