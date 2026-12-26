import AppKit
import ClaudeMacKit
import SwiftUI

/// The search box, in the kit's well. Arrows and Return go on moving the list while words are
/// typed, and Escape clears the words first and leaves the box second.
struct SearchField: View {
    @ObservedObject var store: Store
    @State private var lit = false
    var body: some View {
        HStack(spacing: 6.pt) {
            Image(systemName: "magnifyingglass").font(Theme.font(12, .medium)).foregroundStyle(lit ? Paint.ink2 : Paint.ink3)
            SearchText(store: store, lit: $lit)
            if !store.query.isEmpty {
                Button { store.query = "" } label: { Image(systemName: "xmark.circle.fill").font(Theme.font(12)).foregroundStyle(Paint.ink3) }
                    .buttonStyle(.plain).help("Clear the search").accessibilityLabel("Clear the search")
            } else if !lit {
                Text("⌘F").font(Theme.font(11)).foregroundStyle(Paint.ink3)
            }
        }
        .padding(.leading, 9.pt).padding(.trailing, 8.pt)
        .modifier(KitWell(lit: lit, height: 28))
        .contentShape(Rectangle())
        .onTapGesture { store.focusSearch() }
    }
}

private struct SearchText: NSViewRepresentable {
    @ObservedObject var store: Store
    @Binding var lit: Bool

    /// Says when it has the keyboard, which AppKit tells only the view itself.
    final class Field: NSTextField {
        var taken: (Bool) -> Void = { _ in }
        override func becomeFirstResponder() -> Bool {
            let ok = super.becomeFirstResponder()
            if ok { taken(true) }
            return ok
        }
        override func textDidEndEditing(_ note: Notification) { super.textDidEndEditing(note); taken(false) }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        let store: Store
        init(_ store: Store) { self.store = store }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return }
            MainActor.assumeIsolated { store.query = field.stringValue }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            MainActor.assumeIsolated {
                switch selector {
                case #selector(NSResponder.moveDown(_:)): store.move(1)
                case #selector(NSResponder.moveUp(_:)): store.move(-1)
                case #selector(NSResponder.insertNewline(_:)): store.right(); control.window?.makeFirstResponder(nil)
                // Tab hands the keyboard to the list, with the words still in the box.
                case #selector(NSResponder.insertTab(_:)): control.window?.makeFirstResponder(nil)
                case #selector(NSResponder.cancelOperation(_:)):
                    if textView.string.isEmpty { control.window?.makeFirstResponder(nil) }
                    else { textView.string = ""; (control as? NSTextField)?.stringValue = ""; store.query = "" }
                default: return false
                }
                return true
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(store) }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        (field.isBordered, field.drawsBackground, field.focusRingType) = (false, false, .none)
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.lineBreakMode = .byTruncatingTail
        field.setAccessibilityLabel("Search")
        field.taken = { on in DispatchQueue.main.async { lit = on } }
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        store.focusSearch = { [weak field] in field?.window?.makeFirstResponder(field) }
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        if field.stringValue != store.query { field.stringValue = store.query }
        let font = NSFont.systemFont(ofSize: 13.ft)
        field.font = font
        field.textColor = NSColor(Paint.ink)
        field.placeholderAttributedString = NSAttributedString(string: "Search", attributes: [.font: font, .foregroundColor: NSColor(Paint.ink3)])
    }
}
