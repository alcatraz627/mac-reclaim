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
            VStack(alignment: .leading, spacing: 12.pt) {
                Text("What fills the disk").font(Theme.font(18, .semibold))
                if store.things.isEmpty { Color.primary.opacity(0.05).clipShape(RoundedRectangle(cornerRadius: 5.pt)) }
                else { TreeMap(store: store, things: store.things) { store.open($0) } }
            }
            .padding(.horizontal, 18.pt).padding(.top, 16.pt).padding(.bottom, 8.pt)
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
                VStack(alignment: .leading, spacing: 12.pt) {
                    crumbs
                    VStack(alignment: .leading, spacing: 2.pt) {
                        Text(thing.name).font(Theme.font(18, .semibold)).textSelection(.enabled)
                        sizes
                    }
                    facts
                    actions
                    inside(kids)
                }
                .padding(.horizontal, 18.pt).padding(.vertical, 16.pt)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: store.inner) { _, to in if let to { proxy.scrollTo(to) } }
        }
    }

    private var crumbs: some View {
        HStack(spacing: 2.pt) {
            Button { store.up(to: -1) } label: { Text("Disk") }.buttonStyle(QuietButton(tint: .secondary))
            ForEach(Array(store.trail.enumerated()), id: \.offset) { at, id in
                Image(systemName: "chevron.right").font(Theme.font(9, .semibold)).foregroundStyle(.tertiary)
                Button { store.up(to: at) } label: { Text(store.thing(id)?.name ?? "").lineLimit(1).truncationMode(.middle) }
                    .buttonStyle(QuietButton(tint: at == store.trail.count - 1 ? .primary : .secondary))
            }
        }
        .padding(.leading, -8.pt)
    }

    @ViewBuilder private var sizes: some View {
        if thing.stays != nil || thing.held != nil || thing.gives == 0 && thing.act == nil {
            Text(Words.room(thing.disk)).font(Theme.font(15, .semibold)).monospacedDigit()
        } else if thing.section == .yours && thing.act == nil {
            Text(Words.room(thing.disk)).font(Theme.font(15, .semibold)).monospacedDigit()
            if elsewhere > 0 { Text("And \(Words.room(elsewhere)) that has a row of its own").font(Theme.font(12.5)).foregroundStyle(.secondary) }
        } else if thing.unknown {
            Text("\(Words.room(thing.disk)) on disk").font(Theme.font(15, .semibold)).monospacedDigit()
            Text("What it gives back is not known: copies share their room").font(Theme.font(12.5)).foregroundStyle(.secondary)
        } else {
            Text("Gives back \(thing.upTo ? "up to " : "")\(Words.room(thing.gives))\(thing.trash ? " once the Trash is emptied" : "")").font(Theme.font(15, .semibold)).monospacedDigit()
            // One figure when they agree to a twentieth, both when they do not.
            if Double(thing.gives) < Double(thing.disk) * 0.95 {
                Text("\(Words.room(thing.disk)) on disk. \(Words.room(thing.disk - thing.gives)) is in use or shared, and stays").font(Theme.font(12.5)).foregroundStyle(.secondary)
            }
        }
    }

    /// What is in this folder and counted in another row: an installer, a project's build.
    private var elsewhere: Int64 {
        guard thing.section == .yours, !thing.trash, case .read(let found, _)? = store.look(thing) else { return 0 }
        let more = found.reduce(0) { $0 + $1.disk } - thing.disk
        return Double(more) > Double(thing.disk) * 0.05 ? more : 0
    }

    private var facts: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10.pt, verticalSpacing: 5.pt) {
            if !thing.lost.isEmpty { fact("If cleared", thing.lost) }
            if let note = thing.note { fact("Now", note) }
            if thing.ready { fact("Undo", thing.trash ? "Put back within 7 days" : "None, gone at once") }
            if let used = thing.used { fact("Last changed", Words.ago(used)) }
            if thing.held != nil { fact("In use by", thing.holders.isEmpty ? thing.held! : Words.list(thing.holders), Theme.warn) }
            if let stays = thing.stays { fact("Why it stays", stays) }
            if let path = thing.path, let home = store.report?.home { fact("Where", Words.short(path, home: home)) }
        }
        .font(Theme.font(13))
    }
    private func fact(_ name: String, _ value: String, _ tint: Color = .secondary) -> some View {
        GridRow {
            Text(name).foregroundStyle(tint).frame(width: 88.pt, alignment: .leading)
            Text(value).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }

    private var actions: some View {
        let unused = store.unused(thing).filter { store.ticked[$0.id] == nil }
        return Flow(gap: 2.pt) {
            if thing.kids.isEmpty, thing.ready {
                let on = store.tick(thing) == .all
                Button { store.toggle(thing) } label: { Label(on ? "Untick" : thing.folder ? "Tick all of it" : "Tick to clear", systemImage: on ? "xmark" : "checkmark") }.buttonStyle(QuietButton())
            }
            if unused.count > 1 {
                Button { store.tickUnused(thing) } label: {
                    Label("Tick the \(unused.count) untouched for 3 months, \(Words.room(unused.reduce(0) { $0 + $1.gives }))", systemImage: "checkmark")
                }
                .buttonStyle(QuietButton())
            }
            if thing.held != nil {
                Button { store.lookAgain(thing) } label: { Label("Look again", systemImage: "arrow.clockwise") }.buttonStyle(QuietButton()).disabled(store.busy)
            }
            if thing.id == Thing.outside, store.report?.unseen.isEmpty == false {
                AllowButton(store: store)
            }
            if thing.path != nil {
                Button { store.show(thing) } label: { Label("Show in Finder", systemImage: "folder") }.buttonStyle(QuietButton(tint: .primary)).help("⌘O")
            }
            if let command = store.command(thing) {
                Button { store.copy(command) } label: { Label("Copy command", systemImage: "doc.on.doc") }.buttonStyle(QuietButton(tint: .primary)).help(command.count < 400 ? command : "⌘C")
            }
        }
        .padding(.leading, -8.pt)
    }

    @ViewBuilder private func inside(_ kids: [Thing]) -> some View {
        switch store.look(thing) {
        case .reading:
            HStack(spacing: 8.pt) { ProgressView().controlSize(.small); Text("Looking inside").font(Theme.font(13)).foregroundStyle(.secondary) }.padding(.top, 4.pt)
        case .refused(let why):
            Label(why, systemImage: "lock").font(Theme.font(13)).foregroundStyle(.secondary)
            if store.closed.contains(thing.path ?? "") { AllowButton(store: store).padding(.leading, -8.pt) }
        case .read(_, let hidden):
            if kids.isEmpty { Text("Empty").font(Theme.font(13)).foregroundStyle(.secondary) }
            else {
                if kids.filter({ $0.disk > 0 }).count > 1 {
                    TreeMap(store: store, things: kids) { kid in if store.canEnter(kid) { store.enter(kid) } else { store.inner = kid.id } }.frame(height: 190.pt)
                }
                list(kids)
                if hidden > 0 { Text("\(hidden) smaller, not listed").font(Theme.font(11.5)).foregroundStyle(.secondary) }
            }
        case nil:
            if !kids.isEmpty { list(kids) }
        }
    }

    private func list(_ kids: [Thing]) -> some View {
        LazyVStack(spacing: 0) { ForEach(kids) { KidRow(store: store, thing: $0).id($0.id) } }.padding(.horizontal, -10.pt)
    }
}

