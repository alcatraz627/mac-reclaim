import AppKit

/// Every key, once: what answers it and how the Keys card names it. The app's key monitor and the
/// rehearsal both go through `handle`, so what is listed is what works.
@MainActor
enum KeyMap {
    struct Entry {
        let title: String, keys: String
    }

    static let listed: [Entry] = [
        .init(title: "Move", keys: "↑ ↓ or J K"),
        .init(title: "Go inside, come back", keys: "→ ←"),
        .init(title: "Search", keys: "⌘F or /"),
        .init(title: "Cleared, and back", keys: "⌘L"),
        .init(title: "Tick", keys: "Space"),
        .init(title: "Make room: safe, 50 GB, 100 GB", keys: "⌘1 ⌘2 ⌘3"),
        .init(title: "Clear what is ticked", keys: "⌘Return"),
        .init(title: "Confirm", keys: "⌘Return"),
        .init(title: "Show in Finder", keys: "⌘O"),
        .init(title: "Quick Look", keys: "⌘Y"),
        .init(title: "Copy its command", keys: "⌘C"),
        .init(title: "Scan again", keys: "⌘R"),
        .init(title: "Text size", keys: "⌘+ ⌘− ⌘0"),
        .init(title: "Settings", keys: "⌘,"),
        .init(title: "Keys", keys: "⌘/"),
        .init(title: "Back one step", keys: "Esc"),
        .init(title: "Close, quit", keys: "⌘W ⌘Q"),
    ]

    /// The same, by what a person is doing.
    static let groups: [(String, [Entry])] = [("The list", Array(listed[0...3])), ("Clearing", Array(listed[4...7])), ("One thing", Array(listed[8...10])), ("The window", Array(listed[11...]))]

    private enum Code: UInt16 { case ret = 36, tab = 48, space = 49, delete = 51, esc = 53, left = 123, right = 124, down = 125, up = 126 }

    /// True when the key was used here. `typing` is true while the search box has the keyboard.
    static func handle(_ event: NSEvent, store: Store, look: LookStore, typing: Bool) -> Bool {
        let command = event.modifierFlags.contains(.command)
        let code = Code(rawValue: event.keyCode)
        let letter = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // A key held down is one press: it must never ask and then answer.
        if event.isARepeat, command && code == .ret || code == .space && !typing { return true }

        // While a card is up, only its own keys and the app's work.
        if let plan = store.asking {
            if code == .esc { store.asking = nil; return true }
            if command && code == .ret { store.confirm(); return true }
            if command && letter == "c" { store.copy(plan.shown); return true }
            return !command
        }
        if store.overlay != nil {
            if typing { return false }    // the search box of Settings
            if code == .esc { store.overlay = nil; return true }
            if command && (letter == "," || letter == "/") { store.overlay = nil; return true }
            return !command
        }

        if command {
            if code == .ret { store.ask(); return true }
            switch letter {
            case "f", "k": store.focusSearch()
            case "l": store.page = store.page == .now ? .past : .now
            case "r": if !store.busy { store.scan() }
            case "o": if let thing = store.current { store.show(thing) }
            case "y": if let path = store.current?.path { store.preview(URL(fileURLWithPath: path)) }
            case "c": guard !typing, let thing = store.current, let text = store.command(thing) else { return false }; store.copy(text)
            case ",": store.overlay = .settings
            case "/": store.overlay = .keys
            case "=", "+": look.step(1)
            case "-": look.step(-1)
            case "0": look.size = .medium
            case "1", "2", "3": store.want(Theme.goals[Int(letter)! - 1].1)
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
        case .right, .ret: store.right()
        case .space: store.toggleCurrent()
        case .esc:
            if !store.query.isEmpty { store.query = "" }
            else if store.receipt != nil { store.receipt = nil }
            else if store.page == .past { store.page = .now }
            else if store.left() {}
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
