import ClaudeMacKit
import SwiftUI

/// What is on the Mac, by what losing it costs.
struct ThingList: View {
    @ObservedObject var store: Store

    var body: some View {
        let top = Double(max(store.rows.filter { $0.section != .stays }.map(\.weight).max() ?? 1, 1))
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    if store.rows.isEmpty { empty }
                    ForEach(Thing.Section.allCases, id: \.self) { section in
                        let rows = store.rows(section)
                        if !rows.isEmpty {
                            Section { ForEach(rows) { ThingRow(store: store, thing: $0, share: Double($0.weight) / top).id($0.id) } } header: { header(section, rows).id(section) }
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
            .onChange(of: store.jump) { _, to in
                guard let to else { return }
                withAnimation(KitMotion.slow) { proxy.scrollTo(to, anchor: .top) }
                store.jump = nil
            }
        }
    }

    private func header(_ section: Thing.Section, _ rows: [Thing]) -> some View {
        let takes = rows.flatMap(\.takes), on = takes.filter { store.ticked[$0.id] != nil }.count
        return HStack(spacing: 10.pt) {
            Group {
                if section == .safe, store.query.isEmpty, !takes.isEmpty {
                    KitTick(on == takes.count ? .all : on > 0 ? .some : .none, section.title) { store.toggle(section) }
                } else { Color.clear.frame(width: 16.pt, height: 16.pt) }
            }
            Image(systemName: Theme.symbol(section)).font(Theme.font(13, .semibold)).foregroundStyle(Theme.colour(section)).frame(width: 28.pt)
            Text(section.title).font(Theme.font(14.5, .semibold)).foregroundStyle(Paint.ink).fixedSize()
            // Said whole or not at all.
            ViewThatFits(in: .horizontal) {
                Text(section.under).font(Theme.font(12.5)).foregroundStyle(Paint.ink3).fixedSize()
                Color.clear.frame(width: 0, height: 1)
            }
            Spacer(minLength: 0)
            let all = rows.reduce(0) { $0 + $1.disk }, goes = takes.reduce(0) { $0 + $1.gives }
            // Some of it is in use, so what can go and what is there are two figures.
            if section == .safe, goes < all { Text("\(Words.room(goes)) of").font(Theme.font(13)).foregroundStyle(Paint.ink2).monospacedDigit().fixedSize().padding(.trailing, -5.pt) }
            Text(Words.room(all)).font(Theme.font(13, .semibold)).foregroundStyle(Theme.colour(section)).monospacedDigit().fixedSize()
        }
        .lineLimit(1)
        .padding(.leading, 10.pt).padding(.trailing, 30.pt).padding(.top, 16.pt).padding(.bottom, 7.pt)
        .background(Paint.ground)
        // Rows fade out under it, and at rest none is close enough to be touched.
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                Rectangle().fill(Paint.line).frame(height: 1)
                LinearGradient(stops: [.init(color: Paint.ground, location: 0.15), .init(color: Paint.ground.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 11.pt)
            }
            .offset(y: 11.pt).padding(.horizontal, -12.pt).allowsHitTesting(false)
        }
        .padding(.bottom, 8.pt)
    }

    /// Any file at all, whatever its size.
    private var inFinder: some View {
        Button { store.find(store.query) } label: { Label("Find \u{201C}\(store.query)\u{201D} in Finder", systemImage: "magnifyingglass") }
            .buttonStyle(KitButton(tint: Paint.app)).frame(maxWidth: .infinity).padding(.vertical, 10.pt)
    }

    @ViewBuilder private var empty: some View {
        if store.scanStarted != nil || store.phase == .loading {
            ForEach(0..<9, id: \.self) { i in
                HStack(spacing: 10.pt) {
                    RoundedRectangle(cornerRadius: 7.pt, style: .continuous).frame(width: 28.pt, height: 28.pt)
                    VStack(alignment: .leading, spacing: 6.pt) {
                        Capsule().frame(width: (110 + CGFloat((i * 47) % 110)).pt, height: 9.pt)
                        Capsule().frame(width: (70 + CGFloat((i * 31) % 60)).pt, height: 7.pt).opacity(0.7)
                    }
                    Spacer()
                    Capsule().frame(width: 54.pt, height: 9.pt)
                }
                .foregroundStyle(Paint.track)
                .padding(.leading, 36.pt).padding(.trailing, 30.pt).frame(height: 48.pt)
            }
            .padding(.top, 10.pt)
        } else {
            KitEmpty(store.query.isEmpty ? "checkmark.seal" : "magnifyingglass",
                     store.query.isEmpty ? "Nothing found" : "Nothing over 1 GB is named \u{201C}\(store.query)\u{201D}").frame(maxWidth: .infinity).padding(.top, 40.pt)
        }
    }
}

/// The ground of a row: a wash when chosen, a shade under the pointer. Nothing in the row moves.
struct RowGround: ViewModifier {
    let chosen: Bool, over: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9.pt, style: .continuous)
        content.background(shape.fill(chosen ? Paint.app.opacity(0.14) : over ? Paint.hover : .clear).overlay(shape.strokeBorder(Paint.app.opacity(chosen ? 0.30 : 0), lineWidth: 1)))
    }
}

