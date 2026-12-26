import AppKit
import ClaudeMacKit
import SwiftUI

/// Settings, in the window's own place: the family's sidebar and banner, and a page for each part.
struct SettingsRoom: View {
    @ObservedObject var store: Store
    @ObservedObject var look: LookStore
    @State private var page: String

    init(store: Store, look: LookStore) {
        (self.store, self.look) = (store, look)
        _page = State(initialValue: store.overlay == .keys ? "keys" : Self.start)
        Self.start = "general"
    }
    /// The page it opens on once, for the pictures.
    static var start = "general"

    static let pages: [SettingsKit.Page] = [
        .init("general", "General", "gearshape.fill", .gray),
        .init("keys", "Keys", "keyboard.fill", .indigo),
        .init("about", "About", "info.circle.fill", .blue),
    ]
    static let search = SettingsKit.Search([
        .init("idle", "Untouched", page: "general", words: "old unused months stale"),
        .init("access", "Full Disk Access", page: "general", words: "permission privacy folders closed"),
        .init("command", "zreclaim", page: "general", words: "terminal version path copy"),
        .init("keys", "Keys", page: "keys", words: "shortcut keyboard"),
    ], pages: pages)

    static let facts = SettingsKit.Facts(
        name: "mac-reclaim", line: "What fills this Mac, and what can go",
        version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev",
        repo: URL(string: "https://github.com/alcatraz627/mac-reclaim")!,
        places: [.init("App", "app", Bundle.main.bundlePath),
                 .init("Command", "terminal", "~/.claude/scripts/zreclaim"),
                 .init("Settings", "gearshape", "~/Library/Preferences/dev.mac-reclaim.window.plist")])