/// Opens the one page of System Settings where macOS lets the command see closed folders.
private struct AllowButton: View {
    @ObservedObject var store: Store
    var body: some View {
        Button { store.reveal(Theme.fullDiskAccess) } label: { Label("Allow in System Settings", systemImage: "lock.open") }.buttonStyle(QuietButton())
    }
}

private struct KidRow: View {
    @ObservedObject var store: Store
    let thing: Thing
    @State private var over = false

    var body: some View {
        let state = store.tick(thing), chosen = store.inner == thing.id
        HStack(spacing: 0) {
            if thing.ready || state != .off { TickBox(state: state, name: thing.name) { store.toggle(thing) } }
            else { Image(systemName: "lock").font(Theme.font(10.5)).foregroundStyle(thing.held == nil ? Color.secondary : Theme.warn).frame(width: 16.pt) }
            Button { press(state) } label: { HStack(spacing: 10.pt) {
            VStack(alignment: .leading, spacing: 1.pt) {
                Text(thing.name).font(Theme.font(13)).lineLimit(1).truncationMode(.middle).help(thing.path ?? thing.name)
                if thing.held != nil {
                    Text(thing.holders.isEmpty ? "In use" : "In use by \(Words.list(thing.holders))").font(Theme.font(11.5)).foregroundStyle(Theme.warn).lineLimit(1).help(thing.held!)
                } else if let stays = thing.stays { Text(stays).font(Theme.font(11.5)).foregroundStyle(.secondary).lineLimit(1).help(stays) }
                else if thing.unknown { Text("What it gives back is not known").font(Theme.font(11.5)).foregroundStyle(.secondary).lineLimit(1) }
                else if Double(thing.gives) < Double(thing.disk) * 0.95 { Text("\(Words.bytes(thing.disk)) on disk, shared with a copy").font(Theme.font(11.5)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 6.pt)
            if let used = thing.used { Text(Words.ago(used)).font(Theme.font(12)).foregroundStyle(.secondary).fixedSize().help(Words.exact(used)) }
            Text(Words.bytes(thing.stays == nil && !thing.unknown ? thing.gives : thing.disk)).font(Theme.font(13, .semibold)).monospacedDigit().frame(width: 70.pt, alignment: .trailing)
                .help(thing.gives < thing.disk ? "\(Words.bytes(thing.disk)) on disk, the rest is shared" : "")
            Image(systemName: "chevron.right").font(Theme.font(10, .semibold)).foregroundStyle(.tertiary).frame(width: 12.pt).opacity(store.canEnter(thing) ? 1 : 0)
            }
            .padding(.horizontal, 10.pt).frame(minHeight: 38.pt).contentShape(Rectangle()) }
            .buttonStyle(.plain)
        }
        .padding(.leading, 10.pt)
        .background(RoundedRectangle(cornerRadius: 8.pt, style: .continuous).fill(chosen ? Color.accentColor.opacity(0.17) : Color.primary.opacity(over ? 0.05 : 0)))
        .onHover { over = $0 }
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

private struct Progressing: View {
    let clearing: Store.Clearing
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10.pt) {
                Text("Clearing").font(Theme.font(18, .semibold))
                ForEach(Array(clearing.plan.steps.enumerated()), id: \.element.id) { at, step in
                    HStack(spacing: 9.pt) {
                        Group {
                            if at < clearing.at { Image(systemName: "checkmark").foregroundStyle(Theme.good) }
                            else if at == clearing.at { ProgressView().controlSize(.mini) }
                            else { Color.clear }
                        }
                        .frame(width: 15.pt, height: 15.pt)
                        Text(step.name).font(Theme.font(13, .medium)).foregroundStyle(at > clearing.at ? .secondary : .primary)
                        if step.things.count > 1 { Text("\(step.things.count)").font(Theme.font(12)).foregroundStyle(.secondary) }
                        Spacer()
                        Text(Words.bytes(step.gives)).font(Theme.font(13)).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            }
            .padding(.horizontal, 18.pt).padding(.vertical, 16.pt)
        }
    }
}

private struct ReceiptView: View {
    @ObservedObject var store: Store
    let receipt: Receipt

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12.pt) {
                Text(receipt.went.isEmpty ? "Nothing cleared" : receipt.stopped ? "Stopped" : "Cleared").font(Theme.font(18, .semibold))
                if !receipt.went.isEmpty { headline }
                // What did not go is the news; what did is the record.
                ForEach(receipt.kept, id: \.why) { why, names in
                    HStack(alignment: .firstTextBaseline, spacing: 9.pt) {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.warn).frame(width: 15.pt)
                        VStack(alignment: .leading, spacing: 1.pt) {
                            Text(why).font(Theme.font(13, .medium))
                            Text(names.count > 6 ? "\(names.prefix(5).joined(separator: ", ")) and \(names.count - 5) more" : names.joined(separator: ", "))
                                .font(Theme.font(12)).foregroundStyle(.secondary).help(names.joined(separator: "\n"))
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                VStack(spacing: 8.pt) {
                    ForEach(receipt.went) { line in
                        HStack(spacing: 9.pt) {
                            Image(systemName: "checkmark").foregroundStyle(Theme.good).frame(width: 15.pt)
                            Text(line.name).font(Theme.font(13, .medium)).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 6.pt)
                            if let after = line.after ?? (line.trash == nil ? nil : line.part ? "Part of it, in the Trash" : "In the Trash") { Text(after).font(Theme.font(12)).foregroundStyle(.secondary) }
                            Text(line.part ? "" : Words.bytes(line.bytes)).font(Theme.font(13)).monospacedDigit().frame(width: 70.pt, alignment: .trailing)
                        }
                    }
                }
                let waiting = receipt.waiting
                if !waiting.isEmpty {
                    Box {
                        VStack(alignment: .leading, spacing: 1.pt) {
                            Text("\(waiting.count) in the Trash for 7 days").font(Theme.font(13, .semibold))
                            Text("Only what mac-reclaim put there").font(Theme.font(12)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6.pt)
                        TrashButtons(store: store, ids: waiting.compactMap(\.trash))
                    }
                }
                if let trouble = store.trouble { Label(trouble, systemImage: "exclamationmark.triangle").font(Theme.font(12.5)).foregroundStyle(Theme.warn) }
                if let next = store.next {
                    Box {
                        VStack(alignment: .leading, spacing: 1.pt) {
                            Text("Largest left, untouched for \(Words.span(Date().timeIntervalSince1970 - (next.used ?? 0)))").font(Theme.font(12)).foregroundStyle(.secondary)
                            Text("\(next.name), \(Words.bytes(next.gives))").font(Theme.font(13, .semibold)).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer(minLength: 6.pt)
                        Button { store.look(at: next) } label: { Text("Look") }.buttonStyle(QuietButton())
                    }
                }
                HStack {
                    Spacer()
                    Button { store.page = .past } label: { Label("Past clears", systemImage: "clock.arrow.circlepath") }.buttonStyle(QuietButton(tint: .primary))
                    Button { store.receipt = nil } label: { Text("Done") }.buttonStyle(MainButton())
                }
            }
            .padding(.horizontal, 18.pt).padding(.vertical, 16.pt)
        }
    }

    private var headline: some View {
        let later = receipt.waiting.reduce(0) { $0 + $1.bytes }
        let more = later > 0 ? ", \(Words.room(later)) more when the Trash is emptied" : ""
        let short = receipt.promised > 0 && Double(receipt.freed) < Double(receipt.promised) * 0.9 - 100_000_000
        return VStack(alignment: .leading, spacing: 2.pt) {
            if receipt.freed > 0 {
                (Text("+\(Words.room(receipt.freed))").foregroundColor(Theme.good) + Text(" free now\(more)")).font(Theme.font(15, .semibold))
            } else {
                Text(later > 0 ? "\(Words.room(later)) comes back when the Trash is emptied" : "No change in free room yet").font(Theme.font(15, .semibold))
            }
            // macOS can hold cleared blocks for a while, in local snapshots.
            if short { Text("\(Words.room(receipt.promised)) was cleared. macOS can take a while to give all of it back").font(Theme.font(12.5)).foregroundStyle(.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Box<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        HStack(spacing: 8.pt) { content }
            .padding(.horizontal, 12.pt).padding(.vertical, 10.pt)
            .background(RoundedRectangle(cornerRadius: 10.pt, style: .continuous).fill(Color.primary.opacity(0.055)))
    }
}

/// Undo or finish a move to the Trash. Emptying is for good, so it takes a second press.
private struct TrashButtons: View {
    @ObservedObject var store: Store
    let ids: [String]
    /// What the first press was about. Anything else in the list since, and it asks again.
    @State private var sure: [String] = []
    var body: some View {
        if !store.settling.isDisjoint(with: ids) { ProgressView().controlSize(.small) }
        else {
            Button { store.putBack(ids) } label: { Label("Put back", systemImage: "arrow.uturn.backward") }.buttonStyle(QuietButton(tint: .primary)).disabled(store.busy)
            Button { if sure == ids { store.empty(ids) } else { sure = ids } } label: { Label(sure == ids ? "Delete for good" : "Empty now", systemImage: "trash") }
                .buttonStyle(QuietButton(tint: Theme.danger, rest: sure == ids ? 0.16 : 0)).disabled(store.busy)
                .onHover { if !$0 { sure = [] } }
        }
    }
}

// MARK: Cleared

/// Every clear, newest first, with what it promised and what came back.
struct PastList: View {
    @ObservedObject var store: Store
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if store.past == nil { ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.vertical, 30.pt) }
                else if store.past!.isEmpty { Text("Nothing cleared yet").font(Theme.font(13)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 30.pt) }
                // Each clear is one view of its own, or an older one keeps the words it had before the newest came.
                ForEach(Array((store.past ?? []).enumerated()), id: \.offset) { _, entry in VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8.pt) {
                        Text(title(entry)).font(Theme.font(14, .semibold)).lineLimit(1)
                        Text(Words.ago(entry.at)).font(Theme.font(13)).foregroundStyle(.secondary).help(Words.exact(entry.at))
                        Spacer()
                        if entry.freedBytes > 5_000_000 { Text("+\(Words.room(entry.freedBytes))").font(Theme.font(13, .semibold)).foregroundStyle(Theme.good).monospacedDigit() }
                    }
                    .padding(.top, 14.pt).padding(.bottom, 4.pt)
                    ForEach(entry.done.prefix(8)) { item in
                        HStack {
                            Text(Thing.short(item.name)).font(Theme.font(13)).lineLimit(1).truncationMode(.middle).help(item.name)
                            Spacer(minLength: 6.pt)
                            Text(state(item)).font(Theme.font(12)).foregroundStyle(.secondary)
                            Text(Words.bytes(item.givesBack ?? item.bytes)).font(Theme.font(13)).monospacedDigit().frame(width: 74.pt, alignment: .trailing)
                        }
                        .frame(minHeight: 26.pt)
                    }
                    if entry.done.count > 8 { Text("\(entry.done.count - 8) more").font(Theme.font(12)).foregroundStyle(.secondary) }
                    ForEach(entry.kept, id: \.id) { kept in
                        HStack(spacing: 6.pt) {
                            Image(systemName: "exclamationmark.triangle").foregroundStyle(Theme.warn)
                            Text(Thing.short(kept.id)).lineLimit(1).truncationMode(.middle)
                            Text(kept.why).foregroundStyle(.secondary).lineLimit(1).help(kept.why)
                        }
                        .font(Theme.font(12)).frame(minHeight: 24.pt)
                    }
                } }
            }
            .padding(.horizontal, 22.pt).padding(.bottom, 14.pt)
        }
    }
    private func title(_ entry: Contract.Past) -> String {
        switch entry.verb {
        case "trash": return "Moved to the Trash"
        case "empty": return "Trash emptied"
        default: return entry.name ?? entry.kind ?? "Cleared"
        }
    }
    private func state(_ item: Contract.PastItem) -> String {
        switch item.state {
        case "in-trash": return "In the Trash"
        case "put-back": return "Put back"
        case "emptied": return "Emptied"
        case "gone": return "Gone from the Trash"
        default: return ""
        }
    }
}

