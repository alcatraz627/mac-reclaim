import ClaudeMacKit
import SwiftUI

/// The groups, their kinds, and the items of the ones opened, as one scrolling list.
struct ListView: View {
    @ObservedObject var store: Store

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    let rows = store.rows
                    if rows.isEmpty { empty }
                    else if nothingToClear { quiet("Nothing to clear", "checkmark.seal", Theme.good) }
                    ForEach(rows) { row in
                        view(row).id(row.id)
                    }
                }
                .padding(.horizontal, 8.pt)
                .padding(.bottom, 10.pt)
                .animation(KitMotion.move, value: store.rows.map(\.id))
            }
            .onChange(of: store.scrollTo) { _, to in
                guard let to else { return }
                withAnimation(KitMotion.fast) { proxy.scrollTo(to.id, anchor: to.top ? .top : nil) }
                store.scrollTo = nil
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var nothingToClear: Bool {
        guard let report = store.report, !store.busy, !report.kinds.isEmpty, store.query.isEmpty else { return false }
        return report.kinds.allSatisfy { $0.bytesClearable == 0 }
    }

    @ViewBuilder private var empty: some View {
        if store.scanStarted != nil || store.phase == .loading {
            ForEach(0..<7, id: \.self) { i in
                HStack(spacing: 10.pt) {
                    RoundedRectangle(cornerRadius: 6.pt).frame(width: 26.pt, height: 26.pt)
                    RoundedRectangle(cornerRadius: 4.pt).frame(width: (150 + CGFloat((i * 47) % 130)).pt, height: 11.pt)
                    Spacer()
                    RoundedRectangle(cornerRadius: 4.pt).frame(width: 60.pt, height: 11.pt)
                }
                .foregroundStyle(Color.primary.opacity(0.07))
                .padding(.horizontal, 14.pt).frame(height: 42.pt)
            }
        } else if !store.query.isEmpty {
            quiet("No matches", "magnifyingglass", .secondary)
        } else {
            quiet("Nothing found", "tray", .secondary)
        }
    }

    private func quiet(_ text: String, _ symbol: String, _ tint: Color) -> some View {
        HStack(spacing: 8.pt) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(text).foregroundStyle(.secondary)
        }
        .font(Theme.font(13, .medium))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18.pt)
    }

    @ViewBuilder private func view(_ row: Row) -> some View {
        switch row {
        case .group(let group): GroupRow(store: store, group: group)
        case .kind(let kind, let open): KindRow(store: store, kind: kind, open: open)
        case .item(let kind, let item): ItemRow(store: store, kind: kind, item: item)
        case .more(_, let hidden):
            Text("\(hidden) more, smaller, not listed").font(Theme.font(11.5)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 66.pt).padding(.vertical, 5.pt)
        }
    }
}

/// The soft tint and ring of the chosen row, and the shade under the pointer.
private struct RowFace: ViewModifier {
    @ObservedObject var store: Store
    let id: String
    var tint: Color
    @State private var over = false

