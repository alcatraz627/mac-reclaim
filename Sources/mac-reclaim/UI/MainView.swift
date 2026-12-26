import ClaudeMacKit
import SwiftUI

/// The one window: how much is free, what could go on the left, the picked thing on the right,
/// and one total with one Clear at the foot. Settings takes the whole of it, and gives it back.
struct RootView: View {
    @ObservedObject var store: Store
    @ObservedObject var look: LookStore

    var body: some View {
        ZStack {
            if store.overlay != nil { SettingsRoom(store: store, look: look).transition(.opacity) }
            else { front.transition(.opacity) }
        }
        .animation(KitMotion.fast, value: store.overlay != nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Paint.ground)
        .overlay { question }
        .environment(\.settingsKitScale, look.size.text())
        .tint(Paint.app)
        .ignoresSafeArea()
        .id(look.size)    // every view is made again at a new size
    }

    @ViewBuilder private var front: some View {
        switch store.phase {
        case .missing: Notice(symbol: "terminal", title: "zreclaim is not installed", detail: "Expected at ~/.local/bin/zreclaim", command: "zcmd install", store: store)
        case .incompatible(let why): Notice(symbol: "arrow.up.circle", title: why, detail: store.runner.path, command: "zreclaim -V", store: store)
        case .failed(let why) where store.report == nil:
            Notice(symbol: "exclamationmark.triangle", title: "Could not scan", detail: why, store: store, retry: true)
        default: main
        }
    }

    /// In a short window the top and the foot give way to what is between them.
    private var main: some View { GeometryReader { space in main(low: space.size.height < 640.pt) } }

