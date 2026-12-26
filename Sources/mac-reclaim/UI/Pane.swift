import ClaudeMacKit
import SwiftUI

/// The right side: the disk as blocks, one thing and what is in it, a clear on its way, or what it did.
struct Pane: View {
    @ObservedObject var store: Store

    var body: some View {
        if let clearing = store.clearing { Progressing(clearing: clearing) }
        else if let receipt = store.receipt { ReceiptView(store: store, receipt: receipt) }
        else if let thing = store.shown { Details(store: store, thing: thing).id(thing.id) }
        else {
            VStack(alignment: .leading, spacing: 10.pt) {
                HStack(alignment: .firstTextBaseline) {
                    Text("What fills the disk").font(Theme.font(15, .semibold)).foregroundStyle(Paint.ink)
                    Spacer()
                    if let report = store.report { Text("Scanned \(Words.ago(report.scannedAt))").font(Theme.font(12)).foregroundStyle(Paint.ink3).help(Words.exact(report.scannedAt)) }
                }
                .padding(.horizontal, 2.pt)
                if store.things.isEmpty { RoundedRectangle(cornerRadius: 9.pt, style: .continuous).fill(Paint.track) }
                else { TreeMap(store: store, things: store.things) { store.open($0) }.padding(-2) }
            }
            .padding(.horizontal, 18.pt).padding(.vertical, 16.pt)
        }
    }
}

// MARK: One thing

private struct Details: View {
    @ObservedObject var store: Store
    let thing: Thing

