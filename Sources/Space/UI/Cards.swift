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

/// The one question before anything goes: what, how much, what it costs, where it goes, and the command.
struct ConfirmCard: View {
    @ObservedObject var store: Store
    let plan: Plan

    var body: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text(plan.title).font(Theme.font(17, .bold)).lineLimit(2).truncationMode(.middle)
                Spacer()
                Text(Words.bytes(plan.bytes)).font(Theme.font(17, .bold)).monospacedDigit().fixedSize()
            }
            VStack(spacing: 0) {
                ForEach(plan.steps) { step in
                    if plan.steps.count > 1 {
                        line(step.name, step.lost, Words.bytes(step.bytes), going(step))
                    } else {
                        ForEach(step.targets.prefix(6)) { target in
                            line(target.name, nil, Words.bytes(target.bytes), nil)
                        }
                        if step.targets.count > 6 {
                            Text("\(step.targets.count - 6) more").font(Theme.font(11)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3.pt)
                        }
                    }
                }
            }
            if let step = plan.steps.first, plan.steps.count == 1 {
                VStack(alignment: .leading, spacing: 4.pt) {
                    fact("If cleared", step.lost)
                    fact("Goes", step.to == "trash" ? "To the Trash" : "Gone at once")
                    if let tool = step.tool { fact("Runs", tool) }
                    if step.frees == "part" { fact("Keeps", "What is still linked") }
                    if step.kept > 0 { fact("Kept", "\(step.kept) in use") }
                }
            }
            CommandBox(text: plan.shown, copy: store.copy)
            HStack {
                Spacer()
                Button { store.plan = nil } label: { Text("Cancel  esc") }
                    .buttonStyle(QuietButton(tint: .primary, rest: 0.08))
                Button { store.confirm() } label: { Label("Clear  ⌘⏎", systemImage: "trash") }
                    .buttonStyle(Solid(colour: Theme.danger))
            }
        }
    }

    private func going(_ step: Plan.Step) -> String? {
        var parts: [String] = []
        if step.to == "trash" { parts.append("to the Trash") }
        if step.frees == "part" { parts.append("keeps linked files") }
        if step.kept > 0 { parts.append("\(step.kept) in use, kept") }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    private func line(_ name: String, _ under: String?, _ size: String, _ note: String?) -> some View {
        HStack(spacing: 8.pt) {
            VStack(alignment: .leading, spacing: 1.pt) {
                Text(name).font(Theme.font(12.5, .medium)).lineLimit(1).truncationMode(.middle)
                if let under {
                    Text([under, note].compactMap { $0 }.joined(separator: " \u{00B7} ")).font(Theme.font(10.5)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8.pt)
            Text(size).font(Theme.font(12)).monospacedDigit().fixedSize()
        }
        .padding(.vertical, 4.pt)
    }

    private func fact(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8.pt) {
            Text(name).font(Theme.font(11, .semibold)).foregroundStyle(.secondary).frame(width: 64.pt, alignment: .leading)
            Text(value).font(Theme.font(12)).lineLimit(2)
        }
    }

    private struct Solid: ButtonStyle {
        let colour: Color
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(Theme.font(12, .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12.pt).padding(.vertical, 5.pt)
                .background(RoundedRectangle(cornerRadius: 7.pt, style: .continuous).fill(colour.opacity(configuration.isPressed ? 0.8 : 1)))
        }
    }
}

/// A clear on its way, then what it did. It stays at the foot, so the disk above can be watched.
struct Banner: View {
    @ObservedObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 6.pt) {
            if let clearing = store.clearing { running(clearing) }
            else if let outcome = store.outcome { done(outcome) }
        }
        .padding(.horizontal, 14.pt).padding(.vertical, 10.pt)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.11))
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var tint: Color {
        guard let outcome = store.outcome, store.clearing == nil else { return .accentColor }
        return !outcome.failed.isEmpty || !outcome.errors.isEmpty ? Theme.danger : outcome.refused.isEmpty ? Theme.good : Theme.warn
    }

    private func running(_ clearing: Store.Clearing) -> some View {
        let step = clearing.plan.steps[min(clearing.at, clearing.plan.steps.count - 1)]
        return HStack(spacing: 10.pt) {
            ProgressView().controlSize(.small)
            Text("Clearing \(step.name)").font(Theme.font(13, .semibold)).lineLimit(1)
            if clearing.plan.steps.count > 1 {
                Text("\(min(clearing.at + 1, clearing.plan.steps.count)) of \(clearing.plan.steps.count)")
                    .font(Theme.font(12)).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            TimelineView(.periodic(from: clearing.started, by: 1)) { tick in
                Text("\(max(Int(tick.date.timeIntervalSince(clearing.started)), 0)) s")
                    .font(Theme.font(12)).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private func done(_ outcome: Outcome) -> some View {
        VStack(alignment: .leading, spacing: 6.pt) {
            HStack(spacing: 10.pt) {
                Mark(good: outcome.clean, colour: tint)
                Text(outcome.headline).font(Theme.font(14, .bold)).monospacedDigit()
                if let under = outcome.under { Text(under).font(Theme.font(12)).foregroundStyle(.secondary) }
                Spacer()
                Button { store.outcome = nil } label: { Image(systemName: "xmark") }
                    .buttonStyle(QuietButton(tint: .secondary)).help("Close (esc)").accessibilityLabel("Close")
            }
            let lines = outcome.failed + outcome.refused
            if !lines.isEmpty || !outcome.errors.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 3.pt) {
                        ForEach(outcome.errors, id: \.self) { Text($0).font(Theme.font(11.5)) }
                        ForEach(lines) { line in
                            HStack(alignment: .firstTextBaseline, spacing: 6.pt) {
                                Text("\(line.kind) \u{00B7} \(line.item)").font(Theme.font(11.5, .medium)).lineLimit(1).truncationMode(.middle)
                                Text(line.why).font(Theme.font(11.5)).foregroundStyle(.secondary).lineLimit(1).help(line.why)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: min(CGFloat(lines.count + outcome.errors.count), 5) * 18.ft)
            }
        }
    }

    /// A tick that draws itself once; a warning sign when something was kept or failed.
    private struct Mark: View {
        let good: Bool, colour: Color
        @State private var drawn = KitMotion.still
        var body: some View {
            Group {
                if good {
                    Path { p in
                        p.move(to: CGPoint(x: 4.pt, y: 9.5.pt))
                        p.addLine(to: CGPoint(x: 7.8.pt, y: 13.pt))
                        p.addLine(to: CGPoint(x: 14.pt, y: 5.5.pt))
                    }
                    .trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(colour, style: StrokeStyle(lineWidth: 2.2.pt, lineCap: .round, lineJoin: .round))
                    .background(Circle().strokeBorder(colour.opacity(0.45), lineWidth: 1.5.pt))
                    .frame(width: 18.pt, height: 18.pt)
                    .onAppear { withAnimation(.easeOut(duration: 0.45 * (KitMotion.still ? 0 : 1)).delay(0.1)) { drawn = true } }
                } else {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(colour).font(Theme.font(14))
                }
            }
        }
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
                    Button { store.reveal(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!) } label: {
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
            row("Space") {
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
                ForEach(KeyMap.listed, id: \.keys) { entry in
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