    var body: some View {
        SettingsKit.Shell(Self.facts, pages: Self.pages, chosen: $page, look: $look.look, size: $look.size, search: Self.search,
                          icon: { LiveIcon(store: store) }, back: { SweepBanner(busy: store.busy) }) { id in
            switch id {
            case "about":
                SettingsKit.About(Self.facts, icon: { LiveIcon(store: store) }, back: { SweepBanner(busy: store.busy) }, checker: { EmptyView() })
            case "keys": sheet { keys }
            default: sheet { general }
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { store.overlay = nil } label: { Text("Done") }.buttonStyle(KitButton(.soft)).help("esc").padding(.top, 13.pt).padding(.trailing, 16.pt)
        }
        .background(Paint.ground)
    }

    private func sheet<C: View>(@ViewBuilder _ inside: () -> C) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20.pt) { inside() }
                .padding(.horizontal, 20.pt).padding(.top, 14.pt).padding(.bottom, 24.pt)
                .frame(maxWidth: 680.pt, alignment: .topLeading).frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        KitSettings("Counted as old") {
            KitSetting("Untouched", note: "Ticked together in one press") {
                KitSegments([("1 month", nil, 1), ("3 months", nil, 3), ("6 months", nil, 6)], chosen: store.idle) { store.idle = $0 }
            }
            .setting("idle")
            idleShare
        }
        access
        command
    }

    /// What the choice above picks out on this Mac.
    private var idleShare: some View {
        let all = store.things.filter { $0.section == .call }.flatMap(\.takes), old = all.filter { $0.unused(days: store.idleDays) }
        let sum = old.reduce(Int64(0)) { $0 + $1.gives }, whole = max(all.reduce(Int64(0)) { $0 + $1.gives }, 1)
        return HStack(spacing: 12.pt) {
            KitBar(Double(sum) / Double(whole), Theme.fill(.call), height: 6)
            Text("\(Words.count(old.count, "thing")), \(Words.room(sum)) of \(Words.room(whole))").font(Theme.font(12)).foregroundStyle(Paint.ink2).monospacedDigit().fixedSize()
        }
        .padding(.horizontal, 14.pt).frame(height: 40.pt)
        .animation(KitMotion.slow, value: sum)
    }

    // MARK: Access

    @ViewBuilder private var access: some View {
        let unseen = store.report?.unseen ?? [], known = store.report != nil, all = known && unseen.isEmpty
        HStack(spacing: 14.pt) {
            KitTile(all ? "checkmark.shield" : known ? "lock.shield" : "questionmark", all ? Paint.green : known ? Paint.amber : Paint.slate, side: 46)
            VStack(alignment: .leading, spacing: 3.pt) {
                Text(all ? "Every folder was looked at" : known ? "\(Words.count(unseen.count, "place")) not looked at" : "Not scanned yet").font(Theme.font(16, .semibold)).foregroundStyle(Paint.ink)
                Text("Some folders need Full Disk Access").font(Theme.font(12.5)).foregroundStyle(Paint.ink2)
            }
            Spacer(minLength: 8.pt)
            Button { store.reveal(Theme.fullDiskAccess) } label: { Label("Privacy settings", systemImage: "arrow.up.forward.app") }.buttonStyle(KitButton(all ? .soft : .main))
        }
        .padding(16.pt).modifier(KitCard()).setting("access")
        if !unseen.isEmpty {
            KitSettings("Not looked at") {
                ForEach(unseen.prefix(40), id: \.path) { place in
                    HStack(spacing: 9.pt) {
                        Image(systemName: "lock").font(Theme.font(11, .medium)).foregroundStyle(Paint.amber).frame(width: 16.pt)
                        Text(Words.short(place.path, home: store.report?.home ?? NSHomeDirectory())).font(Theme.font(12.5)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14.pt).frame(height: 32.pt)
                }
                if unseen.count > 40 { Text("\(unseen.count - 40) more").font(Theme.font(12)).foregroundStyle(Paint.ink3).padding(.horizontal, 14.pt).frame(height: 30.pt) }
            }
        }
    }

    // MARK: Command

    @ViewBuilder private var command: some View {
        KitSettings {
            HStack(spacing: 12.pt) {
                KitTile("terminal", store.runner.path.isEmpty ? Paint.bad : Paint.green, side: 34)
                VStack(alignment: .leading, spacing: 2.pt) {
                    Text(store.runner.path.isEmpty ? "zreclaim is not installed" : "zreclaim \(store.version)").font(Theme.font(14, .semibold)).foregroundStyle(Paint.ink)
                    Text(Words.short(store.runner.path, home: NSHomeDirectory())).font(Theme.font(12)).foregroundStyle(Paint.ink3).textSelection(.enabled)
                }
                Spacer(minLength: 0)
                if let report = store.report { Text("Scanned \(Words.ago(report.scannedAt))").font(Theme.font(12)).foregroundStyle(Paint.ink2).help(Words.exact(report.scannedAt)) }
            }
            .padding(.horizontal, 14.pt).frame(height: 60.pt)
        }
        .setting("command")
        VStack(alignment: .leading, spacing: 8.pt) {
            KitHead("In a terminal").padding(.leading, 2.pt)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10.pt), GridItem(.flexible())], spacing: 10.pt) {
                ForEach([("What could go", "zreclaim home"), ("Inside a folder", "zreclaim look ~/Movies"), ("Waiting in the Trash", "zreclaim trashed"), ("Past clears", "zreclaim history")], id: \.1) { what, line in
                    KitCommandBox(line, copy: store.copy).help(what)
                }
            }
        }
    }

    // MARK: Keys

    @ViewBuilder private var keys: some View {
        ForEach(KeyMap.groups, id: \.0) { name, entries in
            KitSettings(name) {
                ForEach(entries, id: \.title) { entry in
                    HStack {
                        Text(entry.title).font(Theme.font(13)).foregroundStyle(Paint.ink)
                        Spacer(minLength: 8.pt)
                        HStack(spacing: 4.pt) {
                            ForEach(Array(entry.keys.split(separator: " ").enumerated()), id: \.offset) { _, key in
                                if key == "–" || key == "or" { Text(key).font(Theme.font(12)).foregroundStyle(Paint.ink3) } else { KitKey(String(key)) }
                            }
                        }
                    }
                    .padding(.horizontal, 14.pt).frame(height: 36.pt)
                }
            }
        }
        .setting("keys")
    }
}