    var body: some View {
        let kids = store.kids(thing)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14.pt) {
                    crumbs
                    HStack(alignment: .top, spacing: 13.pt) {
                        thing.tile(44)
                        VStack(alignment: .leading, spacing: 3.pt) {
                            Text(thing.name).font(Theme.font(19, .semibold)).foregroundStyle(Paint.ink).textSelection(.enabled).lineLimit(3)
                            sizes
                        }
                    }
                    actions
                    facts
                    inside(kids)
                }
                .padding(.horizontal, 18.pt).padding(.top, 10.pt).padding(.bottom, 18.pt)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: store.inner) { _, to in if let to { proxy.scrollTo(to) } }
        }
    }

    private var crumbs: some View {
        HStack(spacing: 0) {
            Button { store.up(to: -1) } label: { Label("Disk", systemImage: "internaldrive") }.buttonStyle(KitButton(tint: Paint.ink2, small: true))
            ForEach(Array(store.trail.enumerated()), id: \.offset) { at, id in
                Image(systemName: "chevron.right").font(Theme.font(9, .semibold)).foregroundStyle(Paint.ink3)
                Button { store.up(to: at) } label: { Text(store.thing(id)?.name ?? "").truncationMode(.middle) }
                    .buttonStyle(KitButton(tint: at == store.trail.count - 1 ? Paint.ink : Paint.ink2, small: true, gives: true))
            }
        }
        .padding(.leading, -9.pt)
    }

    private func figure(_ words: String, _ tint: Color = Paint.ink) -> some View {
        Text(words).font(Theme.font(15, .medium)).foregroundStyle(tint).monospacedDigit()
    }
    private func note(_ words: String) -> some View {
        Text(words).font(Theme.font(12.5)).foregroundStyle(Paint.ink2).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var sizes: some View {
        if thing.stays != nil || thing.held != nil || thing.gives == 0 && thing.act == nil {
            figure(Words.room(thing.disk))
        } else if thing.section == .yours && thing.act == nil {
            figure(Words.room(thing.disk))
            if elsewhere > 0 { note("And \(Words.room(elsewhere)) that has a row of its own") }
        } else if thing.unknown {
            figure("\(Words.room(thing.disk)) on disk")
            note("What it gives back is not known: copies share their room")
        } else {
            figure("Gives back \(thing.upTo ? "up to " : "")\(Words.room(thing.gives))\(thing.trash ? " once the Trash is emptied" : "")", Paint.green)
            // One figure when they agree to a twentieth, both when they do not.
            if Double(thing.gives) < Double(thing.disk) * 0.95 {
                note("\(Words.room(thing.disk)) on disk. \(Words.room(thing.disk - thing.gives)) is in use or shared, and stays")
            }
        }
    }

    /// What is in this folder and counted in another row: an installer, a project's build.
    private var elsewhere: Int64 {
        guard thing.section == .yours, !thing.trash, case .read(let found, _)? = store.look(thing) else { return 0 }
        let more = found.reduce(0) { $0 + $1.disk } - thing.disk
        return Double(more) > Double(thing.disk) * 0.05 ? more : 0
    }

    private struct Fact: Identifiable { let name: String, symbol: String, value: String; var tint: Color = Paint.ink; var id: String { name } }
    private var list: [Fact] {
        var out: [Fact] = []
        if thing.held != nil { out.append(Fact(name: "In use by", symbol: "lock", value: thing.holders.isEmpty ? thing.held! : Words.list(thing.holders), tint: Paint.amber)) }
        if let stays = thing.stays { out.append(Fact(name: "Why it stays", symbol: "lock", value: stays)) }
        if !thing.lost.isEmpty { out.append(Fact(name: "If cleared", symbol: "arrow.triangle.2.circlepath", value: thing.lost)) }
        if thing.ready { out.append(Fact(name: "Undo", symbol: "arrow.uturn.backward", value: thing.trash ? "Put back within 7 days" : "None, gone at once")) }
        if let note = thing.note { out.append(Fact(name: "Now", symbol: "number", value: note)) }
        if let used = thing.used { out.append(Fact(name: "Last changed", symbol: "clock", value: Words.ago(used))) }
        if let path = thing.path, let home = store.report?.home { out.append(Fact(name: "Where", symbol: "folder", value: Words.short(path, home: home))) }
        return out
    }
    @ViewBuilder private var facts: some View {
        let list = list
        if !list.isEmpty {
            VStack(spacing: 0) {
                ForEach(list) { fact in
                    HStack(alignment: .firstTextBaseline, spacing: 9.pt) {
                        Image(systemName: fact.symbol).font(Theme.font(11.5, .medium)).foregroundStyle(fact.tint == Paint.ink ? Paint.ink3 : fact.tint).frame(width: 16.pt)
                        Text(fact.name).foregroundStyle(Paint.ink2).frame(width: 92.pt, alignment: .leading)
                        Text(fact.value).foregroundStyle(fact.tint).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        Spacer(minLength: 0)
                    }
                    .font(Theme.font(13)).padding(.vertical, 7.pt)
                    if fact.id != list.last?.id { Rectangle().fill(Paint.line).frame(height: 1).padding(.leading, 25.pt) }
                }
            }
            .padding(.horizontal, 12.pt).padding(.vertical, 2.pt)
            .modifier(KitCard())
        }
    }

    /// What ticks it on a line of its own; what only looks at it under that.
    private var actions: some View {
        let unused = store.unused(thing).filter { store.ticked[$0.id] == nil }, whole = thing.kids.isEmpty && thing.ready
        return VStack(alignment: .leading, spacing: 7.pt) {
            if whole || unused.count > 1 {
                Flow(gap: 7.pt) {
                    if whole {
                        let on = store.tick(thing) == .all
                        Button { store.toggle(thing) } label: { Label(on ? "Untick" : thing.folder ? "Tick all of it" : "Tick to clear", systemImage: on ? "xmark" : "checkmark") }.buttonStyle(KitButton(.soft, tint: Paint.app))
                    }
                    if unused.count > 1 {
                        Button { store.tickUnused(thing) } label: {
                            Label("Tick the \(unused.count) untouched for \(store.idleWords), \(Words.room(unused.reduce(0) { $0 + $1.gives }))", systemImage: "checkmark")
                        }
                        .buttonStyle(KitButton(.soft, tint: Paint.app))
                    }
                }
            }
            Flow(gap: 7.pt) {
                if thing.held != nil {
                    Button { store.lookAgain(thing) } label: { Label("Look again", systemImage: "arrow.clockwise") }.buttonStyle(KitButton(.soft)).disabled(store.busy)
                }
                if thing.id == Thing.outside, store.report?.unseen.isEmpty == false { AllowButton(store: store) }
                if thing.path != nil {
                    Button { store.show(thing) } label: { Label("Show in Finder", systemImage: "magnifyingglass") }.buttonStyle(KitButton(.soft)).help("⌘O")
                }
                if let command = store.command(thing) {
                    Button { store.copy(command) } label: { Label("Copy command", systemImage: "terminal") }.buttonStyle(KitButton(.soft)).help(command.count < 400 ? command : "⌘C")
                }
            }
        }
    }

    @ViewBuilder private func inside(_ kids: [Thing]) -> some View {
        switch store.look(thing) {
        case .reading:
            HStack(spacing: 8.pt) { ProgressView().controlSize(.small); Text("Looking inside").font(Theme.font(13)).foregroundStyle(Paint.ink2) }.padding(.top, 4.pt)
        case .refused(let why):
            HStack(spacing: 10.pt) {
                KitTile("lock", Paint.amber, side: 30)
                Text(why).font(Theme.font(13)).foregroundStyle(Paint.ink)
                Spacer(minLength: 4.pt)
                if store.closed.contains(thing.path ?? "") { AllowButton(store: store) }
            }
            .padding(10.pt).modifier(KitCard())
        case .read(_, let hidden):
            if kids.isEmpty { KitEmpty("tray", "Empty").frame(maxWidth: .infinity) }
            else {
                head(kids)
                if kids.filter({ $0.disk > 0 }).count > 1 {
                    TreeMap(store: store, things: kids) { kid in if store.canEnter(kid) { store.enter(kid) } else { store.inner = kid.id } }.frame(height: 190.pt).padding(-2)
                }
                list(kids)
                if hidden > 0 { Text("\(hidden) smaller, not listed").font(Theme.font(12)).foregroundStyle(Paint.ink3) }
            }
        case nil:
            if !kids.isEmpty { head(kids); list(kids) }
        }
    }
    private func head(_ kids: [Thing]) -> some View {
        KitHead("Inside", note: Words.count(kids.count, "thing")).padding(.top, 4.pt)
    }

    private func list(_ kids: [Thing]) -> some View {
        let top = Double(max(kids.map(\.disk).max() ?? 1, 1))
        return LazyVStack(spacing: 0) { ForEach(kids) { KidRow(store: store, thing: $0, share: Double($0.disk) / top).id($0.id) } }.padding(.horizontal, -8.pt).padding(.top, -6.pt)
    }
}