/// What mac-reclaim moved to the Trash and can still put back.
struct WaitingPane: View {
    @ObservedObject var store: Store
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10.pt) {
                HStack {
                    Text("In the Trash").font(Theme.font(18, .semibold))
                    Spacer()
                    if store.trashed.count > 1 { TrashButtons(store: store, ids: store.trashed.map(\.id)) }
                }
                if store.trashed.isEmpty { Text("Nothing waiting").font(Theme.font(13)).foregroundStyle(.secondary) }
                if let trouble = store.trouble { Label(trouble, systemImage: "exclamationmark.triangle").font(Theme.font(12.5)).foregroundStyle(Theme.warn) }
                ForEach(store.trashed) { item in
                    Box {
                        VStack(alignment: .leading, spacing: 1.pt) {
                            Text(item.name).font(Theme.font(13, .semibold)).lineLimit(1).truncationMode(.middle).help(item.from)
                            Text(item.state == "unknown" ? "macOS will not show the Trash" : "\(Words.bytes(item.givesBack ?? item.bytes)), \(item.due ? "7 days are over" : "until \(Date(timeIntervalSince1970: item.until).formatted(.dateTime.day().month(.wide)))")")
                                .font(Theme.font(12)).foregroundStyle(item.due ? Theme.warn : .secondary)
                        }
                        Spacer(minLength: 6.pt)
                        TrashButtons(store: store, ids: [item.id])
                    }
                }
            }
            .padding(.horizontal, 18.pt).padding(.vertical, 16.pt)
        }
    }
}
