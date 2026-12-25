import ClaudeMacKit
import SwiftUI

/// The one screen: the disk at the top, the groups below it, and what was not looked at at the foot.
struct RootView: View {
    @ObservedObject var store: Store
    @ObservedObject var look: LookStore

    var body: some View {
        Group {
            switch store.phase {
            case .missing: Notice(symbol: "terminal", title: "zreclaim not installed", detail: "Expected at ~/.local/bin/zreclaim", command: "zcmd install", store: store)
            case .incompatible(let why): Notice(symbol: "arrow.up.circle", title: why, detail: store.runner.path, command: "zreclaim -V", store: store)
            case .failed(let why) where store.report == nil:
                Notice(symbol: "exclamationmark.triangle", title: "Could not scan", detail: why, store: store, retry: true)
            default: main
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay { overlays }
        .id(look.size)    // every view is made again at a new size
    }

    private var main: some View {
        VStack(spacing: 0) {
            Header(store: store)
            Divider()
            ListView(store: store).background(Color(nsColor: .controlBackgroundColor))
            if store.clearing != nil || store.outcome != nil { Banner(store: store) }
            Divider()
            Footer(store: store)
        }
    }

    @ViewBuilder private var overlays: some View {
        if store.plan != nil || store.overlay != nil {
            ZStack {
                Color.black.opacity(0.32).ignoresSafeArea().onTapGesture { store.plan = nil; store.overlay = nil }
                if let plan = store.plan { ConfirmCard(store: store, plan: plan) }
                else if store.overlay == .settings { SettingsCard(store: store, look: look) }
                else { KeysCard(store: store) }
            }
            .transition(.opacity)
        }
    }
}

/// A screen that stands in for the disk when it cannot be read.
struct Notice: View {
    let symbol: String, title: String, detail: String
    var command: String?
    @ObservedObject var store: Store
    var retry = false
    var body: some View {
        VStack(spacing: 12.pt) {
            Image(systemName: symbol).font(.system(size: 40.ft, weight: .light)).foregroundStyle(.secondary)
            Text(title).font(Theme.font(18, .semibold))
            Text(detail).font(Theme.font(12.5)).foregroundStyle(.secondary).multilineTextAlignment(.center).textSelection(.enabled)
            if let command { CommandBox(text: command, copy: store.copy).frame(width: 340.pt) }
            if retry {
                Button { store.scan() } label: { Label("Scan again", systemImage: "arrow.clockwise") }.buttonStyle(QuietButton(rest: 0.14))
            }
        }
        .padding(30.pt)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: The header

struct Header: View {
    @ObservedObject var store: Store

    var body: some View {
        HStack(alignment: .center, spacing: 24.pt) {
            Platter(store: store, diameter: 214.pt)
            VStack(alignment: .leading, spacing: 10.pt) {
                figures
                legend
            }
            .frame(maxWidth: 330.pt, alignment: .leading)
            Spacer(minLength: 0)
            controls
        }
        .padding(.horizontal, 20.pt)
        .padding(.top, 6.pt)
        .padding(.bottom, 14.pt)
        .background(VisualEffect(material: .headerView).ignoresSafeArea(edges: .top))
    }

    private var controls: some View {
        VStack(alignment: .trailing, spacing: 10.pt) {
            SearchField(store: store).frame(minWidth: 130.pt, maxWidth: 200.pt)
            if store.scanStarted != nil {
                Button { store.stopScan() } label: { Label("Stop", systemImage: "stop.circle") }
                    .buttonStyle(QuietButton(tint: Theme.warn, rest: 0.14))
                    .help("Stop the scan")
            } else {
                Button { store.scan() } label: { Label("Scan", systemImage: "arrow.clockwise") }
                    .buttonStyle(QuietButton(rest: 0.14))
                    .disabled(store.clearing != nil)
                    .help(store.clearing != nil ? "After the clear" : "Scan the disk again (⌘R)")
            }
        }
        .frame(maxHeight: 214.pt, alignment: .top)
    }

    private var figures: some View {
        VStack(alignment: .leading, spacing: 1.pt) {
            if let report = store.report {
                HStack(alignment: .firstTextBaseline, spacing: 8.pt) {
                    Text(Words.bytes(report.freeBytes)).font(Theme.font(34, .bold)).monospacedDigit()
                    Text("free of \(Words.bytes(report.diskBytes))").font(Theme.font(13)).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                age(report)
            } else {
                Text("Reading").font(Theme.font(22, .semibold)).foregroundStyle(.secondary)
            }
        }
    }

    private func age(_ report: Contract.Result) -> some View {
        let from = report.by == "Space" ? "" : report.by == "terminal" ? " \u{00B7} from Terminal" : " \u{00B7} from \(report.by)"
        let text: String
        switch store.phase {
        case .scanning: text = store.stale.isEmpty ? "Scanning" : "Scanning \u{00B7} last figures dimmed"
        default: text = "Scanned \(Words.ago(report.scannedAt))\(from)"
        }
        return Text(text).font(Theme.font(11.5)).foregroundStyle(.secondary).help(Words.exact(report.scannedAt))
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 1.pt) {
            ForEach(Array(store.groups.enumerated()), id: \.element.id) { n, group in
                if !store.kinds(in: group.id).isEmpty || store.scanStarted != nil {
                    LegendRow(colour: Theme.colour(group: group.id), name: group.name,
                              bytes: store.kinds(in: group.id).isEmpty ? nil : group.bytes, key: n + 1) {
                        store.select(Row.groupID(group.id))
                    }
                }
            }
            if let report = store.report, let outside = Platter.slices(report).first(where: { $0.id == "outside" }) {
                LegendRow(colour: Theme.outside, name: store.scanStarted != nil ? "Not measured yet" : "Not measured", bytes: outside.bytes, key: nil, action: nil)
                    .help("System, apps and what macOS would not show")
            }
        }
    }
}

private struct LegendRow: View {
    let colour: Color, name: String
    let bytes: Int64?
    let key: Int?
    let action: (() -> Void)?
    @State private var over = false

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: 8.pt) {
                RoundedRectangle(cornerRadius: 3.pt).fill(colour).frame(width: 10.pt, height: 10.pt)
                Text(name).font(Theme.font(12.5)).lineLimit(1)
                Spacer(minLength: 8.pt)
                Text(bytes.map { Words.bytes($0) } ?? "\u{2013}").font(Theme.font(12.5, .medium)).monospacedDigit()
            }
            .padding(.horizontal, 6.pt).padding(.vertical, 2.pt)
            .background(RoundedRectangle(cornerRadius: 5.pt).fill(Color.primary.opacity(over && action != nil ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .frame(maxWidth: 300.pt)
        .onHover { over = $0 }
        .help(key.map { "Jump to \(name) (⌘\($0))" } ?? "")
    }
}

// MARK: The foot

private struct Footer: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 10.pt) {
            if let unseen = store.report?.unseen, !unseen.isEmpty {
                Image(systemName: "eye.slash").foregroundStyle(Theme.warn)
                Text("Not looked at \u{00B7} \(Words.count(unseen.count, "place"))")
                    .font(Theme.font(11.5)).foregroundStyle(.secondary)
                    .help(unseen.prefix(8).map { Words.short($0.path, home: store.report?.home ?? "") }.joined(separator: "\n"))
                Button { store.reveal(Footer.fullDiskAccess) } label: { Label("Full Disk Access", systemImage: "lock.open") }
                    .buttonStyle(QuietButton(rest: 0))
                    .help("Open Privacy settings")
            }
            if let errors = store.report?.errors, !errors.isEmpty {
                Chip(text: Words.count(errors.count, "rule failed", "rules failed"), tint: Theme.danger, symbol: "exclamationmark.triangle")
                    .help(errors.map { "\($0.kind): \($0.message)" }.joined(separator: "\n"))
            }
            if case .failed(let why) = store.phase {
                Chip(text: "Scan failed", tint: Theme.danger, symbol: "exclamationmark.triangle").help(why)
                Text(why).font(Theme.font(11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8.pt)
            Button { store.overlay = .keys } label: { Text("⌘/ Keys") }.buttonStyle(QuietButton(tint: .secondary))
            Button { store.overlay = .settings } label: { Image(systemName: "gearshape") }
                .buttonStyle(QuietButton(tint: .secondary))
                .help("Settings (⌘,)").accessibilityLabel("Settings")
        }
        .padding(.horizontal, 14.pt)
        .frame(height: 34.pt)
    }

    static let fullDiskAccess = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
}
