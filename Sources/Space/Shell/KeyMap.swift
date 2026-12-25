import AppKit

/// Every key, once: what answers it and how the Keys card names it. The app's key monitor and the
/// rehearsal both go through `handle`, so what is listed is what works.
@MainActor
enum KeyMap {
    struct Entry {
        let title: String, keys: String
    }

    static let listed: [Entry] = [
        .init(title: "Move", keys: "↑ ↓  j k"),
        .init(title: "Open, close", keys: "→ ←"),
        .init(title: "Open a kind, show an item", keys: "Return"),
        .init(title: "Tick an item", keys: "Space"),
        .init(title: "Clear the selected row", keys: "⌘⌫"),
        .init(title: "Confirm a clear", keys: "⌘Return"),
        .init(title: "Show in Finder", keys: "⌘O"),
        .init(title: "Quick Look", keys: "⌘Y"),
        .init(title: "Copy its command", keys: "⌘C"),
        .init(title: "Search", keys: "⌘F  ⌘K  /"),
        .init(title: "Back to the list from search", keys: "Tab"),
        .init(title: "Jump to a group", keys: "⌘1 – ⌘5"),
        .init(title: "Scan again", keys: "⌘R"),
        .init(title: "Text size", keys: "⌘+ ⌘− ⌘0"),
        .init(title: "Settings", keys: "⌘,"),
        .init(title: "Keys", keys: "⌘/"),
        .init(title: "Back one step", keys: "esc"),
        .init(title: "Close, quit", keys: "⌘W ⌘Q"),
    ]

    private enum Code: UInt16 { case ret = 36, tab = 48, space = 49, delete = 51, esc = 53, left = 123, right = 124, down = 125, up = 126 }

    /// True when the key was used here. `typing` is true while the search box has the keyboard.
    static func handle(_ event: NSEvent, store: Store, look: LookStore, typing: Bool) -> Bool {
        let command = event.modifierFlags.contains(.command)
        let code = Code(rawValue: event.keyCode)
        let letter = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // While a card is up, only its own keys and the app's work.
        if store.plan != nil {
            if code == .esc { store.plan = nil; return true }
            if command && code == .ret { store.confirm(); return true }
            if command && letter == "c" { store.copy(store.plan?.shown ?? ""); return true }
            return !command
        }
        if store.overlay != nil {
            if code == .esc { store.overlay = nil; return true }
            if command && (letter == "," || letter == "/") { store.overlay = nil; return true }
            return !command
        }

        if command {
            if code == .delete { if !typing { store.ask(store.planForSelection()); return true }; return false }
            switch letter {
            case "f", "k", "l": store.focusSearch()
            case "r": store.scan()
            case "o": if let url = store.url(store.selectedRow) { store.reveal(url) }
            case "y": if let url = store.url(store.selectedRow) { store.preview(url) }
            case "c": guard !typing, let text = store.commandForSelection() else { return false }; store.copy(text)
            case ",": store.overlay = .settings
            case "/": store.overlay = .keys
            case "=", "+": look.step(1)
            case "-": look.step(-1)
            case "0": look.size = .medium
            case "1", "2", "3", "4", "5": store.jump(toGroup: Int(letter)! - 1)
            default: return false
            }
            return true
        }

        // The search box keeps its own keys; it hands arrows, Return and Escape back itself.
        if typing { return false }

        switch code {
        case .up: store.move(-1)
        case .down: store.move(1)
        case .left: store.left()
        case .right: store.right()
        case .ret: store.activate()
        case .space: store.toggle()
        case .esc:
            if store.outcome != nil { store.outcome = nil }
            else if !store.query.isEmpty { store.query = "" }
            else if store.scanStarted != nil { store.stopScan() }
            else { return false }
        default:
            switch letter {
            case "j": store.move(1)
            case "k": store.move(-1)
            case "/": store.focusSearch()
            case "?": store.overlay = .keys
            case ",": store.overlay = .settings
            default: return false
            }
        }
        return true
    }
}
