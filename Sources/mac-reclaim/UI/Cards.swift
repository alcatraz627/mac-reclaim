import ClaudeMacKit
import SwiftUI

private struct Card<Content: View>: View {
    var width: CGFloat = 500
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12.pt) { content }
            .padding(18.pt)
            .frame(width: width.pt)
            .background(RoundedRectangle(cornerRadius: 14.pt, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 14.pt, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            .shadow(color: .black.opacity(0.3), radius: 24.pt, y: 8.pt)
            .padding(20.pt)
    }
}

/// The one question before anything goes: what, how much, and where to.
struct AskCard: View {
    @ObservedObject var store: Store
    let plan: Plan

    var body: some View {
        Card(width: 452) {
            Text(plan.gives > 0 ? "Clear \(Words.room(plan.gives))\(plan.unknown ? " and more" : "")?" : "Clear \(Words.count(plan.things.count, "thing"))?").font(Theme.font(17, .semibold)).monospacedDigit()
            let gone = plan.steps.filter { !$0.trash }, trash = plan.steps.filter(\.trash)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !gone.isEmpty { part("Deleted now, no undo", gone) }
                    if !trash.isEmpty { part("To the Trash for 7 days", trash) }
                }
            }
            .frame(height: min(CGFloat(lines(gone) + lines(trash)) * 40.ft + CGFloat((gone.isEmpty ? 0 : 1) + (trash.isEmpty ? 0 : 1)) * 34.ft, 430.pt))
            HStack(spacing: 8.pt) {
                Button { store.copy(plan.shown) } label: { Label("Copy command", systemImage: "doc.on.doc") }
                    .buttonStyle(QuietButton(tint: .secondary)).help("⌘C")
                Spacer()
                Button { store.asking = nil } label: { Text("Cancel") }.buttonStyle(QuietButton(tint: .primary, rest: 0.08)).help("esc")
                Button { store.confirm() } label: { Label("Clear", systemImage: "trash") }.buttonStyle(MainButton(colour: Theme.danger)).help("⌘⏎")
            }
        }
    }

    /// A few things by name; hundreds of build folders as one line.
    private func rows(_ step: Plan.Step) -> [(id: String, name: String, note: String, bytes: Int64?)] {
        if step.things.count > 12 { return [(step.id, step.name, Words.count(step.things.count, "folder"), step.gives)] }
        return step.things.map { thing in
            var note = thing.lost
            if step.kind == "trash", !store.trashed.isEmpty { note += ". \(store.trashed.count) could still be put back" }
            else if step.kind != nil, !thing.name.hasPrefix(step.name) { note = note.isEmpty ? step.name : "\(step.name). \(note)" }
            return (thing.id, thing.name, note, thing.unknown ? nil : thing.gives)
        }
    }
    private func lines(_ steps: [Plan.Step]) -> Int { steps.reduce(0) { $0 + rows($1).count } }

    private func part(_ title: String, _ steps: [Plan.Step]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(Theme.font(12.5, .semibold))
                Spacer()
                let sum = steps.reduce(0) { $0 + $1.gives }
                Text(sum > 0 ? Words.bytes(sum) : "").font(Theme.font(12.5, .semibold)).monospacedDigit()
            }
            .padding(.top, 8.pt).padding(.bottom, 4.pt)
            ForEach(steps.flatMap(rows).sorted { ($0.bytes ?? 0) > ($1.bytes ?? 0) }, id: \.id) { row in
                HStack(spacing: 10.pt) {
                    VStack(alignment: .leading, spacing: 1.pt) {
                        Text(row.name).font(Theme.font(13, .medium)).lineLimit(1).truncationMode(.middle)
                        if !row.note.isEmpty { Text(row.note).font(Theme.font(12)).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 4.pt)
                    Text(Words.bytes(row.bytes)).font(Theme.font(13)).foregroundStyle(.secondary).monospacedDigit().frame(width: 66.pt, alignment: .trailing)
                }
                .frame(height: 40.ft)
            }
        }
        .padding(.trailing, 4.pt)
    }
}

struct SettingsCard: View {
    @ObservedObject var store: Store
    @ObservedObject var look: LookStore

    var body: some View {
        Card(width: 460) {
            HStack {
                Text("Settings").font(Theme.font(17, .bold))
                Spacer()
                close
            }
            row("Appearance") {
                Picker("Appearance", selection: $look.look) {
                    ForEach(SettingsKit.Look.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            row("Text size") {
                Picker("Text size", selection: $look.size) {
                    ForEach(LookStore.sizes) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            row("Full Disk Access") {
                HStack {
                    Text(access).font(Theme.font(12)).foregroundStyle(.secondary)
                    Spacer()
                    Button { store.reveal(Theme.fullDiskAccess) } label: {
                        Label("Privacy settings", systemImage: "lock.open")
                    }
                    .buttonStyle(QuietButton(rest: 0.1))
                }
            }
            Divider()
            row("Command") {
                Text(store.runner.path.isEmpty ? "Not installed" : "zreclaim \(store.version) \u{00B7} \(Words.short(store.runner.path, home: NSHomeDirectory()))")
                    .font(Theme.font(11.5)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    .help(store.runner.path)
            }
            CommandBox(text: "zreclaim home", copy: store.copy)
            row("mac-reclaim") {
                Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")")
                    .font(Theme.font(11.5)).foregroundStyle(.secondary)
            }
        }
    }

    private var access: String {
        guard let report = store.report else { return "Not checked" }
        return report.unseen.isEmpty ? "Everything looked at" : "\(Words.count(report.unseen.count, "place")) not looked at"
    }

    private var close: some View {
        Button { store.overlay = nil } label: { Image(systemName: "xmark") }
            .buttonStyle(QuietButton(tint: .secondary)).help("Close (esc)").accessibilityLabel("Close")
    }

    private func row<V: View>(_ name: String, @ViewBuilder _ content: () -> V) -> some View {
        HStack(spacing: 10.pt) {
            Text(name).font(Theme.font(12.5, .medium)).frame(width: 110.pt, alignment: .leading)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct KeysCard: View {
    @ObservedObject var store: Store
    var body: some View {
        Card(width: 420) {
            HStack {
                Text("Keys").font(Theme.font(17, .bold))
                Spacer()
                Button { store.overlay = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(QuietButton(tint: .secondary)).help("Close (esc)").accessibilityLabel("Close")
            }
            VStack(spacing: 3.pt) {
                ForEach(KeyMap.listed, id: \.title) { entry in
                    HStack {
                        Text(entry.title).font(Theme.font(12))
                        Spacer()
                        Text(entry.keys).font(Theme.font(12, .medium, mono: true)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