    private func main(low: Bool) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Bar(store: store)
                if store.page == .past { PastTop(store: store) } else { Room(store: store, low: low) }
            }
            .background(Paint.side)
            Rectangle().fill(Paint.line).frame(height: 1)
            GeometryReader { space in
                HStack(spacing: 0) {
                    Group { if store.page == .past { PastList(store: store) } else { ThingList(store: store) } }
                        .frame(width: max(space.size.width * 0.535, 410))
                    Rectangle().fill(Paint.line).frame(width: 1)
                    Group { if store.page == .past { WaitingPane(store: store) } else { Pane(store: store) } }
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Paint.side)
                }
            }
            if store.page == .now || store.clearing != nil {
                Rectangle().fill(Paint.line).frame(height: 1)
                Foot(store: store, low: low)
            }
        }
    }

    @ViewBuilder private var question: some View {
        if let plan = store.asking {
            ZStack {
                Color.black.opacity(0.34).onTapGesture { store.asking = nil }
                AskCard(store: store, plan: plan)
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
        KitEmpty(symbol, title, note: detail, tint: Paint.amber) {
            if let command { KitCommandBox(command, copy: store.copy).frame(width: 340.pt) }
            if retry { Button { store.scan() } label: { Label("Scan again", systemImage: "arrow.clockwise") }.buttonStyle(KitButton(.main)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Paint.side)
    }
}

// MARK: The top

private struct Bar: View {
    @ObservedObject var store: Store
    var body: some View {
        HStack(spacing: 6.pt) {
            KitSegments([("On this Mac", "internaldrive", Store.Page.now), ("Cleared", "clock.arrow.circlepath", .past)], chosen: store.page) { store.page = $0 }
            Spacer(minLength: 8.pt)
            SearchField(store: store).frame(minWidth: 130.pt, maxWidth: 220.pt)
            if let started = store.scanStarted {
                Button { store.stopScan() } label: {
                    TimelineView(.periodic(from: started, by: 1)) { tick in
                        Label("Stop  \(max(Int(tick.date.timeIntervalSince(started)), 0)) s", systemImage: "stop.circle").monospacedDigit()
                    }
                }
                .buttonStyle(KitButton(.soft, tint: Paint.amber)).help("Stop the scan")
            } else {
                Button { store.scan() } label: { Label("Scan", systemImage: "arrow.clockwise") }
                    .buttonStyle(KitButton()).disabled(store.busy)
                    .help(store.report.map { "Scanned \(Words.ago($0.scannedAt)) (⌘R)" } ?? "Scan (⌘R)")
            }
            KitIconButton("gearshape", "Settings (⌘,)") { store.overlay = .settings }
        }
        .padding(.leading, 84)    // clear of the three window buttons
        .padding(.trailing, 14.pt)
        .frame(height: 46.pt)
    }
}

/// The disk as a ring, what each part of it is, and the shortest way to more room.
private struct Room: View {
    @ObservedObject var store: Store
    let low: Bool
    @State private var over: Thing.Section?
    var body: some View {
        HStack(spacing: 24.pt) {
            DiskRing(store: store, over: $over, low: low)
            VStack(alignment: .leading, spacing: (low ? 4 : 9).pt) {
                Text(store.report.map { "\(Words.room(max($0.diskBytes - $0.freeBytes, 0))) used of \(Words.room($0.diskBytes))" } ?? "Reading the disk")
                    .font(Theme.font(12.5)).foregroundStyle(Paint.ink2).monospacedDigit().padding(.leading, 8.pt)
                Grid(horizontalSpacing: 4.pt, verticalSpacing: 2.pt) {
                    GridRow { entry(.safe); entry(.yours) }
                    GridRow { entry(.call); entry(.stays) }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 9.pt) {
                Text("Make room").font(Theme.font(12.5)).foregroundStyle(Paint.ink2)
                HStack(spacing: 8.pt) { ForEach(Theme.goals, id: \.0) { name, bytes in GoalCard(store: store, name: name, bytes: bytes, low: low) } }
            }
            .disabled(store.clearing != nil || store.report == nil)
        }
        .padding(.leading, 20.pt).padding(.trailing, 22.pt).padding(.bottom, (low ? 10 : 16).pt).padding(.top, 2.pt)
    }

    private func entry(_ section: Thing.Section) -> some View {
        // Nothing found yet is not nothing there.
        let sum = store.report == nil ? nil : store.total(section)
        return Entry(section: section, bytes: sum == 0 && store.scanStarted != nil ? nil : sum, low: low, over: $over) { store.jump = section }
    }

    /// A part of the ring by name. A press goes to it in the list.
    private struct Entry: View {
        let section: Thing.Section, bytes: Int64?, low: Bool
        @Binding var over: Thing.Section?
        let press: () -> Void
        var body: some View {
            Button(action: press) {
                HStack(spacing: 9.pt) {
                    RoundedRectangle(cornerRadius: 3.pt, style: .continuous).fill(Theme.fill(section)).frame(width: 5.pt, height: 30.pt)
                    VStack(alignment: .leading, spacing: 1.pt) {
                        Text(section.title).font(Theme.font(12)).foregroundStyle(Paint.ink2)
                        Text(bytes.map(Words.room) ?? "…").font(Theme.font(15, .semibold)).foregroundStyle(Paint.ink).monospacedDigit()
                    }
                    Spacer(minLength: 0)
                }
                .lineLimit(1)
                .padding(.horizontal, 8.pt).frame(width: 128.pt, height: (low ? 36 : 42).pt)
                .background(RoundedRectangle(cornerRadius: 8.pt, style: .continuous).fill(over == section ? Paint.hover : .clear))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { if $0 { over = section } else if over == section { over = nil } }
            .animation(KitMotion.fast, value: over)
            .help(section.under)
        }
    }
}

/// "I need 50 GB": what a press would tick, and what is free afterwards.
private struct GoalCard: View {
    @ObservedObject var store: Store
    let name: String, bytes: Int64, low: Bool
    @State private var over = false
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let on = store.goal == bytes, shape = RoundedRectangle(cornerRadius: 10.pt, style: .continuous)
        let sum = store.report == nil ? 0 : Goal.pick(store.things, bytes: bytes == 0 ? nil : bytes, kinds: store.kinds).reduce(0) { $0 + $1.gives }
        let short = bytes > 0 && Double(sum) < Double(bytes) * 0.99, known = sum > 0
        Button { store.want(bytes) } label: {
            VStack(alignment: .leading, spacing: (low ? 3 : 5).pt) {
                Text(name).font(Theme.font(14, .semibold)).foregroundStyle(Paint.ink).fixedSize()
                KitBar(!known ? 0 : bytes == 0 ? 1 : Double(sum) / Double(max(bytes, 1)), short ? Theme.amberFill : Theme.fill(.safe), height: 4)
                Text(!known ? " " : short ? "only \(Words.room(sum))" : "+\(Words.room(sum))")
                    .font(Theme.font(12, .medium)).foregroundStyle(short ? Paint.amber : Paint.green).monospacedDigit()
            }
            .lineLimit(1)
            .padding(.horizontal, 12.pt).frame(width: 112.pt, height: (low ? 62 : 78).pt)
            .background(shape.fill(Paint.raised))
            .background(shape.fill(.black.opacity(0.10)).offset(y: 1).blur(radius: 1.5))
            .overlay(shape.fill(over && enabled ? Paint.hover : .clear))
            .overlay(shape.strokeBorder(on ? Paint.app : Paint.line, lineWidth: on ? 1.5 : 1))
            .overlay(alignment: .topTrailing) {
                Image(systemName: "checkmark.circle.fill").font(Theme.font(12)).foregroundStyle(Paint.app).opacity(on ? 1 : 0).padding(6.pt)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(KitPressStyle(depth: 0.98))
        .disabled(!known)
        .opacity(enabled && known ? 1 : 0.55)
        .onHover { over = $0 }
        .animation(KitMotion.fast, value: over).animation(KitMotion.fast, value: on)
        .accessibilityAddTraits(on ? .isSelected : [])
        .help(on ? "Untick these" : bytes == 0 ? "Tick everything that is rebuilt when needed" : "Tick the safest things up to \(name)")
    }
}

// MARK: The foot

private struct Foot: View {
    @ObservedObject var store: Store
    let low: Bool
    var body: some View {
        HStack(spacing: 10.pt) {
            if let clearing = store.clearing { doing(clearing) } else { ticked }
        }
        .lineLimit(1)
        .padding(.leading, 22.pt).padding(.trailing, 16.pt)
        .frame(height: (low ? 48 : 60).pt)
        .background(Paint.ground)
    }

    @ViewBuilder private func doing(_ clearing: Store.Clearing) -> some View {
        let of = clearing.plan.steps.count
        ProgressView(value: Double(clearing.at), total: Double(max(of, 1))).progressViewStyle(.linear).tint(Paint.app).frame(width: 220.pt)
        Text("\(min(clearing.at + 1, of)) of \(of)").font(Theme.font(13, .semibold)).foregroundStyle(Paint.ink).monospacedDigit()
        Spacer()
        if store.canStop || clearing.stopping {
            Button { store.stopClearing() } label: { Label(clearing.stopping ? "Stopping" : "Stop after this one", systemImage: "stop.circle") }
                .buttonStyle(KitButton(.soft)).disabled(clearing.stopping)
        }
    }

    @ViewBuilder private var ticked: some View {
        let chosen = store.chosen, bytes = store.chosenBytes, later = store.chosenLater
        if chosen.isEmpty {
            Text("Nothing ticked").font(Theme.font(13)).foregroundStyle(Paint.ink3)
        } else {
            faces(chosen)
            VStack(alignment: .leading, spacing: 1.pt) {
                Text(bytes > 0 ? "\(Words.room(bytes)) ticked" : "Ticked, size not known").font(Theme.font(14, .semibold)).foregroundStyle(Paint.ink)
                if let goal = store.goal, let short = store.short {
                    Text("\(Words.room(short)) short of \(Words.room(goal).replacingOccurrences(of: ".0", with: ""))").font(Theme.font(12, .medium)).foregroundStyle(Paint.amber)
                } else {
                    Text(Words.count(chosen.count, "thing") + (later > 0 ? ", \(Words.room(later)) of it once the Trash is emptied" : "")).font(Theme.font(12)).foregroundStyle(Paint.ink2)
                }
            }
            .monospacedDigit().padding(.trailing, 8.pt)
            if let short = store.short {
                if let next = store.nextToFill(short) {
                    Button { store.fill(with: next) } label: { Label("Add \(next.name), \(Words.room(next.gives))", systemImage: "plus.circle") }
                        .buttonStyle(KitButton(tint: Paint.app, gives: true)).truncationMode(.middle).layoutPriority(-1)
                        .help("\(next.lost). " + (next.used.map { "Last changed \(Words.ago($0))" } ?? ""))
                }
            }
            Button { store.untickAll() } label: { Label("Untick all", systemImage: "xmark") }.buttonStyle(KitButton())
        }
        if case .failed(let why) = store.phase { KitChip("Scan failed", tint: Paint.bad, symbol: "exclamationmark.triangle").help(why) }
        if let errors = store.report?.errors, !errors.isEmpty {
            KitChip(Words.count(errors.count, "kind") + " not measured", tint: Paint.amber, symbol: "exclamationmark.triangle")
                .help(errors.map { "\($0.kind): \($0.message)" }.joined(separator: "\n"))
        }
        Spacer()
        Button { store.ask() } label: { Label(bytes == 0 ? "Clear" : "Clear \(Words.room(bytes))", systemImage: "trash") }
            .buttonStyle(KitButton(.main)).disabled(chosen.isEmpty || store.busy)
            .help(store.scanStarted != nil ? "After the scan" : "Clear what is ticked (⌘⏎)")
    }

    /// The kinds of what is ticked, one over the edge of the next.
    private func faces(_ chosen: [Thing]) -> some View {
        var seen: Set<String> = []
        let few = chosen.filter { seen.insert(Theme.symbol($0)).inserted }.prefix(3)
        return HStack(spacing: -9.pt) {
            ForEach(Array(few.enumerated()), id: \.element.id) { at, thing in
                thing.tile(28).background(RoundedRectangle(cornerRadius: 7.3.pt, style: .continuous).fill(Paint.ground)).padding(1.5.pt)
                    .background(RoundedRectangle(cornerRadius: 9.pt, style: .continuous).fill(Paint.ground)).zIndex(Double(-at))
            }
        }
    }
}
