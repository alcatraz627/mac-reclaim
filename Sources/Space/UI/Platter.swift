import ClaudeMacKit
import SwiftUI

/// The disk as one ring: each kind a slice in its group's colour, the rest of the used space in
/// grey, and what is free left as empty track. Slices grow as a scan finds things and shrink when
/// they are cleared.
struct Platter: View {
    struct Slice: Identifiable, Equatable {
        /// A kind's id, or "outside".
        var id: String
        var group: String?
        var name: String
        var bytes: Int64
        var from: Double, to: Double
    }

    /// Where each slice sits, as shares of the whole disk, groups in the command's order. Sizes that
    /// add up to more than is used (shared files are counted more than once) are fitted to what is used.
    static func slices(_ report: Contract.Result) -> [Slice] {
        let disk = Double(max(report.diskBytes, 1))
        let used = Double(max(report.diskBytes - report.freeBytes, 0))
        let order = report.groups.map(\.id)
        let kinds = order.flatMap { g in report.kinds.filter { $0.group == g && ($0.bytes ?? 0) > 0 } }
        let sum = kinds.reduce(0.0) { $0 + Double($1.bytes ?? 0) }
        let fit = sum > used && sum > 0 ? used / sum : 1
        var at = 0.0
        var made: [Slice] = []
        for k in kinds {
            let share = Double(k.bytes ?? 0) * fit / disk
            made.append(Slice(id: k.id, group: k.group, name: k.name, bytes: k.bytes ?? 0, from: at, to: at + share))
            at += share
        }
        let outside = max(used - sum * fit, 0)
        if outside > 0 {
            made.append(Slice(id: "outside", group: nil, name: "Not measured", bytes: Int64(outside), from: at, to: at + outside / disk))
        }
        return made
    }

    @ObservedObject var store: Store
    let diameter: CGFloat
    @State private var over: String?

    private var slices: [Slice] { store.report.map(Self.slices) ?? [] }
    private var lit: String? { over ?? store.hot ?? selectedKind }
    private var selectedKind: String? {
        switch store.selectedRow {
        case .kind(let k, _): return k.id
        case .item(let k, _): return k.id
        default: return nil
        }
    }
    private var litGroup: String? { if case .group(let g) = store.selectedRow, over == nil, store.hot == nil { return g.id }; return nil }

    var body: some View {
        ZStack {
            Wedge(from: 0, to: 1, width: 0.21).fill(Theme.track)
            ForEach(slices) { slice in
                let lift = lit == slice.id || (litGroup != nil && slice.group == litGroup)
                let dim = (lit != nil || litGroup != nil) && !lift
                Wedge(from: slice.from, to: slice.to, width: lift ? 0.25 : 0.21, grow: lift ? 0.035 : 0, gap: gap(slice))
                    .fill(colour(slice).opacity(dim ? 0.3 : store.stale.contains(slice.id) ? 0.45 : 1))
                    .transition(.opacity)
            }
            center
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .animation(KitMotion.move, value: slices)
        .animation(KitMotion.fast, value: lit)
        .onContinuousHover { phase in
            guard case .active(let at) = phase else { over = nil; store.hot = nil; return }
            let found = hit(at)
            over = found
            store.hot = found
        }
        .onTapGesture { if let over, over != "outside" { store.jump(toKind: over) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Disk: " + slices.map { "\($0.name) \(Words.bytes($0.bytes))" }.joined(separator: ", "))
    }

    /// Kinds of one group touch with a hairline; groups stand a little apart.
    private func gap(_ slice: Slice) -> Double {
        guard let i = slices.firstIndex(of: slice), i + 1 < slices.count else { return 0 }
        return slices[i + 1].group == slice.group ? 0.0012 : 0.0055
    }

    private func colour(_ slice: Slice) -> Color {
        guard let group = slice.group else { return Theme.outside }
        let same = slices.filter { $0.group == group }
        // Every other kind in a group is a shade lighter, so neighbours stay apart.
        let odd = (same.firstIndex(of: slice) ?? 0) % 2 == 1
        return Theme.colour(group: group).opacity(odd ? 0.68 : 1)
    }

    private func hit(_ at: CGPoint) -> String? {
        let r = diameter / 2, dx = at.x - r, dy = at.y - r
        let far = (dx * dx + dy * dy).squareRoot()
        guard far <= r, far >= r * 0.68 else { return nil }
        var share = (atan2(dy, dx) * 180 / .pi + 90) / 360
        if share < 0 { share += 1 }
        return slices.first { share >= $0.from && share < $0.to }?.id
    }

    @ViewBuilder private var center: some View {
        VStack(spacing: 2.pt) {
            if let lit, let slice = slices.first(where: { $0.id == lit }) {
                Text(slice.name).font(Theme.font(12, .semibold)).multilineTextAlignment(.center).lineLimit(2)
                Text(Words.bytes(slice.bytes)).font(Theme.font(21, .bold)).monospacedDigit()
                if let kind = store.kind(slice.id) {
                    Text(kind.lost).font(Theme.font(10.5)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2)
                }
            } else if let started = store.scanStarted {
                ProgressView().controlSize(.small)
                Text("Scanning").font(Theme.font(14, .semibold))
                TimelineView(.periodic(from: started, by: 1)) { tick in
                    Text("\(max(Int(tick.date.timeIntervalSince(started)), 0)) s \u{00B7} \(store.measured) found")
                        .font(Theme.font(11)).foregroundStyle(.secondary).monospacedDigit()
                }
            } else if let report = store.report {
                Text(Words.bytes(report.diskBytes - report.freeBytes)).font(Theme.font(21, .bold)).monospacedDigit()
                Text("used").font(Theme.font(11.5)).foregroundStyle(.secondary)
            }
        }
        .frame(width: diameter * 0.6)
        .allowsHitTesting(false)
    }
}

/// Part of a ring, from one share of a turn to another, clockwise from the top.
struct Wedge: Shape {
    var from: Double
    var to: Double
    /// Thickness and outward growth, as shares of the radius.
    var width: Double
    var grow: Double = 0
    var gap: Double = 0

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { .init(.init(from, to), .init(width, grow)) }
        set { (from, to, width, grow) = (newValue.first.first, newValue.first.second, newValue.second.first, newValue.second.second) }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        // The ring sits a little inside its frame, so a lit slice has room to grow.
        let r = min(rect.width, rect.height) / 2 * (0.965 + grow), inner = min(rect.width, rect.height) / 2 * (0.965 - width + grow)
        let end = max(to - gap, from)
        guard end > from else { return path }
        let a = Angle.degrees(from * 360 - 90), b = Angle.degrees(end * 360 - 90)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        path.addArc(center: c, radius: r, startAngle: a, endAngle: b, clockwise: false)
        path.addArc(center: c, radius: inner, startAngle: b, endAngle: a, clockwise: true)
        path.closeSubpath()
        return path
    }
}