/// Opens the one page of System Settings where macOS lets the command see closed folders.
private struct AllowButton: View {
    @ObservedObject var store: Store
    var body: some View {
        Button { store.reveal(Theme.fullDiskAccess) } label: { Label("Allow in System Settings", systemImage: "lock.open") }.buttonStyle(KitButton(.soft, tint: Paint.app))
    }
}

private struct KidRow: View {
    @ObservedObject var store: Store
    let thing: Thing
    let share: Double
    @State private var over = false

    var body: some View {
        let state = store.tick(thing), chosen = store.inner == thing.id
        HStack(spacing: 10.pt) {
            Group {
                if thing.ready || state != .off { KitTick(state.box, thing.name) { store.toggle(thing) } }
                else { Image(systemName: "lock").font(Theme.font(11, .medium)).foregroundStyle(thing.held == nil ? Paint.ink3 : Paint.amber) }
            }
            .frame(width: 16.pt)
            Button { press(state) } label: { face }.buttonStyle(.plain)
        }
        .padding(.leading, 8.pt)
        .modifier(RowGround(chosen: chosen, over: over))
        .onHover { over = $0 }
    }

    private var face: some View {
        HStack(spacing: 9.pt) {
            Image(systemName: Theme.symbol(thing)).font(Theme.font(13)).foregroundStyle(Theme.colour(thing.section)).frame(width: 20.pt)
            VStack(alignment: .leading, spacing: 1.5.pt) {
                Text(thing.name).font(Theme.font(13)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle).help(thing.path ?? thing.name)
                if let under { Text(under.words).foregroundStyle(under.tint).font(Theme.font(11.5)).lineLimit(1).help(under.tip) }
            }
            Spacer(minLength: 4.pt)
            if let used = thing.used { Text(Words.ago(used)).font(Theme.font(12)).foregroundStyle(Paint.ink3).fixedSize().help(Words.exact(used)) }
            KitBar(share, Theme.fill(thing.section), height: 4).frame(width: 36.pt)
            Text(Words.bytes(thing.stays == nil && !thing.unknown ? thing.gives : thing.disk)).font(Theme.font(13, .semibold)).foregroundStyle(Paint.ink).monospacedDigit().frame(width: 64.pt, alignment: .trailing)
                .help(thing.gives < thing.disk ? "\(Words.bytes(thing.disk)) on disk, the rest is shared" : "")
            Image(systemName: "chevron.right").font(Theme.font(9, .semibold)).foregroundStyle(Paint.ink3).frame(width: 9.pt).opacity(store.canEnter(thing) ? 1 : 0)
        }
        .padding(.trailing, 8.pt).frame(minHeight: 40.pt).contentShape(Rectangle())
    }
    private var under: (words: String, tint: Color, tip: String)? {
        if thing.held != nil { return (thing.holders.isEmpty ? "In use" : "In use by \(Words.list(thing.holders))", Paint.amber, thing.held!) }
        if let stays = thing.stays { return (stays, Paint.ink3, stays) }
        if thing.unknown { return ("What it gives back is not known", Paint.ink3, "") }
        if Double(thing.gives) < Double(thing.disk) * 0.95 { return ("\(Words.bytes(thing.disk)) on disk, shared with a copy", Paint.ink3, "") }
        return nil
    }
    private func press(_ state: Store.Tick) {
        if store.canEnter(thing) { store.enter(thing); return }
        if thing.ready || state != .off { store.toggle(thing) }
        store.inner = thing.id
    }
}

