import ClaudeMacKit
import SwiftUI

/// Things as blocks, each as large as the room it takes. A press opens the thing.
struct TreeMap: View {
    @ObservedObject var store: Store
    let things: [Thing]
    let press: (Thing) -> Void

    /// Where each size goes in a box, largest first, as near to square as they will fit.
    static func lay(_ sizes: [Double], in box: CGRect) -> [CGRect] {
        let total = sizes.reduce(0, +)
        guard total > 0, box.width > 0, box.height > 0 else { return sizes.map { _ in .zero } }
        let area = box.width * box.height / total
        var left = box, out: [CGRect] = [], i = 0
        while i < sizes.count {
            let side = min(left.width, left.height)
            var line = 0.0, best = Double.infinity, end = i
            while end < sizes.count {
                let sum = (line + sizes[end]) * area, thick = sum / side
                // The longest and the shortest of the line are the worst shaped.
                let worst = [sizes[i], sizes[end]].map { s in let l = s * area / thick; return max(l / thick, thick / l) }.max()!
                if worst > best { break }
                best = worst; line += sizes[end]; end += 1
            }
            let thick = line * area / side, wide = left.width >= left.height
            var at = 0.0
            for size in sizes[i..<end] {
                let long = size * area / thick
                out.append(wide ? CGRect(x: left.minX, y: left.minY + at, width: thick, height: long)
                                : CGRect(x: left.minX + at, y: left.minY, width: long, height: thick))
                at += long
            }
            left = wide ? CGRect(x: left.minX + thick, y: left.minY, width: max(left.width - thick, 0), height: left.height)
                        : CGRect(x: left.minX, y: left.minY + thick, width: left.width, height: max(left.height - thick, 0))
            i = end
        }
        return out
    }

    var body: some View {
        GeometryReader { space in
            // Under a thousandth of the whole a block is a speck, and only noise.
            let total = things.reduce(0) { $0 + $1.disk }
            let shown = things.filter { $0.disk > total / 1000 }.sorted { $0.disk > $1.disk }
            let boxes = Self.lay(shown.map { Double($0.disk) }, in: CGRect(origin: .zero, size: space.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(shown, boxes)), id: \.0.id) { thing, box in
                    Block(store: store, thing: thing, size: CGSize(width: box.width - 4, height: box.height - 4)) { press(thing) }
                        .offset(x: box.minX + 2, y: box.minY + 2)
                }
            }
            .animation(KitMotion.move, value: shown.map(\.disk))
        }
    }

    private struct Block: View {
        @ObservedObject var store: Store
        let thing: Thing
        let size: CGSize
        let press: () -> Void
        @State private var over = false

        /// How much of the block is ticked to go.
        private var going: Double {
            if store.tick(thing) == .all { return 1 }
            return min(Double(store.ticks(in: thing).reduce(0) { $0 + $1.gives }) / Double(max(thing.disk, 1)), 1)
        }
        /// The largest words that fit, or none in a block too small for any.
        private var words: (size: CGFloat, pad: CGFloat, room: Bool, cut: Bool)? {
            func wide(_ s: String, _ points: Double) -> Double {
                Double((s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: points.ft, weight: .medium)]).width)
            }
            let longest = thing.name.split(whereSeparator: { " -".contains($0) }).map(String.init).max { wide($0, 12) < wide($1, 12) } ?? ""
            for (points, pad) in [(12.5, 10.0), (11.0, 7.0)] {
                let across = Double(size.width) - 2 * pad.pt
                guard wide(longest, points) + 2 < across else { continue }
                let lines = (wide(thing.name, points) * 1.15 / across).rounded(.up) * (points + 3).ft
                if lines + (points + 3).ft + 2 * pad.pt < size.height { return (points, pad, true, false) }
                if lines + pad.pt < size.height { return (points, pad, false, false) }
            }
            // A long name in a block of a fair size is cut short rather than left out.
            return size.width > 44.pt && size.height > 34.pt ? (11, 7, size.height > 42.pt, true) : nil
        }

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: min(7.pt, max(min(size.width, size.height) / 4, 2)), style: .continuous)
            let tint = Theme.fill(thing.section)
            Button(action: press) {
                shape.fill(Paint.raised)
                    .overlay(shape.fill(tint.opacity(thing.section == .stays ? 0.20 : 0.30)))
                    .overlay(shape.fill(LinearGradient(colors: [tint.opacity(0.12), .clear], startPoint: .top, endPoint: .bottom)))
                    .overlay(alignment: .bottom) {
                        if going > 0 { Stripes(gap: 8).stroke(tint.opacity(words == nil ? 0.8 : 0.42), lineWidth: 2.6).frame(height: size.height * going).clipped() }
                    }
                    .overlay(alignment: .topLeading) { face }
                    .overlay(shape.strokeBorder(tint.opacity(over ? 0.95 : 0.42), lineWidth: 1))
                    .frame(width: max(size.width, 1), height: max(size.height, 1))
                    .clipShape(shape)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { over = $0 }
            .animation(KitMotion.fast, value: over)
            .help("\(thing.name), \(Words.bytes(thing.disk))")
            .accessibilityLabel("\(thing.name), \(Words.bytes(thing.disk))")
        }

        /// Its name and size, under its symbol where there is room for one.
        @ViewBuilder private var face: some View {
            if let words {
                VStack(alignment: .leading, spacing: 2.pt) {
                    if size.height > 104.pt, size.width > 84.pt {
                        Image(systemName: Theme.symbol(thing)).font(Theme.font(17)).foregroundStyle(Theme.colour(thing.section)).padding(.bottom, 4.pt)
                    }
                    Text(thing.name).font(Theme.font(words.size, .medium)).foregroundStyle(Paint.ink).multilineTextAlignment(.leading).lineLimit(words.cut ? 1 : nil)
                    if words.room { Text(Words.room(thing.disk)).font(Theme.font(words.size - 0.5)).foregroundStyle(Paint.ink2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8) }
                }
                .padding(.horizontal, words.pad.pt).padding(.vertical, (words.pad - 2).pt)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
        }
    }
}
