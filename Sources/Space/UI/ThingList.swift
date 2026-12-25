import ClaudeMacKit
import SwiftUI

/// What is on the Mac, by what losing it costs.
struct ThingList: View {
    @ObservedObject var store: Store

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    if store.rows.isEmpty { empty }
                    ForEach(Thing.Section.allCases, id: \.self) { section in
                        let rows = store.rows(section)
                        if !rows.isEmpty {
                            Section { ForEach(rows) { ThingRow(store: store, thing: $0).id($0.id) } } header: { header(section, rows) }
                        }
                    }
                    if !store.query.isEmpty { inFinder }
                }
                .padding(.horizontal, 12.pt).padding(.bottom, 14.pt)
                .animation(KitMotion.move, value: store.rows.map(\.id))
            }
            .onChange(of: store.trail.first) { _, to in
                if let to { withAnimation(KitMotion.fast) { proxy.scrollTo(to) } }
            }
        }
    }

    private func header(_ section: Thing.Section, _ rows: [Thing]) -> some View {
        let takes = rows.flatMap(\.takes), on = takes.filter { store.ticked[$0.id] != nil }.count
        return HStack(spacing: 9.pt) {
            if section == .safe, store.query.isEmpty, !takes.isEmpty {
                TickBox(state: on == takes.count ? .all : on > 0 ? .some : .none, name: section.title) { store.toggle(section) }
            }
            RoundedRectangle(cornerRadius: 3.pt).fill(Theme.colour(section)).frame(width: 9.pt, height: 9.pt)
                .frame(width: section == .safe ? 9.pt : 16.pt)
            Text(section.title).font(Theme.font(14, .semibold))
            Text(section.under).font(Theme.font(13)).foregroundStyle(.secondary)
            Spacer()
            Text(Words.room(rows.reduce(0) { $0 + (section == .safe ? $1.gives : $1.disk) })).font(Theme.font(13)).foregroundStyle(.secondary).monospacedDigit()
        }
        .lineLimit(1)
        .padding(.leading, 10.pt).padding(.trailing, 32.pt).padding(.top, 14.pt).padding(.bottom, 6.pt)
        .background(Theme.window)
    }

    /// Any file at all, whatever its size.
    private var inFinder: some View {
        Button { store.find(store.query) } label: { Label("Find \u{201C}\(store.query)\u{201D} in Finder", systemImage: "magnifyingglass") }
            .buttonStyle(QuietButton()).frame(maxWidth: .infinity).padding(.vertical, 8.pt)
    }

    @ViewBuilder private var empty: some View {
        if store.scanStarted != nil || store.phase == .loading {
            ForEach(0..<9, id: \.self) { i in
                HStack(spacing: 10.pt) {
                    RoundedRectangle(cornerRadius: 5.pt).frame(width: 16.pt, height: 16.pt)
                    RoundedRectangle(cornerRadius: 4.pt).frame(width: (130 + CGFloat((i * 47) % 130)).pt, height: 11.pt)
                    Spacer()
                    RoundedRectangle(cornerRadius: 4.pt).frame(width: 60.pt, height: 11.pt)
                }
                .foregroundStyle(Color.primary.opacity(0.07))
                .padding(.horizontal, 10.pt).frame(height: 42.pt)
            }
            .padding(.top, 8.pt)
        } else {
            Text(store.query.isEmpty ? "Nothing found" : "Nothing over 1 GB is named \u{201C}\(store.query)\u{201D}")
                .font(Theme.font(13)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 30.pt).padding(.bottom, 4.pt)
        }
    }
}

/// A box that takes a thing along, half filled when it takes a part.
struct TickBox: View {
    let state: Store.Tick
    let name: String
    let press: () -> Void
    var body: some View {
        Button(action: press) {
            RoundedRectangle(cornerRadius: 5.pt, style: .continuous)
                .fill(state == .all || state == .some ? Color.accentColor : .clear)
                .overlay {
                    if state == .all || state == .some {
                        Image(systemName: state == .all ? "checkmark" : "minus").font(.system(size: 9.5.ft, weight: .heavy)).foregroundStyle(.white)
                    } else {
                        RoundedRectangle(cornerRadius: 5.pt, style: .continuous).strokeBorder(Color.primary.opacity(state == .off ? 0.1 : 0.28), lineWidth: 1.5)
                    }
                }
                .frame(width: 16.pt, height: 16.pt)
                .padding(5.pt).contentShape(Rectangle()).padding(-5.pt)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state == .all ? "Untick \(name)" : "Tick \(name)")
    }
}

