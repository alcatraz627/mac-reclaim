import ClaudeMacKit
import SwiftUI

/// The one question before anything goes: what, how much, and where to.
struct AskCard: View {
    @ObservedObject var store: Store
    let plan: Plan

    var body: some View {
        let gone = plan.steps.filter { !$0.trash }, trash = plan.steps.filter(\.trash), shape = RoundedRectangle(cornerRadius: 14.pt, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 13.pt) {
                KitTile("trash", Paint.bad, side: 40)
                Text(plan.gives > 0 ? "Clear \(Words.room(plan.gives))\(plan.unknown ? " and more" : "")?" : "Clear \(Words.count(plan.things.count, "thing"))?")
                    .font(Theme.font(19, .semibold)).foregroundStyle(Paint.ink).monospacedDigit()
            }
            .padding(.horizontal, 18.pt).padding(.top, 18.pt).padding(.bottom, 14.pt)
            // Both ways it can go, with what each takes, whatever is scrolled out of sight.
            HStack(spacing: 10.pt) {
                if !gone.isEmpty { way("Deleted now, no undo", "bolt.fill", Paint.bad, gone) }
                if !trash.isEmpty { way("To the Trash for 7 days", "arrow.uturn.backward", Paint.violet, trash) }
            }
            .padding(.horizontal, 18.pt).padding(.bottom, 14.pt)
            Rectangle().fill(Paint.line).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !gone.isEmpty { part(trash.isEmpty ? nil : "Deleted now", gone) }
                    if !trash.isEmpty { part(gone.isEmpty ? nil : "To the Trash", trash) }
                }
            }
            .frame(height: tall([gone, trash].filter { !$0.isEmpty }.map(lines)))
            Rectangle().fill(Paint.line).frame(height: 1)
            HStack(spacing: 8.pt) {
                Button { store.copy(plan.shown) } label: { Label("Copy command", systemImage: "terminal") }.buttonStyle(KitButton(tint: Paint.ink2)).help("⌘C").padding(.leading, -8.pt)
                Spacer()
                Button { store.asking = nil } label: { Text("Cancel") }.buttonStyle(KitButton(.soft)).help("esc")
                Button { store.confirm() } label: { Label("Clear", systemImage: "trash") }.buttonStyle(KitButton(.main, tint: Paint.bad)).help("⌘⏎")
            }
            .padding(.horizontal, 18.pt).frame(height: 58.pt)
        }
        .frame(width: 470.pt)
        .background(shape.fill(Paint.ground))
        .overlay(shape.strokeBorder(Paint.line, lineWidth: 1))
        .clipShape(shape)
        .shadow(color: .black.opacity(0.38), radius: 30.pt, y: 12.pt)
        .padding(20.pt)
    }

    /// A few things by name; hundreds of build folders as one line.
    private func rows(_ step: Plan.Step) -> [(id: String, name: String, note: String, bytes: Int64?, symbol: String)] {
        if step.things.count > 12 { return [(step.id, step.name, Words.count(step.things.count, "folder"), step.gives, Theme.symbol(step.things[0]))] }
        return step.things.map { thing in
            var note = thing.lost
            if step.kind == "trash", !store.trashed.isEmpty { note += ". \(store.trashed.count) could still be put back" }
            else if step.kind != nil, !thing.name.hasPrefix(step.name) { note = note.isEmpty ? step.name : "\(step.name). \(note)" }
            return (thing.id, thing.name, note, thing.unknown ? nil : thing.gives, Theme.symbol(thing))
        }
    }
    private func lines(_ steps: [Plan.Step]) -> Int { steps.reduce(0) { $0 + rows($1).count } }

    private static let row: CGFloat = 48, head: CGFloat = 32
    /// As tall as what is in it, or as many whole rows as there is room for: never half of one.
    private func tall(_ parts: [Int]) -> CGFloat {
        var at: CGFloat = 0, fits: CGFloat = 0
        for count in parts {
            if parts.count > 1 { at += Self.head }
            for _ in 0..<count { at += Self.row; if at <= 392 { fits = at } }
        }
        return fits.pt
    }

    private func way(_ title: String, _ symbol: String, _ tint: Color, _ steps: [Plan.Step]) -> some View {
        let sum = steps.reduce(0) { $0 + $1.gives }, shape = RoundedRectangle(cornerRadius: 9.pt, style: .continuous)
        return VStack(alignment: .leading, spacing: 3.pt) {
            Text(sum > 0 ? Words.room(sum) : Words.count(lines(steps), "thing")).font(Theme.font(17, .semibold)).foregroundStyle(Paint.ink).monospacedDigit()
            HStack(spacing: 5.pt) {
                Image(systemName: symbol).font(Theme.font(10, .semibold))
                Text(title).font(Theme.font(12, .medium)).lineLimit(1)
            }
            .foregroundStyle(tint)
        }
        .padding(.horizontal, 12.pt).frame(maxWidth: .infinity, alignment: .leading).frame(height: 54.pt)
        .background(shape.fill(tint.opacity(0.10))).overlay(shape.strokeBorder(tint.opacity(0.22), lineWidth: 1))
    }

    private func part(_ title: String?, _ steps: [Plan.Step]) -> some View {
        let list = steps.flatMap(rows).sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) }
        return VStack(alignment: .leading, spacing: 0) {
            if let title {
                KitHead(title, note: Words.count(list.count, "thing")).padding(.horizontal, 18.pt)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: Self.head.pt).background(Paint.side)
                    .overlay(alignment: .bottom) { Rectangle().fill(Paint.line).frame(height: 1) }
            }
            VStack(spacing: 0) {
                ForEach(list, id: \.id) { row in
                    HStack(spacing: 11.pt) {
                        KitTile(row.symbol, Paint.slate, side: 28)
                        VStack(alignment: .leading, spacing: 1.5.pt) {
                            Text(row.name).font(Theme.font(13, .medium)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                            if !row.note.isEmpty { Text(row.note).font(Theme.font(12)).foregroundStyle(Paint.ink3).lineLimit(1) }
                        }
                        Spacer(minLength: 4.pt)
                        Text(Words.bytes(row.bytes)).font(Theme.font(13)).foregroundStyle(Paint.ink2).monospacedDigit().frame(width: 66.pt, alignment: .trailing)
                    }
                    .padding(.horizontal, 18.pt).frame(height: Self.row.pt)
                    .overlay(alignment: .bottom) { if row.id != list.last?.id { Rectangle().fill(Paint.line).frame(height: 1).padding(.leading, 57.pt) } }
                }
            }
        }
    }
}