private struct ThingRow: View {
    @ObservedObject var store: Store
    let thing: Thing
    let share: Double
    @State private var over = false

    var body: some View {
        let chosen = store.trail.first == thing.id && store.page == .now
        HStack(spacing: 10.pt) {
            Group {
                if thing.stays == nil && (thing.act != nil || !thing.takes.isEmpty) || store.tick(thing) == .some {
                    KitTick(store.tick(thing).box, thing.name) { store.toggle(thing) }
                } else { Color.clear.frame(width: 16.pt, height: 16.pt) }
            }
            Button { if chosen && store.trail.count == 1 { store.up(to: -1) } else { store.open(thing) } } label: { face }
                .buttonStyle(.plain)
        }
        .padding(.leading, 10.pt)
        .opacity(store.stale.contains(thing.id) ? 0.5 : 1)
        .modifier(RowGround(chosen: chosen, over: over))
        .onHover { over = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var face: some View {
        HStack(spacing: 10.pt) {
            thing.tile()
            VStack(alignment: .leading, spacing: 2.pt) {
                Text(thing.name).font(Theme.font(13.5, .medium)).foregroundStyle(Paint.ink).lineLimit(2)
                under.font(Theme.font(12)).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 6.pt)
            if thing.section != .stays { KitBar(share, Theme.fill(thing.section).opacity(thing.held == nil ? 1 : 0.4)).frame(width: 64.pt) }
            Text(Words.room(thing.weight)).font(Theme.font(13.5, .semibold)).foregroundStyle(Paint.ink).monospacedDigit().fixedSize().frame(minWidth: 58.pt, alignment: .trailing)
            Image(systemName: "chevron.right").font(Theme.font(9.5, .semibold)).foregroundStyle(Paint.ink3.opacity(over ? 1 : 0.55)).frame(width: 10.pt)
        }
        .padding(.trailing, 10.pt).padding(.vertical, 6.pt).frame(minHeight: 48.pt).contentShape(Rectangle())
    }

    private var under: Text {
        let held = thing.held == nil ? thing.kids.filter { $0.held != nil } : []
        if held.isEmpty { return about }
        let who = Array(Set(held.flatMap(\.holders))).sorted()
        let word = "\(Words.bytes(held.reduce(0) { $0 + $1.disk })) in use" + (who.isEmpty ? "" : " by \(Words.list(who))")
        // What is ticked in it is said before what holds the rest.
        return store.ticks(in: thing).isEmpty ? Text(word).foregroundColor(Paint.amber) : about
    }
    private var about: Text {
        let ticks = store.ticks(in: thing).sorted { $0.gives > $1.gives }
        if thing.act == nil, let first = ticks.first {
            let more = ticks.count > 1 ? " and \(ticks.count - 1) more" : ""
            let sum = ticks.reduce(0) { $0 + $1.gives }
            return Text(sum > 0 ? "\(Words.bytes(sum)) ticked" : "Ticked").foregroundColor(Paint.app).fontWeight(.semibold) + Text("  \(first.name)\(more)").foregroundColor(Paint.ink3)
        }
        if thing.held != nil {
            return Text(thing.holders.isEmpty ? "In use" : "In use by \(Words.list(thing.holders))").foregroundColor(Paint.amber)
        }
        if let stays = thing.stays { return Text(stays).foregroundColor(Paint.ink3) }
        if thing.unknown { return Text("On disk; what it gives back is not known").foregroundColor(Paint.ink3) }
        let unused = thing.section == .call ? store.unused(thing) : []
        if !unused.isEmpty { return Text("\(Words.bytes(unused.reduce(0) { $0 + $1.gives })) untouched for \(store.idleWords)").foregroundColor(Paint.ink3) }
        if thing.section == .yours { return Text(thing.used.map { "Changed \(Words.ago($0))" } ?? "").foregroundColor(Paint.ink3) }
        return Text(thing.note ?? thing.lost).foregroundColor(Paint.ink3)
    }
}

extension Store.Tick {
    var box: KitTick.State {
        switch self {
        case .off: return .off
        case .none: return .none
        case .some: return .some
        case .all: return .all
        }
    }
}