/// Buttons one after another, on to a new line when the first is full.
struct Flow: Layout {
    var gap: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(subviews, proposal.width ?? .infinity).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, at) in zip(subviews, place(subviews, bounds.width).at) { view.place(at: CGPoint(x: bounds.minX + at.x, y: bounds.minY + at.y), proposal: .unspecified) }
    }
    private func place(_ views: Subviews, _ width: CGFloat) -> (size: CGSize, at: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0, at: [CGPoint] = []
        for view in views {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += line + gap; line = 0 }
            at.append(CGPoint(x: x, y: y))
            x += size.width + gap; line = max(line, size.height); widest = max(widest, x)
        }
        return (CGSize(width: min(widest, width), height: y + line), at)
    }
}

// MARK: A clear, and what it did

/// The first line of a panel that says one thing.
private struct Title: View {
    let words: String, symbol: String, tint: Color
    var body: some View {
        HStack(spacing: 11.pt) {
            KitTile(symbol, tint, side: 34)
            Text(words).font(Theme.font(19, .semibold)).foregroundStyle(Paint.ink)
        }
    }
}

private struct Progressing: View {
    let clearing: Store.Clearing
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14.pt) {
                Title(words: "Clearing", symbol: "trash", tint: Paint.app)
                VStack(spacing: 0) {
                    ForEach(Array(clearing.plan.steps.enumerated()), id: \.element.id) { at, step in
                        HStack(spacing: 10.pt) {
                            (step.things.first ?? Thing(id: "", section: .safe, name: "", gives: 0, disk: 0)).tile(26).opacity(at > clearing.at ? 0.5 : 1)
                            Text(step.name).font(Theme.font(13, .medium)).foregroundStyle(at > clearing.at ? Paint.ink3 : Paint.ink)
                            if step.things.count > 1 { Text("\(step.things.count)").font(Theme.font(12)).foregroundStyle(Paint.ink3) }
                            Spacer()
                            Text(Words.bytes(step.gives)).font(Theme.font(13)).foregroundStyle(Paint.ink2).monospacedDigit()
                            Group {
                                if at < clearing.at { Image(systemName: "checkmark").font(Theme.font(12, .bold)).foregroundStyle(Paint.green) }
                                else if at == clearing.at { ProgressView().controlSize(.small) }
                                else { Circle().strokeBorder(Paint.line, lineWidth: 1.5).frame(width: 12.pt, height: 12.pt) }
                            }
                            .frame(width: 18.pt, height: 18.pt)
                        }
                        .padding(.horizontal, 12.pt).frame(height: 44.pt)
                        if at + 1 < clearing.plan.steps.count { Rectangle().fill(Paint.line).frame(height: 1).padding(.leading, 48.pt) }
                    }
                }
                .modifier(KitCard())
            }
            .padding(.horizontal, 18.pt).padding(.vertical, 18.pt)
        }
    }
}

