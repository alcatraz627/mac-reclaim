import ClaudeMacKit
import SwiftUI

/// The one screen: how much is free, what could go on the left, the picked thing on the right,
/// and one total with one Clear at the foot.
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
        .background(Theme.window)
        .overlay { overlays }
        .ignoresSafeArea()
        .id(look.size)    // every view is made again at a new size
    }

    private var main: some View {
        VStack(spacing: 0) {
            Bar(store: store)
            Room(store: store)
            Divider()
            GeometryReader { space in
                HStack(spacing: 0) {
                    Group { if store.page == .past { PastList(store: store) } else { ThingList(store: store) } }
                        .frame(width: max(space.size.width * 0.53, 400))
                    Divider()
                    Group { if store.page == .past { WaitingPane(store: store) } else { Pane(store: store) } }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.side)
                }
            }
            Divider()
            Foot(store: store)
        }
    }

    @ViewBuilder private var overlays: some View {
        if store.asking != nil || store.overlay != nil {
            ZStack(alignment: store.asking != nil ? .bottomTrailing : .center) {
                Color.black.opacity(0.32).onTapGesture { store.asking = nil; store.overlay = nil }
                if let plan = store.asking { AskCard(store: store, plan: plan) }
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

// MARK: The top

private struct Bar: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 10.pt) {
            Segments(options: [("On this Mac", Store.Page.now), ("Cleared", .past)], chosen: store.page) { store.page = $0 }
            Spacer(minLength: 8.pt)
            SearchField(store: store).frame(minWidth: 120.pt, maxWidth: 210.pt)
            if let started = store.scanStarted {
                Button { store.stopScan() } label: {
                    TimelineView(.periodic(from: started, by: 1)) { tick in
                        Label("Stop  \(max(Int(tick.date.timeIntervalSince(started)), 0)) s", systemImage: "stop.circle").monospacedDigit()
                    }
                }
                .buttonStyle(QuietButton(tint: Theme.warn, rest: 0.14)).help("Stop the scan")
            } else {
                Button { store.scan() } label: { Label("Scan", systemImage: "arrow.clockwise") }
                    .buttonStyle(QuietButton(tint: .primary)).disabled(store.busy)
                    .help(store.report.map { "Scanned \(Words.ago($0.scannedAt)) (⌘R)" } ?? "Scan (⌘R)")
            }
            Button { store.overlay = .settings } label: { Image(systemName: "gearshape") }
                .buttonStyle(QuietButton(tint: .secondary)).help("Settings (⌘,)").accessibilityLabel("Settings")
        }
        .padding(.leading, 84)    // clear of the three window buttons
        .padding(.trailing, 12.pt)
        .frame(height: 44.pt)
    }
}

