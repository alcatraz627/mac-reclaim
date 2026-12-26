import ClaudeMacKit
import SwiftUI

/// The disk as a ring: what stays, what is yours, what could go, and the free room as the gap that is
/// left. What is ticked stands out from it, and the figure in the middle is the room there will be.
struct DiskRing: View {
    @ObservedObject var store: Store
    @Binding var over: Thing.Section?
    /// Smaller where the window is short.
    var low = false
    private var side: CGFloat { low ? 98 : 132 }

    private struct Part: Identifiable { let section: Thing.Section, from: Double, to: Double; var id: String { section.rawValue } }

    private func parts() -> (still: [Part], going: (from: Double, to: Double)?) {
        guard store.report != nil else { return ([], nil) }
        // Shared files count more than once, so the parts are fitted to what is really used.
        let whole = Double(store.disk), used = Double(store.disk - store.free), sum = Double(store.things.reduce(0) { $0 + $1.disk })
        let fit = sum > used && sum > 0 ? used / sum : 1, going = store.chosen
        var at = 0.0, still: [Part] = []
        for section in [Thing.Section.stays, .yours, .call, .safe] {
            let all = store.things.filter { $0.section == section }.reduce(0) { $0 + $1.disk }
            let less = going.filter { $0.section == section }.reduce(0) { $0 + $1.gives }
            let share = Double(max(all - less, 0)) / whole * fit
            still.append(Part(section: section, from: at, to: at + share))
            at += share
        }
        let gone = Double(store.chosenBytes) / whole * fit
        return (still, gone > 0 ? (at, at + gone) : nil)
    }

    var body: some View {
        let all = parts(), more = store.chosenBytes - store.chosenLater
        ZStack {
            Arc(from: 0, to: 1, thick: 0.15).fill(Paint.track).padding(5.pt)
            ForEach(all.still) { part in
                Arc(from: part.from, to: part.to, thick: 0.15, gap: part.to - part.from > 0.004 ? 1.6 : 0)
                    .fill(Theme.fill(part.section)).padding(5.pt)
                    .opacity(over == nil || over == part.section ? 1 : 0.35)
                    .onHover { if $0 { over = part.section } else if over == part.section { over = nil } }
            }
            if let going = all.going {
                let arc = Arc(from: going.from, to: going.to, thick: 0.15, gap: 1.6)
                arc.fill(Theme.fill(.safe).opacity(0.28))
                    .overlay(Stripes(gap: 6).stroke(Theme.fill(.safe), lineWidth: 2.4).mask(arc))
                    .overlay(arc.stroke(Theme.fill(.safe), lineWidth: 1))
                    .transition(.opacity)
            }
            middle(more)
        }
        .frame(width: side.pt, height: side.pt)
        .animation(KitMotion.slow, value: store.chosenBytes)
        .animation(KitMotion.fast, value: over)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Thing.Section.allCases.map { s in "\(s.title) \(Words.bytes(store.total(s)))" }.joined(separator: ", "))
    }

    @ViewBuilder private func middle(_ more: Int64) -> some View {
        if let report = store.report {
            let room = Words.room(report.freeBytes + max(more, 0)).split(separator: " ")
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 3.pt) {
                    Text(room.first ?? "").font(Theme.font(low ? 19 : 29, .semibold)).monospacedDigit().contentTransition(.identity)
                    Text(room.last ?? "").font(Theme.font(low ? 9.5 : 12, .medium)).foregroundStyle(more > 0 ? Paint.green : Paint.ink2)
                }
                .foregroundStyle(more > 0 ? Paint.green : Paint.ink)
                Text(more > 0 ? "free after" : "free").font(Theme.font(low ? 11 : 12)).foregroundStyle(Paint.ink2)
            }
            .lineLimit(1).fixedSize()
        } else {
            Text("Reading").font(Theme.font(13)).foregroundStyle(Paint.ink2)
        }
    }
}

/// A stretch of a ring, from one share of a turn to another, starting at the top.
struct Arc: Shape {
    var from: Double, to: Double
    /// Of the whole width.
    let thick: Double
    /// Points left open at each end, the same at the inside and the outside.
    var gap: CGFloat = 0
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(from, to) }
        set { (from, to) = (newValue.first, newValue.second) }
    }
    func path(in rect: CGRect) -> Path {
        let outer = min(rect.width, rect.height) / 2, inner = outer - outer * 2 * thick, mid = CGPoint(x: rect.midX, y: rect.midY)
        guard to > from else { return Path() }
        if to - from >= 0.9999 {
            var p = Path()
            p.addArc(center: mid, radius: outer, startAngle: .zero, endAngle: .degrees(360), clockwise: false)
            p.closeSubpath()
            p.addArc(center: mid, radius: inner, startAngle: .degrees(360), endAngle: .zero, clockwise: true)
            p.closeSubpath()
            return p
        }
        func angle(_ share: Double, _ radius: CGFloat, _ side: CGFloat) -> Angle { .radians(share * 2 * .pi - .pi / 2 + Double(side * gap / 2 / radius)) }
        guard (to - from) * 2 * .pi * inner > gap else { return Path() }
        var p = Path()
        p.addArc(center: mid, radius: outer, startAngle: angle(from, outer, 1), endAngle: angle(to, outer, -1), clockwise: false)
        p.addArc(center: mid, radius: inner, startAngle: angle(to, inner, -1), endAngle: angle(from, inner, 1), clockwise: true)
        p.closeSubpath()
        return p
    }
}

/// The app's icon in Settings, with this disk's own shares in its ring.
struct LiveIcon: View {
    @ObservedObject var store: Store
    var body: some View {
        GeometryReader { space in
            let side = min(space.size.width, space.size.height), whole = Double(store.disk)
            let shape = RoundedRectangle(cornerRadius: side * 0.225, style: .continuous)
            ZStack {
                shape.fill(LinearGradient(colors: [Color(red: 0.17, green: 0.19, blue: 0.25), Color(red: 0.07, green: 0.08, blue: 0.11)], startPoint: .top, endPoint: .bottom))
                Arc(from: 0, to: 1, thick: 0.17).fill(.white.opacity(0.09)).padding(side * 0.16)
                ForEach(shares(whole), id: \.0) { section, from, to in
                    Arc(from: from, to: to, thick: 0.17, gap: side * 0.02).fill(colour(section)).padding(side * 0.16)
                }
                Circle().fill(.white.opacity(0.9)).frame(width: side * 0.14, height: side * 0.14)
            }
        }
        .accessibilityHidden(true)
    }
    private func shares(_ whole: Double) -> [(Thing.Section, Double, Double)] {
        var at = 0.0, out: [(Thing.Section, Double, Double)] = []
        for section in Thing.Section.allCases.reversed() {
            let share = store.report == nil ? 0.17 : Double(store.total(section)) / whole
            out.append((section, at, min(at + share, 1)))
            at += share
        }
        return out
    }
    /// The icon is dark in both themes.
    private func colour(_ section: Thing.Section) -> Color {
        switch section {
        case .safe: return Color(red: 0.30, green: 0.78, blue: 0.56)
        case .call: return Color(red: 0.64, green: 0.56, blue: 0.94)
        case .yours: return Color(red: 0.42, green: 0.64, blue: 0.97)
        case .stays: return Color(red: 0.42, green: 0.45, blue: 0.53)
        }
    }
}