private struct ReceiptView: View {
    @ObservedObject var store: Store
    let receipt: Receipt

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14.pt) {
                if receipt.went.isEmpty { Title(words: "Nothing cleared", symbol: "xmark", tint: Paint.amber) }
                else { headline }
                // What did not go is the news; what did is the record.
                if !receipt.kept.isEmpty {
                    VStack(alignment: .leading, spacing: 10.pt) {
                        ForEach(receipt.kept, id: \.why) { why, names in
                            HStack(alignment: .firstTextBaseline, spacing: 9.pt) {
                                Image(systemName: "exclamationmark.triangle").font(Theme.font(12.5, .medium)).foregroundStyle(Paint.amber).frame(width: 16.pt)
                                VStack(alignment: .leading, spacing: 2.pt) {
                                    Text(why).font(Theme.font(13, .medium)).foregroundStyle(Paint.ink)
                                    Text(names.count > 6 ? "\(names.prefix(5).joined(separator: ", ")) and \(names.count - 5) more" : names.joined(separator: ", "))
                                        .font(Theme.font(12)).foregroundStyle(Paint.ink2).help(names.joined(separator: "\n"))
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(12.pt)
                    .background(RoundedRectangle(cornerRadius: 10.pt, style: .continuous).fill(Paint.amber.opacity(0.10)))
                }
                if !receipt.went.isEmpty { went }
                let waiting = receipt.waiting
                if !waiting.isEmpty {
                    Slab {
                        KitTile("trash", Paint.violet, side: 30)
                        VStack(alignment: .leading, spacing: 1.pt) {
                            Text("\(waiting.count) in the Trash for 7 days").font(Theme.font(13, .semibold)).foregroundStyle(Paint.ink)
                            Text("Only from mac-reclaim").font(Theme.font(12)).foregroundStyle(Paint.ink3)
                        }
                        Spacer(minLength: 6.pt)
                        TrashButtons(store: store, ids: waiting.compactMap(\.trash))
                    }
                }
                if let trouble = store.trouble { Trouble(words: trouble) }
                if let next = store.next {
                    Slab {
                        next.tile(30)
                        VStack(alignment: .leading, spacing: 1.pt) {
                            Text("\(next.name), \(Words.bytes(next.gives))").font(Theme.font(13, .semibold)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                            Text("Largest left, untouched for \(Words.span(Date().timeIntervalSince1970 - (next.used ?? 0)))").font(Theme.font(12)).foregroundStyle(Paint.ink3)
                        }
                        Spacer(minLength: 6.pt)
                        Button { store.look(at: next) } label: { Label("Look", systemImage: "eye") }.buttonStyle(KitButton(.soft))
                    }
                }
                HStack {
                    Button { store.page = .past } label: { Label("Past clears", systemImage: "clock.arrow.circlepath") }.buttonStyle(KitButton()).padding(.leading, -8.pt)
                    Spacer()
                    Button { store.receipt = nil } label: { Text("Done") }.buttonStyle(KitButton(.main))
                }
            }
            .padding(.horizontal, 18.pt).padding(.vertical, 18.pt)
        }
    }

    private var went: some View {
        VStack(spacing: 0) {
            ForEach(receipt.went) { line in
                HStack(spacing: 9.pt) {
                    Image(systemName: "checkmark").font(Theme.font(11, .bold)).foregroundStyle(Paint.green).frame(width: 16.pt)
                    Text(line.name).font(Theme.font(13)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 6.pt)
                    if let after = line.after ?? (line.trash == nil ? nil : line.part ? "Part of it, in the Trash" : "In the Trash") { KitChip(after, tint: line.after == nil ? Paint.violet : Paint.slate) }
                    Text(line.part ? "" : Words.bytes(line.bytes)).font(Theme.font(13, .medium)).foregroundStyle(Paint.ink).monospacedDigit().frame(width: 66.pt, alignment: .trailing)
                }
                .padding(.horizontal, 12.pt).frame(height: 36.pt)
                if line.id != receipt.went.last?.id { Rectangle().fill(Paint.line).frame(height: 1).padding(.leading, 37.pt) }
            }
        }
        .modifier(KitCard())
    }

    private var headline: some View {
        let later = receipt.waiting.reduce(0) { $0 + $1.bytes }
        let short = receipt.promised > 0 && Double(receipt.freed) < Double(receipt.promised) * 0.9 - 100_000_000
        return HStack(alignment: .top, spacing: 13.pt) {
            KitTile("checkmark", receipt.stopped ? Paint.amber : Paint.green, side: 44)
            VStack(alignment: .leading, spacing: 3.pt) {
                if receipt.freed > 0 {
                    (Text("+\(Words.room(receipt.freed))").foregroundColor(Paint.green) + Text(receipt.stopped ? " free, stopped early" : " free now").foregroundColor(Paint.ink)).font(Theme.font(19, .semibold))
                    if later > 0 { line("\(Words.room(later)) more when the Trash is emptied") }
                } else {
                    Text(later > 0 ? "Moved to the Trash" : receipt.stopped ? "Stopped" : "Cleared").font(Theme.font(19, .semibold)).foregroundStyle(Paint.ink)
                    line(later > 0 ? "\(Words.room(later)) comes back when the Trash is emptied" : "No change in free room yet")
                }
                // macOS can hold cleared blocks for a while, in local snapshots.
                if short { line("\(Words.room(receipt.promised)) was cleared. macOS can take a while to give all of it back") }
            }
            .monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }
    }
    private func line(_ words: String) -> some View { Text(words).font(Theme.font(13)).foregroundStyle(Paint.ink2) }
}

/// One thing with its buttons, on a card.
private struct Slab<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing: 10.pt) { content }.padding(.horizontal, 12.pt).padding(.vertical, 10.pt).modifier(KitCard())
    }
}

private struct Trouble: View {
    let words: String
    var body: some View {
        Label(words, systemImage: "exclamationmark.triangle").font(Theme.font(12.5)).foregroundStyle(Paint.amber).fixedSize(horizontal: false, vertical: true)
    }
}

