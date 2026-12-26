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
            .padding(.horizontal, 18.pt).padding(.top, 18.pt).padding(.bottom, 12.pt)
            ScrollView {
                VStack(alignment: .leading, spacing: 12.pt) {
                    if !gone.isEmpty { part("Deleted now, no undo", "bolt", Paint.bad, gone) }
                    if !trash.isEmpty { part("To the Trash for 7 days", "arrow.uturn.backward", Paint.violet, trash) }
                }
                .padding(.horizontal, 18.pt).padding(.bottom, 14.pt)
            }
            .frame(height: min(CGFloat(lines(gone) + lines(trash)) * 46.pt + CGFloat((gone.isEmpty ? 0 : 1) + (trash.isEmpty ? 0 : 1)) * 38.pt + 14.pt, 420.pt))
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

    private func part(_ title: String, _ symbol: String, _ tint: Color, _ steps: [Plan.Step]) -> some View {
        let list = steps.flatMap(rows).sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) }, sum = steps.reduce(0) { $0 + $1.gives }
        return VStack(alignment: .leading, spacing: 6.pt) {
            HStack(spacing: 6.pt) {
                Image(systemName: symbol).font(Theme.font(11, .semibold))
                Text(title).font(Theme.font(12.5, .semibold))
                Spacer()
                Text(sum > 0 ? Words.bytes(sum) : "").font(Theme.font(12.5, .semibold)).monospacedDigit().padding(.trailing, 12.pt)
            }
            .foregroundStyle(tint).padding(.leading, 2.pt).frame(height: 20.pt)
            VStack(spacing: 0) {
                ForEach(list, id: \.id) { row in
                    HStack(spacing: 10.pt) {
                        KitTile(row.symbol, tint, side: 26)
                        VStack(alignment: .leading, spacing: 1.5.pt) {
                            Text(row.name).font(Theme.font(13, .medium)).foregroundStyle(Paint.ink).lineLimit(1).truncationMode(.middle)
                            if !row.note.isEmpty { Text(row.note).font(Theme.font(12)).foregroundStyle(Paint.ink3).lineLimit(1) }
                        }
                        Spacer(minLength: 4.pt)
                        Text(Words.bytes(row.bytes)).font(Theme.font(13)).foregroundStyle(Paint.ink2).monospacedDigit().frame(width: 66.pt, alignment: .trailing)
                    }
                    .padding(.horizontal, 12.pt).frame(height: 46.pt)
                    .overlay(alignment: .bottom) { if row.id != list.last?.id { Rectangle().fill(Paint.line).frame(height: 1).padding(.leading, 48.pt) } }
                }
            }
            .modifier(KitCard())
        }
    }
}