private struct ThingRow: View {
    @ObservedObject var store: Store
    let thing: Thing
    @State private var over = false

    var body: some View {
        let chosen = store.trail.first == thing.id && store.page == .now
        HStack(spacing: 0) {
            if thing.stays == nil && (thing.act != nil || !thing.takes.isEmpty) || store.tick(thing) == .some {
                TickBox(state: store.tick(thing), name: thing.name) { store.toggle(thing) }
            } else { Color.clear.frame(width: 16.pt, height: 16.pt) }
            Button { if chosen && store.trail.count == 1 { store.up(to: -1) } else { store.open(thing) } } label: { HStack(spacing: 10.pt) {
            VStack(alignment: .leading, spacing: 1.pt) {
                Text(thing.name).font(Theme.font(13)).lineLimit(2)
                under.font(Theme.font(11.5)).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8.pt)
            Text(Words.room(thing.stays == nil && thing.gives > 0 ? thing.gives : thing.disk)).font(Theme.font(13, .semibold)).monospacedDigit().fixedSize()
            Image(systemName: "chevron.right").font(Theme.font(10, .semibold)).foregroundStyle(.tertiary).frame(width: 12.pt)
            }
            .padding(.leading, 10.pt).padding(.trailing, 10.pt).padding(.vertical, 4.pt).frame(minHeight: 42.pt).contentShape(Rectangle()) }
            .buttonStyle(.plain)
        }
        .padding(.leading, 10.pt)
        .opacity(store.stale.contains(thing.id) ? 0.5 : 1)
        .background(RoundedRectangle(cornerRadius: 8.pt, style: .continuous)
            .fill(chosen ? Color.accentColor.opacity(0.17) : Color.primary.opacity(over ? 0.05 : 0)))
        .onHover { over = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var under: Text {
        let held = thing.held == nil ? thing.kids.filter { $0.held != nil } : []
        if held.isEmpty { return about }
        let who = Array(Set(held.flatMap(\.holders))).sorted()
        let word = "\(Words.bytes(held.reduce(0) { $0 + $1.disk })) in use" + (who.isEmpty ? "" : " by \(Words.list(who))")
        return Text(word).foregroundColor(Theme.warn) + Text("  ") + about
    }
    private var about: Text {
        let ticks = store.ticks(in: thing).sorted { $0.gives > $1.gives }
        if thing.act == nil, let first = ticks.first {
            let more = ticks.count > 1 ? " and \(ticks.count - 1) more" : ""
            let sum = ticks.reduce(0) { $0 + $1.gives }
            return Text(sum > 0 ? "\(Words.bytes(sum)) ticked" : "Ticked").foregroundColor(Theme.good).fontWeight(.semibold) + Text("  \(first.name)\(more)").foregroundColor(.secondary)
        }
        if thing.held != nil {
            return Text(thing.holders.isEmpty ? "In use" : "In use by \(Words.list(thing.holders))").foregroundColor(Theme.warn)
        }
        if let stays = thing.stays { return Text(stays).foregroundColor(.secondary) }
        if thing.unknown { return Text("On disk; what it gives back is not known").foregroundColor(.secondary) }
        let unused = thing.section == .call ? store.unused(thing) : []
        if !unused.isEmpty { return Text("\(Words.bytes(unused.reduce(0) { $0 + $1.gives })) untouched for 3 months").foregroundColor(.secondary) }
        if thing.section == .yours { return Text(thing.used.map { "Changed \(Words.ago($0))" } ?? "").foregroundColor(.secondary) }
        return Text(thing.note ?? thing.lost).foregroundColor(.secondary)
    }
}