/// A few choices side by side, one of them lit.
struct Segments<Value: Equatable>: View {
    let options: [(String, Value)]
    let chosen: Value?
    let pick: (Value) -> Void
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.0) { name, value in
                Button { pick(value) } label: {
                    Text(name).font(Theme.font(12.5, chosen == value ? .medium : .regular))
                        .foregroundStyle(chosen == value ? Color.primary : Color.secondary)
                        .padding(.horizontal, 11.pt).frame(height: 24.pt)
                        .background(RoundedRectangle(cornerRadius: 6.pt, style: .continuous).fill(chosen == value ? Theme.lit : .clear)
                            .shadow(color: .black.opacity(chosen == value ? 0.18 : 0), radius: 1.5, y: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen == value ? .isSelected : [])
            }
        }
        .padding(2.pt)
        .background(RoundedRectangle(cornerRadius: 8.pt, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}

/// How much is free, how much would be, and the disk as one strip.
private struct Room: View {
    @ObservedObject var store: Store
    var body: some View {
        VStack(spacing: 10.pt) {
            HStack(alignment: .firstTextBaseline, spacing: 8.pt) {
                if let report = store.report {
                    Text("\(Words.room(report.freeBytes)) free").font(Theme.font(30, .semibold)).monospacedDigit().contentTransition(.identity)
                    Text("of \(Words.room(report.diskBytes))").font(Theme.font(13)).foregroundStyle(.secondary).monospacedDigit()
                    let later = store.chosenLater, now = store.chosenBytes - later
                    if store.chosenBytes > 0 {
                        Text(now > 0 ? after(report.freeBytes, now) + " after clearing" + (later > 0 ? ", \(after(report.freeBytes + now, later)) after the Trash" : "")
                             : after(report.freeBytes, later) + " once the Trash is emptied").font(Theme.font(15, .semibold)).foregroundStyle(Theme.good).monospacedDigit()
                    }
                } else {
                    Text("Reading").font(Theme.font(30, .semibold)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12.pt)
                Text("Make room").font(Theme.font(13)).foregroundStyle(.secondary)
                Segments(options: Theme.goals, chosen: store.goal) { store.want($0) }
                    .disabled(store.clearing != nil || store.report == nil)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            strip
        }
        .padding(.horizontal, 22.pt).padding(.top, 4.pt).padding(.bottom, 16.pt)
    }

    /// The room there will be, or what is added when that is too little to change the figure.
    private func after(_ free: Int64, _ more: Int64) -> String {
        Words.room(free + more) == Words.room(free) ? "+" + Words.bytes(more) : Words.room(free + more)
    }

    private var strip: some View {
        GeometryReader { space in
            let scale = space.size.width / Double(store.disk)
            // Shared files count more than once, so the parts are fitted to what is really used.
            let used = Double(store.disk - store.free), sum = Double(store.things.reduce(0) { $0 + $1.disk }), fit = sum > used && sum > 0 ? used / sum : 1
            let going = store.chosen
            HStack(spacing: 1.5) {
                ForEach([Thing.Section.stays, .yours, .call, .safe], id: \.self) { section in
                    let all = store.things.filter { $0.section == section }.reduce(0) { $0 + $1.disk }
                    let less = going.filter { $0.section == section }.reduce(0) { $0 + $1.gives }
                    let width = Double(max(all - less, 0)) * scale * fit
                    if width > 0.5 {
                        Rectangle().fill(Theme.colour(section)).frame(width: width)
                            .help("\(section.title), \(Words.bytes(all))")
                    }
                }
                if store.chosenBytes > 0 {
                    Rectangle().fill(Theme.good.opacity(0.4)).overlay { Stripes().stroke(Theme.good, lineWidth: 3) }.clipped()
                        .frame(width: Double(store.chosenBytes) * scale * fit).help("Ticked, \(Words.bytes(store.chosenBytes))")
                }
                Spacer(minLength: 0)
            }
            .animation(KitMotion.move, value: store.chosenBytes)
        }
        .frame(height: 16.pt)
        .background(Color.primary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 5.pt, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Thing.Section.allCases.map { s in "\(s.title) \(Words.bytes(store.things.filter { $0.section == s }.reduce(0) { $0 + $1.disk }))" }.joined(separator: ", "))
    }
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

// MARK: The foot

private struct Foot: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 10.pt) {
            if let clearing = store.clearing {
                ProgressView().controlSize(.small)
                Text("\(min(clearing.at + 1, clearing.plan.steps.count)) of \(clearing.plan.steps.count)").font(Theme.font(15, .semibold)).monospacedDigit()
                Spacer()
                if store.canStop || clearing.stopping {
                    Button { store.stopClearing() } label: { Label(clearing.stopping ? "Stopping" : "Stop after this one", systemImage: "stop.circle") }
                        .buttonStyle(QuietButton(tint: .primary)).disabled(clearing.stopping)
                }
            } else {
                let chosen = store.chosen, bytes = store.chosenBytes
                Text(chosen.isEmpty ? "Nothing ticked" : bytes > 0 ? "\(Words.room(bytes)) ticked" : "Ticked, size not known").font(Theme.font(15, .semibold)).monospacedDigit()
                if !chosen.isEmpty {
                    Text(Words.count(chosen.count, "thing")).font(Theme.font(13)).foregroundStyle(.secondary)
                    if let goal = store.goal, let short = store.short {
                        Text("\(Words.room(short)) short of \(Words.room(goal).replacingOccurrences(of: ".0", with: ""))").font(Theme.font(13)).foregroundStyle(Theme.warn)
                        if let next = store.nextToFill(short) {
                            Button { store.fill(with: next) } label: { Label("Add \(next.name), \(Words.room(next.gives))", systemImage: "plus.circle") }
                                .buttonStyle(QuietButton()).truncationMode(.middle).layoutPriority(-1)
                                .help("\(next.lost). " + (next.used.map { "Last changed \(Words.ago($0))" } ?? ""))
                        }
                    }
                    Button { store.untickAll() } label: { Label("Untick all", systemImage: "xmark") }.buttonStyle(QuietButton(tint: .primary))
                }
                if case .failed(let why) = store.phase {
                    Chip(text: "Scan failed", tint: Theme.danger, symbol: "exclamationmark.triangle").help(why)
                }
                if let errors = store.report?.errors, !errors.isEmpty {
                    Chip(text: Words.count(errors.count, "kind") + " not measured", tint: Theme.warn, symbol: "exclamationmark.triangle")
                        .help(errors.map { "\($0.kind): \($0.message)" }.joined(separator: "\n"))
                }
                Spacer()
                Button { store.ask() } label: { Label(bytes == 0 ? "Clear" : "Clear \(Words.room(bytes))", systemImage: "trash") }
                    .buttonStyle(MainButton()).disabled(chosen.isEmpty || store.busy)
                    .help(store.scanStarted != nil ? "After the scan" : "Clear what is ticked (⌘⏎)")
            }
        }
        .lineLimit(1)
        .padding(.leading, 22.pt).padding(.trailing, 16.pt)
        .frame(height: 58.pt)
    }
}

/// The one press that does the work.
struct MainButton: ButtonStyle {
    var colour: Color = .accentColor
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(13, .semibold))
            .foregroundStyle(enabled ? Color.white : Color.secondary)
            .padding(.horizontal, 16.pt).frame(height: 32.pt)
            .background(RoundedRectangle(cornerRadius: 7.pt, style: .continuous)
                .fill(enabled ? colour.opacity(configuration.isPressed ? 0.8 : 1) : Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
    }
}
