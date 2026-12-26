import AppKit
import ClaudeMacKit
import QuickLookUI
import SwiftUI

/// The window, its menu and keys, Finder and Quick Look, and leaving without stopping a clear half way.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, @preconcurrency QLPreviewPanelDataSource {
    let store: Store
    let look = LookStore()
    private var window: NSWindow?
    private var monitor: Any?
    private var previewing: URL?

    override init() {
        store = Store(runner: Zreclaim(path: Zreclaim.find() ?? ""))
        super.init()
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        AppMenu.install(appName: "mac-reclaim", settings: (self, #selector(openSettings)), menus: [("Disk", menu())])
        look.look.apply()
        store.reveal = { [weak self] url in self?.reveal(url) }
        store.find = { NSWorkspace.shared.showSearchResults(forQueryString: $0) }
        store.preview = { [weak self] url in self?.quickLook(url) }
        store.copy = { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        let window = Self.makeWindow(store: store, look: look)
        window.delegate = self
        window.setFrameAutosaveName("room")
        DockPresence.decorate(window)
        self.window = window
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            nonisolated(unsafe) let pressed = event
            let used = MainActor.assumeIsolated { () -> Bool in
                guard let self, pressed.window === self.window else { return false }
                let typing = self.window?.firstResponder is NSTextView
                return KeyMap.handle(pressed, store: self.store, look: self.look, typing: typing)
            }
            return used ? nil : event
        }
        SingleInstance.whenAsked { [weak self] in self?.show() }
        show()
        store.open()
    }

    /// The window, also used out of sight by the pictures and rehearsals.
    static func makeWindow(store: Store, look: LookStore, size: NSSize = NSSize(width: 1060, height: 720), stage: Bool = false) -> NSWindow {
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        Paint.app = Paint.blue
        SettingsKit.paint = (Paint.ground, Paint.side, Paint.solid(Paint.blue))
        let window: NSWindow = stage
            ? KitRehearsal.Stage(contentRect: NSRect(origin: NSPoint(x: 60, y: 60), size: size), styleMask: style, backing: .buffered, defer: false)
            : NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: false)
        window.title = "mac-reclaim"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: RootView(store: store, look: look))
        host.sizingOptions = []
        window.contentViewController = host
        window.setContentSize(size)
        window.contentMinSize = NSSize(width: 860, height: 560)
        if !stage { window.center() }
        return window
    }

    private func show() {
        guard let window else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)    // the list, not the search box, has the keyboard
    }

    private func menu() -> [NSMenuItem] {
        func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            return item
        }
        return [item("Scan Again", #selector(scan), "r"), item("Search", #selector(search), "f"),
                .separator(), item("Keys", #selector(openKeys), "/")]
    }

    @objc private func scan() { store.scan() }
    @objc private func search() { store.focusSearch() }
    @objc private func openKeys() { store.overlay = .keys }
    @objc func openSettings() { show(); store.overlay = .settings }

    private func reveal(_ url: URL) {
        if url.scheme != "file" { NSWorkspace.shared.open(url); return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: Quick Look

    private func quickLook(_ url: URL) {
        previewing = url
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible { panel.reloadData() } else { panel.makeKeyAndOrderFront(nil) }
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = self }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {}
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previewing == nil ? 0 : 1 }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { previewing as NSURL? }

    // MARK: Leaving

    /// Closing the window quits: nothing of mac-reclaim runs when it is shut.
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    /// A clear runs to its end before the app leaves; a scan is stopped, with everything it started.
    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        store.leaving { NSApp.reply(toApplicationShouldTerminate: true) } ? .terminateLater : .terminateNow
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return false
    }
}