/// Undo or finish a move to the Trash. Emptying is for good, so it takes a second press.
private struct TrashButtons: View {
    @ObservedObject var store: Store
    let ids: [String]
    /// On a row among others the red waits for the pointer.
    var quiet = false
    /// What the first press was about. Anything else in the list since, and it asks again.
    @State private var sure: [String] = []
    var body: some View {
        if !store.settling.isDisjoint(with: ids) { ProgressView().controlSize(.small) }
        else {
            HStack(spacing: 2.pt) {
                Button { store.putBack(ids) } label: { Label("Put back", systemImage: "arrow.uturn.backward") }.buttonStyle(KitButton(tint: quiet ? Paint.ink2 : nil, over: Paint.ink)).disabled(store.busy)
                Button { if sure == ids { store.empty(ids) } else { sure = ids } } label: { Label(sure == ids ? "Delete for good" : "Empty now", systemImage: "trash") }
                    .buttonStyle(KitButton(sure == ids ? .soft : .quiet, tint: quiet && sure != ids ? Paint.ink2 : Paint.bad, over: Paint.bad)).disabled(store.busy)
                    .onHover { if !$0 { sure = [] } }
            }
        }
    }
}

// MARK: Cleared

/// What came back in all, a bar for each clear, and what most of it was.
struct PastTop: View {
    @ObservedObject var store: Store
    @State private var over: Int?

    var body: some View {
        let past = store.past ?? [], kinds = Self.kinds(past)
        // Its halves stand over the halves under it.
        GeometryReader { space in
            let half = max(space.size.width * 0.535, 410)
            HStack(alignment: .top, spacing: 0) {
                total(past).padding(.leading, 20.pt).padding(.trailing, 36.pt)
                if !past.isEmpty { chart(past, Int((half - 20.pt - 36.pt - 200.pt) / 18.pt)) }
                Spacer(minLength: 0)
            }
            .frame(width: half, alignment: .leading)
            .overlay(alignment: .topTrailing) { if !kinds.isEmpty { mostOf(kinds, space.size.width - half - 42.pt).offset(x: space.size.width - half - 22.pt) } }
        }
        .padding(.top, 4.pt).frame(height: 116.pt)
    }

    private func total(_ past: [Contract.Past]) -> some View {
        let back = past.reduce(0) { $0 + max($1.freedBytes, 0) }
        return VStack(alignment: .leading, spacing: 4.pt) {
            Text("Given back").font(Theme.font(12.5)).foregroundStyle(Paint.ink2)
            Text(store.past == nil ? "Reading" : back > 0 ? "+\(Words.room(back))" : "0 GB").font(Theme.font(32, .semibold)).foregroundStyle(back > 0 ? Paint.green : Paint.ink3).monospacedDigit()
            Text(past.isEmpty ? "No clears yet" : "\(Words.count(past.count, "time")) since \(Date(timeIntervalSince1970: past.map(\.at).min() ?? 0).formatted(.dateTime.day().month(.wide)))")
                .font(Theme.font(12.5)).foregroundStyle(Paint.ink3)
        }
        .fixedSize()
    }

