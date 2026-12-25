import AppKit
import SwiftUI

/// The system's search box. Arrows and Return go on moving the list while words are typed, and
/// Escape clears the words first and leaves the box second.
struct SearchField: NSViewRepresentable {
    @ObservedObject var store: Store

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        let store: Store
        init(_ store: Store) { self.store = store }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSSearchField else { return }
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
                    else { textView.string = ""; (control as? NSSearchField)?.stringValue = ""; store.query = "" }
                default: return false
                }
                return true
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(store) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.delegate = context.coordinator
        field.placeholderString = "Search"
        field.setAccessibilityLabel("Search")
        store.focusSearch = { [weak field] in field?.window?.makeFirstResponder(field) }
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        if field.stringValue != store.query { field.stringValue = store.query }
        field.font = .systemFont(ofSize: 12.5.ft)
        field.controlSize = Theme.size == .small ? .small : Theme.size == .large ? .large : .regular
    }
}