/// The picture behind the app's name: specks in the disk's own colours, and a sweep that takes them
/// as it passes. They come back, a few at a time, and gather where the pointer is.
struct SweepBanner: NSViewRepresentable {
    let busy: Bool
    func makeNSView(context: Context) -> SweepView { SweepView() }
    func updateNSView(_ v: SweepView, context: Context) { v.show(busy: busy) }
}

final class SweepView: SettingsKit.BannerView {
    /// The outer layer answers the pointer, the inner one comes and goes.
    private let specks = (0..<54).map { _ in (holder: CALayer(), speck: CALayer()) }
    private let sweep = CAGradientLayer()
    private var busy = false

    override init() {
        super.init()
        for s in specks { stage.addSublayer(s.holder); s.holder.addSublayer(s.speck) }
        stage.addSublayer(sweep)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(busy b: Bool) {
        guard b != busy else { return }
        busy = b
        refresh(restart: true)
    }

    /// A loose grid, each speck a little off its place, the same every time.
    private func spot(_ i: Int) -> (x: CGFloat, y: CGFloat, side: CGFloat) {
        let columns = 18, off = CGFloat((i * 7919) % 100) / 100, up = CGFloat((i * 104_729) % 100) / 100
        return ((CGFloat(i % columns) + 0.2 + off * 0.6) / CGFloat(columns), (CGFloat(i / columns) + 0.2 + up * 0.6) / 3, 3.5 + CGFloat((i * 31) % 5))
    }

    override func place() {
        let colours = [Theme.fill(.safe), Theme.fill(.call), Theme.fill(.yours), Theme.fill(.stays)].map(NSColor.init)
        let w = bounds.width, h = bounds.height
        for (i, s) in specks.enumerated() {
            let p = spot(i)
            s.holder.frame = bounds
            s.speck.bounds = CGRect(x: 0, y: 0, width: p.side, height: p.side)
            s.speck.cornerRadius = p.side * 0.3
            s.speck.position = CGPoint(x: p.x * w, y: p.y * h)
            s.speck.backgroundColor = colours[(i * 5 + i / 7) % 4].withAlphaComponent(0.42).cgColor
        }
        let light = NSColor(Theme.fill(.safe))
        sweep.bounds = CGRect(x: 0, y: 0, width: 46, height: h)
        sweep.position = CGPoint(x: -60, y: h / 2)
        (sweep.startPoint, sweep.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        sweep.colors = [light.withAlphaComponent(0).cgColor, light.withAlphaComponent(0.26).cgColor, light.withAlphaComponent(0).cgColor]
        sweep.locations = [0, 0.85, 1]
    }

    override func move() {
        let pace = busy ? 3.0 : 14.0, w = bounds.width
        let across = CAKeyframeAnimation(keyPath: "position.x")
        (across.values, across.keyTimes, across.duration, across.repeatCount) = ([-30, w + 30, w + 30], [0, 0.42, 1], pace, .infinity)
        sweep.add(across, forKey: "sweep")
        for (i, s) in specks.enumerated() {
            // Gone as the sweep reaches it, back in its own time.
            let hit = Double(spot(i).x) * 0.40 + 0.01, back = 0.55 + Double((i * 13) % 40) / 100
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            (fade.values, fade.keyTimes) = ([1, 1, 0, 0, 1, 1], [0, NSNumber(value: hit), NSNumber(value: hit + 0.03), NSNumber(value: back), NSNumber(value: min(back + 0.06, 0.999)), 1])
            (fade.duration, fade.repeatCount) = (pace, .infinity)
            s.speck.add(fade, forKey: "fade")
        }
    }

    override func pointer(at point: CGPoint?) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.5)
        for s in specks {
            var near = CGPoint.zero
            if let point {
                let dx = point.x - s.speck.position.x, dy = point.y - s.speck.position.y, far = hypot(dx, dy), reach = bounds.height * 1.2
                if far < reach { let pull = 0.55 * (1 - far / reach) + 0.1; near = CGPoint(x: dx * pull, y: dy * pull) }
            }
            s.holder.transform = CATransform3DMakeTranslation(near.x, near.y, 0)
        }
        CATransaction.commit()
    }
}