    /// The last clears, the newest first as in the list under it, each in the colour of what it was about.
    private func chart(_ past: [Contract.Past], _ most: Int) -> some View {
        let shown = Array(past.prefix(max(most, 3))), dated = shown.count < 6, high: CGFloat = dated ? 52 : 68, top = Double(max(shown.map { size($0) }.max() ?? 1, 1))
        return VStack(alignment: .leading, spacing: 7.pt) {
            Group {
                if let over, shown.indices.contains(over) {
                    let one = shown[over]
                    Text("\(Words.bytes(size(one))), \(Words.ago(one.at))").foregroundStyle(Paint.ink)
                } else { Text("Newest first").foregroundStyle(Paint.ink2) }
            }
            .font(Theme.font(12.5)).lineLimit(1).monospacedDigit()
            HStack(alignment: .bottom, spacing: (dated ? 10 : 5).pt) {
                ForEach(shown.indices, id: \.self) { at in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        UnevenRoundedRectangle(topLeadingRadius: 4.pt, topTrailingRadius: 4.pt, style: .continuous).fill(PastList.fill(shown[at]).opacity(over == nil || over == at ? 1 : 0.45))
                            .frame(height: max(CGFloat(Double(size(shown[at])) / top) * high.pt, 3.pt))
                    }
                    .frame(width: (dated ? 44 : 13).pt).contentShape(Rectangle())
                    .onHover { if $0 { over = at } else if over == at { over = nil } }
                    .help("\(PastList.title(shown[at])), \(Words.bytes(size(shown[at]))), \(Words.ago(shown[at].at))")
                }
            }
            .frame(height: high.pt)
            .overlay(alignment: .bottom) { Rectangle().fill(Paint.ink3.opacity(0.35)).frame(height: 1).offset(y: 1) }
            // A few are told apart by their day; many are read as a shape.
            .overlay(alignment: .bottomLeading) {
                if dated {
                    HStack(spacing: 10.pt) {
                        ForEach(shown.indices, id: \.self) { at in
                            Text(Date(timeIntervalSince1970: shown[at].at).formatted(.dateTime.day().month(.abbreviated))).font(Theme.font(11)).foregroundStyle(over == at ? Paint.ink : Paint.ink3).lineLimit(1).fixedSize().frame(width: 44.pt)
                        }
                    }
                    .offset(y: 18.pt)
                }
            }
            .animation(KitMotion.fast, value: over)
        }
        .frame(minWidth: 130.pt, alignment: .leading)
    }

    /// The kinds that gave back the most.
    private func mostOf(_ kinds: [(name: String, bytes: Int64, tint: Color)], _ wide: CGFloat) -> some View {
        let top = Double(max(kinds.first?.bytes ?? 1, 1))
        return VStack(alignment: .leading, spacing: 9.pt) {
            Text("Most of it").font(Theme.font(12.5)).foregroundStyle(Paint.ink2)
            ForEach(kinds, id: \.name) { kind in
                HStack(spacing: 12.pt) {
                    Text(kind.name).font(Theme.font(13)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.tail).frame(width: min(wide * 0.47, 210.pt), alignment: .leading)
                    KitBar(Double(kind.bytes) / top, kind.tint, height: 6)
                    Text(Words.room(kind.bytes)).font(Theme.font(13, .semibold)).foregroundStyle(Paint.ink).monospacedDigit().frame(width: 62.pt, alignment: .trailing)
                }
            }
        }
        .frame(width: max(wide, 10))
    }
    private static func kinds(_ past: [Contract.Past]) -> [(name: String, bytes: Int64, tint: Color)] {
        var sums: [String: (Int64, Color)] = [:]
        for one in past where one.freedBytes > 5_000_000 { sums[PastList.title(one), default: (0, PastList.fill(one))].0 += one.freedBytes }
        let all = sums.map { (name: $0.key, bytes: $0.value.0, tint: $0.value.1) }.sorted { ($0.bytes, $1.name) > ($1.bytes, $0.name) }
        return all.count > 1 ? Array(all.prefix(3)) : []
    }

    /// What it gave back, or what it moved for one that made no room yet.
    private func size(_ one: Contract.Past) -> Int64 { max(one.freedBytes, one.done.reduce(0) { $0 + ($1.givesBack ?? $1.bytes ?? 0) }) }
}

/// Every clear, newest first, with what it promised and what came back.
struct PastList: View {
    @ObservedObject var store: Store
    var body: some View {
        if let past = store.past, !past.isEmpty {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10.pt) {
                    // Each clear is one view of its own, or an older one keeps the words it had before the newest came.
                    ForEach(Array(past.enumerated()), id: \.offset) { _, entry in card(entry) }
                }
                .padding(.horizontal, 18.pt).padding(.vertical, 16.pt)
            }
        } else if store.past == nil {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            KitEmpty("clock.arrow.circlepath", "Nothing cleared yet", note: "Each clear is listed here with what came back") {
                Button { store.page = .now } label: { Label("On this Mac", systemImage: "internaldrive") }.buttonStyle(KitButton(.soft, tint: Paint.app))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func card(_ entry: Contract.Past) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 11.pt) {
                KitTile(Self.symbol(entry), Self.tint(entry), side: 32)
                VStack(alignment: .leading, spacing: 2.pt) {
                    Text(Self.title(entry)).font(Theme.font(13.5, .semibold)).foregroundStyle(Paint.ink).lineLimit(1)
                    Text(Words.ago(entry.at)).font(Theme.font(12)).foregroundStyle(Paint.ink3).help(Words.exact(entry.at))
                }
                Spacer()
                if entry.freedBytes > 5_000_000 { Text("+\(Words.room(entry.freedBytes))").font(Theme.font(15, .semibold)).foregroundStyle(Paint.green).monospacedDigit() }
            }
            .padding(12.pt)
            // One thing with the name of its clear says nothing twice.
            if entry.done.count > 1 || entry.verb != "clear" || !entry.kept.isEmpty {
                Rectangle().fill(Paint.line).frame(height: 1)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(entry.done.prefix(8)) { item in
                        HStack(spacing: 8.pt) {
                            Text(Thing.short(item.name)).font(Theme.font(13)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle).help(item.name)
                            Spacer(minLength: 6.pt)
                            if let state = Self.state(item) { KitChip(state.words, tint: state.tint) }
                            Text(Words.bytes(item.givesBack ?? item.bytes)).font(Theme.font(13)).foregroundStyle(Paint.ink2).monospacedDigit().frame(width: 68.pt, alignment: .trailing)
                        }
                        .frame(minHeight: 28.pt)
                    }
                    if entry.done.count > 8 { Text("\(entry.done.count - 8) more").font(Theme.font(12)).foregroundStyle(Paint.ink3).frame(minHeight: 24.pt) }
                    ForEach(entry.kept, id: \.id) { kept in
                        HStack(spacing: 7.pt) {
                            Image(systemName: "exclamationmark.triangle").foregroundStyle(Paint.amber)
                            Text(Thing.short(kept.id)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                            Text(kept.why).foregroundStyle(Paint.ink3).lineLimit(1).help(kept.why)
                        }
                        .font(Theme.font(12.5)).frame(minHeight: 28.pt)
                    }
                }
                .padding(.leading, 55.pt).padding(.trailing, 12.pt).padding(.vertical, 5.pt)
            }
        }
        .modifier(KitCard())
    }

    static func title(_ entry: Contract.Past) -> String {
        switch entry.verb {
        case "trash": return "Moved to the Trash"
        case "empty": return "Trash emptied"
        default: return entry.name ?? entry.kind ?? "Cleared"
        }
    }
    static func symbol(_ entry: Contract.Past) -> String { entry.verb == "clear" ? Theme.symbol(kind: entry.kind ?? "") : "trash" }
    static func tint(_ entry: Contract.Past) -> Color { entry.verb == "clear" ? Paint.green : Paint.violet }
    static func fill(_ entry: Contract.Past) -> Color { Theme.fill(entry.verb == "clear" ? .safe : .call) }
    private static func state(_ item: Contract.PastItem) -> (words: String, tint: Color)? {
        switch item.state {
        case "in-trash": return ("In the Trash", Paint.violet)
        case "put-back": return ("Put back", Paint.blue)
        case "emptied": return ("Emptied", Paint.slate)
        case "gone": return ("Gone from the Trash", Paint.slate)
        default: return nil
        }
    }
}