    func body(content: Content) -> some View {
        let chosen = store.cursor == id
        content
            .background(RoundedRectangle(cornerRadius: 8.pt, style: .continuous)
                .fill(chosen ? tint.opacity(0.14) : Color.primary.opacity(over ? 0.045 : 0)))
            .overlay(RoundedRectangle(cornerRadius: 8.pt, style: .continuous)
                .strokeBorder(tint.opacity(chosen ? 0.55 : 0), lineWidth: 1))
            .contentShape(Rectangle())
            .onHover { over = $0 }
            .simultaneousGesture(TapGesture().onEnded { store.cursor = id })
            .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

private struct GroupRow: View {
    @ObservedObject var store: Store
    let group: Contract.Group
    var body: some View {
        let colour = Theme.colour(group: group.id)
        HStack(spacing: 8.pt) {
            Image(systemName: Theme.symbol(group: group.id)).foregroundStyle(colour).font(Theme.font(13, .semibold)).frame(width: 18.pt)
            Text(group.name).font(Theme.font(14, .bold))
            Text(Words.bytes(group.bytes)).font(Theme.font(13)).foregroundStyle(.secondary).monospacedDigit()
            Spacer()
            if store.query.isEmpty, let plan = Plan.group(group, kinds: store.report?.kinds ?? []), plan.bytes > 0 {
                Button { store.ask(plan) } label: { Label("Clear \(Words.bytes(plan.bytes))", systemImage: "trash") }
                    .buttonStyle(QuietButton(tint: colour, rest: 0.13))
                    .disabled(store.busy)
                    .help(store.scanStarted != nil ? "After the scan" : store.clearing != nil ? "After this clear" : "Clears " + plan.steps.map(\.name).joined(separator: ", "))
            }
        }
        .padding(.horizontal, 8.pt)
        .frame(height: 36.pt)
        .modifier(RowFace(store: store, id: Row.groupID(group.id), tint: colour))
        .padding(.top, 8.pt)
    }
}

private struct KindRow: View {
    @ObservedObject var store: Store
    let kind: Contract.Kind
    let open: Bool

    private var colour: Color { Theme.colour(group: kind.group) }
    private var share: CGFloat {
        let top = store.report?.kinds.compactMap(\.bytes).max() ?? 1
        return CGFloat(Double(kind.bytes ?? 0) / Double(max(top, 1)))
    }

    var body: some View {
        HStack(spacing: 10.pt) {
            Button { store.setOpen(kind.id, !open) } label: {
                Image(systemName: "chevron.right").rotationEffect(.degrees(open ? 90 : 0))
                    .font(Theme.font(10, .bold)).foregroundStyle(.secondary).frame(width: 14.pt, height: 20.pt).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(kind.items.isEmpty ? 0 : 1)
            .disabled(kind.items.isEmpty)
            .accessibilityLabel(open ? "Close \(kind.name)" : "Open \(kind.name)")

            Image(systemName: Theme.symbol(kind: kind.id))
                .font(Theme.font(12.5)).foregroundStyle(colour)
                .frame(width: 27.pt, height: 27.pt)
                .background(RoundedRectangle(cornerRadius: 7.pt, style: .continuous).fill(colour.opacity(0.14)))

            VStack(alignment: .leading, spacing: 2.pt) {
                HStack(spacing: 6.pt) {
                    Text(kind.name).font(Theme.font(13, .medium)).lineLimit(1).truncationMode(.middle).help(kind.name)
                    if let why = kind.inUse { Chip(text: "In use", tint: Theme.warn, symbol: "lock").help(why) }
                    if let note = kind.note { Chip(text: note) }
                }
                Text(kind.lost).font(Theme.font(11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8.pt)
            Capsule().fill(Color.primary.opacity(0.07))
                .frame(width: 90.pt, height: 5.pt)
                .overlay(alignment: .leading) { Capsule().fill(colour).frame(width: max(share * 90.pt, share > 0 ? 3 : 0)) }
            size.frame(width: 76.pt, alignment: .trailing)
            action.frame(width: 104.pt, alignment: .trailing)
        }
        .padding(.horizontal, 8.pt)
        .frame(minHeight: 44.pt)
        .opacity(store.stale.contains(kind.id) ? 0.5 : 1)
        .modifier(RowFace(store: store, id: Row.kindID(kind.id), tint: colour))
        .onTapGesture(count: 2) { store.cursor = Row.kindID(kind.id); store.activate() }
        .onHover { store.hot = $0 ? kind.id : (store.hot == kind.id ? nil : store.hot) }
    }

    @ViewBuilder private var size: some View {
        if let bytes = kind.bytes {
            Text(Words.bytes(bytes)).font(Theme.font(12.5, .semibold)).monospacedDigit()
        } else {
            Chip(text: "No access", tint: Theme.warn).help("macOS would not say")
        }
    }

    @ViewBuilder private var action: some View {
        let ticked = store.checked[kind.id]?.count ?? 0
        if kind.clear == nil {
            if kind.open != nil {
                Button { store.show(kind) } label: { Label("Show", systemImage: "folder") }
                    .buttonStyle(QuietButton(tint: .secondary)).help("Show in Finder (⌘O)")
            }
        } else if ticked > 0 {
            Button { store.ask(Plan.kind(kind, items: (store.checked[kind.id] ?? []).sorted())) } label: {
                Label("Clear \(ticked)", systemImage: "trash")
            }
            .buttonStyle(QuietButton(tint: Theme.danger, rest: 0.13))
            .disabled(store.busy)
            .help("\(Words.bytes(store.tickedBytes(kind))) ticked (⌘⌫)")
        } else if kind.clear?.pick == true {
            if !kind.items.isEmpty {
                Button { store.setOpen(kind.id, !open) } label: { Label(open ? "Close" : "Choose", systemImage: "checklist") }
                    .buttonStyle(QuietButton(tint: .secondary)).help("Pick what goes")
            }
        } else if (kind.bytes ?? 0) > 0, !Row.partial(kind, query: store.query) {
            Button { store.ask(Plan.kind(kind)) } label: { Label("Clear", systemImage: "trash") }
                .buttonStyle(QuietButton(tint: .primary.opacity(0.75), over: Theme.danger))
                .disabled(store.busy || kind.bytesClearable == 0)
                .help(store.scanStarted != nil ? "After the scan" : store.clearing != nil ? "After this clear"
                      : kind.bytesClearable == 0 ? kind.inUse ?? "Nothing to clear" : "Clear \(kind.name) (⌘⌫)")
        }
    }
}

private struct ItemRow: View {
    @ObservedObject var store: Store
    let kind: Contract.Kind
    let item: Contract.Item

    var body: some View {
        let id = Row.itemID(kind.id, item.id)
        let ticked = store.checked[kind.id]?.contains(item.id) == true
        HStack(spacing: 8.pt) {
            Group {
                if store.checkable(kind, item) {
                    Button { store.tick(kind, item) } label: {
                        Image(systemName: ticked ? "checkmark.square.fill" : "square")
                            .foregroundStyle(ticked ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ticked ? "Untick \(item.name)" : "Tick \(item.name)")
                } else if let why = item.inUse {
                    Image(systemName: "lock.fill").foregroundStyle(Theme.warn).help(why)
                } else {
                    Image(systemName: "circle.fill").font(.system(size: 4.ft)).foregroundStyle(.tertiary)
                }
            }
            .font(Theme.font(13))
            .frame(width: 18.pt)

            Text(item.name).font(Theme.font(12)).lineLimit(1).truncationMode(.middle)
                .help(item.path ?? item.name)
            if let why = item.inUse { Text(why).font(Theme.font(10.5)).foregroundStyle(Theme.warn).lineLimit(1).truncationMode(.tail).help(why) }
            Spacer(minLength: 8.pt)
            when.frame(width: 92.pt, alignment: .trailing)
            Text(Words.bytes(item.bytes)).font(Theme.font(12)).monospacedDigit().frame(width: 76.pt, alignment: .trailing)
            HStack(spacing: 0) {
                if item.path != nil {
                    Button { store.show(item) } label: { Image(systemName: "folder") }
                        .buttonStyle(QuietButton(tint: .secondary))
                        .help("Show in Finder (⌘O)").accessibilityLabel("Show \(item.name) in Finder")
                }
                if store.checkable(kind, item) {
                    Button { store.ask(Plan.kind(kind, items: [item.id])) } label: { Image(systemName: "trash") }
                        .buttonStyle(QuietButton(tint: .secondary, over: Theme.danger))
                        .disabled(store.busy)
                        .help(store.busy ? "After the scan" : "Clear this one").accessibilityLabel("Clear \(item.name)")
                }
            }
            .frame(width: 68.pt, alignment: .trailing)
        }
        .padding(.leading, 40.pt).padding(.trailing, 8.pt)
        .frame(height: 28.pt)
        .modifier(RowFace(store: store, id: id, tint: Theme.colour(group: kind.group)))
        .onTapGesture(count: 2) { store.cursor = id; store.activate() }
    }

    @ViewBuilder private var when: some View {
        if let changed = item.changed {
            Text(changed).font(Theme.font(10.5)).foregroundStyle(.secondary).lineLimit(1).help("Last changed \(changed)")
        } else if let used = item.lastUsed, used > 0 {
            Text(Words.ago(used)).font(Theme.font(10.5)).foregroundStyle(.secondary).help("Last written \(Words.exact(used))")
        }
    }
}