/// What mac-reclaim moved to the Trash and can still put back.
struct WaitingPane: View {
    @ObservedObject var store: Store
    var body: some View {
        let items = store.trashed
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8.pt) {
                Text("In the Trash").font(Theme.font(15, .semibold)).foregroundStyle(Paint.ink)
                if !items.isEmpty { Text(Words.room(items.reduce(0) { $0 + ($1.givesBack ?? $1.bytes ?? 0) })).font(Theme.font(13)).foregroundStyle(Paint.ink2).monospacedDigit() }
                Spacer()
                if items.count > 1 { TrashButtons(store: store, ids: items.map(\.id)) }
            }
            .frame(height: 30.pt).padding(.horizontal, 20.pt).padding(.top, 13.pt)
            if items.isEmpty {
                KitEmpty("trash", "Nothing waiting", note: "Models, folders and files wait here for 7 days and can be put back").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10.pt) {
                        if let trouble = store.trouble { Trouble(words: trouble) }
                        ForEach(items) { card($0) }
                    }
                    .padding(.horizontal, 18.pt).padding(.top, 9.pt).padding(.bottom, 16.pt)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func card(_ item: Contract.TrashedItem) -> some View {
        let left = max(item.until - Date().timeIntervalSince1970, 0) / 86400, unknown = item.state == "unknown"
        return VStack(alignment: .leading, spacing: 10.pt) {
            HStack(spacing: 11.pt) {
                KitTile(item.kind.map(Theme.symbol(kind:)) ?? Theme.symbol(path: item.from, folder: (item.from as NSString).pathExtension.isEmpty), Paint.violet, side: 32)
                VStack(alignment: .leading, spacing: 2.pt) {
                    Text(item.name).font(Theme.font(13.5, .semibold)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle).help(item.from)
                    Text(unknown ? "macOS will not show the Trash" : "From \(Words.short((item.from as NSString).deletingLastPathComponent, home: store.report?.home ?? NSHomeDirectory()))")
                        .font(Theme.font(12)).foregroundStyle(Paint.ink3).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 6.pt)
                Text(Words.bytes(item.givesBack ?? item.bytes)).font(Theme.font(15, .semibold)).foregroundStyle(Paint.ink).monospacedDigit()
            }
            HStack(spacing: 9.pt) {
                KitBar(item.due ? 0 : left / 7, item.due || left < 1.5 ? Theme.amberFill : Theme.fill(.call), height: 4).frame(minWidth: 24.pt, maxWidth: 70.pt)
                Text(item.due ? "7 days are over" : left < 1 ? "Last day" : "\(Words.count(Int(left.rounded(.up)), "day")) left").font(Theme.font(12)).foregroundStyle(item.due ? Paint.amber : Paint.ink2).fixedSize()
                    .help("Until \(Words.exact(item.until))")
                Spacer(minLength: 4.pt)
                TrashButtons(store: store, ids: [item.id], quiet: store.trashed.count > 1)
            }
        }
        .padding(12.pt)
        .modifier(KitCard())
    }
}
