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
            let all = things.filter { $0.disk > total / 1000 }.sorted { $0.disk > $1.disk }
            let (count, boxes) = Self.named(all.map { Double($0.disk) }, in: space.size)
            let shown = Array(all.prefix(count))
            ZStack(alignment: .topLeading) {
                if count < all.count, let box = boxes.last {
                    Rest(store: store, things: Array(all.dropFirst(count)), size: CGSize(width: box.width - 4, height: box.height - 4), press: press)
                        .offset(x: box.minX + 2, y: box.minY + 2)
                }
                ForEach(Array(zip(shown, boxes)), id: \.0.id) { thing, box in
                    Block(store: store, thing: thing, size: CGSize(width: box.width - 4, height: box.height - 4)) { press(thing) }
                        .offset(x: box.minX + 2, y: box.minY + 2)
                }
            }
            .animation(KitMotion.move, value: shown.map(\.disk))
        }
    }

    /// The same, with those too small for a name gathered in one last block.
    static func named(_ sizes: [Double], in space: CGSize) -> (count: Int, boxes: [CGRect]) {
        let whole = CGRect(origin: .zero, size: space), least = CGSize(width: 66.pt, height: 44.pt)
        func fits(_ box: CGRect) -> Bool { box.width >= least.width && box.height >= least.height }
        let all = lay(sizes, in: whole)
        if sizes.count < 5 || all.allSatisfy(fits) { return (sizes.count, all) }
        // As many as can keep their names. In a map too small for that, all of them as they are.
        for count in stride(from: sizes.count - 2, through: 2, by: -1) {
            let rest = sizes[count...].reduce(0, +)
            // Laid in order of size, as they all are; the last block goes to its own place.
            let at = sizes[..<count].firstIndex { $0 < rest } ?? count
            var row = Array(sizes[..<count])
            row.insert(rest, at: at)
            var boxes = lay(row, in: whole)
            boxes.append(boxes.remove(at: at))
            if boxes.allSatisfy(fits) { return (count, boxes) }
        }
        return (sizes.count, all)
    }

    /// The small ones together. A press lists them by name.
    private struct Rest: View {
        @ObservedObject var store: Store
        let things: [Thing]
        let size: CGSize
        let press: (Thing) -> Void
        @State private var over = false
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 7.pt, style: .continuous), sum = things.reduce(0) { $0 + $1.disk }
            // As many by name as there is room for, each with the colour of its section.
            let room = max(Int((size.height - 50.pt) / 18.pt), 0), named = things.count <= room ? things.count : max(room - 1, 0)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(things.count) smaller").font(Theme.font(12.5, .medium)).foregroundStyle(Paint.ink)
                Text(Words.room(sum)).font(Theme.font(12)).foregroundStyle(Paint.ink2).monospacedDigit().padding(.top, 1.pt).padding(.bottom, 6.pt)
                ForEach(things.prefix(named)) { thing in
                    HStack(spacing: 6.pt) {
                        RoundedRectangle(cornerRadius: 1.5.pt, style: .continuous).fill(Theme.fill(thing.section)).frame(width: 4.pt, height: 11.pt)
                        Text(thing.name.components(separatedBy: ": ")[0]).font(Theme.font(11.5)).foregroundStyle(Paint.ink2).truncationMode(.tail).minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                        if size.width > 190.pt { Text(Words.room(thing.disk)).font(Theme.font(11.5)).foregroundStyle(Paint.ink3).monospacedDigit().fixedSize() }
                    }
                    .frame(height: 18.pt)
                }
                if named > 0, named < things.count { Text("\(things.count - named) more").font(Theme.font(11.5)).foregroundStyle(Paint.ink3).padding(.leading, 10.pt).frame(height: 18.pt) }
            }
            .lineLimit(1).padding(.horizontal, 10.pt).padding(.vertical, 8.pt)
            .frame(width: max(size.width, 1), height: max(size.height, 1), alignment: .topLeading)
            .background(shape.fill(over ? Paint.hover : Paint.raised.opacity(0.6))).overlay(shape.strokeBorder(Paint.edge, lineWidth: 1))
            .accessibilityHidden(true)
            .overlay {
                Menu {
                    ForEach(things) { thing in Button("\(thing.name), \(Words.bytes(thing.disk))") { press(thing) } }
                } label: { Color.clear.accessibilityLabel("\(things.count) smaller").frame(maxWidth: .infinity, maxHeight: .infinity) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()).opacity(0.02)
            }
            .onHover { over = $0 }
            .animation(KitMotion.fast, value: over)
            .help(things.prefix(12).map(\.name).joined(separator: "\n"))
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
        private var words: (name: String, size: CGFloat, pad: CGFloat, room: Bool)? {
            func wide(_ s: String, _ points: Double) -> Double {
                Double((s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: points.ft, weight: .medium)]).width)
            }
            let longest = thing.name.split(whereSeparator: { " -".contains($0) }).map(String.init).max { wide($0, 12) < wide($1, 12) } ?? ""
            for (points, pad) in [(12.5, 10.0), (11.5, 7.0)] {
                let across = Double(size.width) - 2 * pad.pt
                guard wide(longest, points) + 2 < across else { continue }
                let lines = (wide(thing.name, points) * 1.15 / across).rounded(.up) * (points + 3).ft
                if lines + (points + 3).ft + 2 * pad.pt < size.height, wide(Words.room(thing.disk), points - 0.5) < across { return (thing.name, points, pad, true) }
                if lines + pad.pt < size.height { return (thing.name, points, pad, false) }
            }
            // A name too long for its block keeps the whole words that fit, and never a part of one.
            let across = Double(size.width) - 12.0.pt
            var kept = "", rest = thing.name.split(separator: " ").map(String.init)
            while let next = rest.first, rest.count > 1 || !kept.isEmpty, wide(kept.isEmpty ? next + "…" : "\(kept) \(next)…", 11.5) < across { kept += (kept.isEmpty ? "" : " ") + next; rest.removeFirst() }
            return kept.isEmpty || size.height < 28.0.pt ? nil : (kept + (rest.isEmpty ? "" : "…"), 11.5, 6, size.height > 44.0.pt && wide(Words.room(thing.disk), 11) < across)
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
                    Text(words.name).font(Theme.font(words.size, .medium)).foregroundStyle(Paint.ink).multilineTextAlignment(.leading)
                    if words.room { Text(Words.room(thing.disk)).font(Theme.font(words.size - 0.5)).foregroundStyle(Paint.ink2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8) }
                }
                .padding(.horizontal, words.pad.pt).padding(.vertical, (words.pad - 2).pt)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            } else if min(size.width, size.height) > 24.pt {
                // No room for words: what kind of thing it is.
                Image(systemName: Theme.symbol(thing)).font(Theme.font(12, .medium)).foregroundStyle(Theme.colour(thing.section)).frame(width: size.width, height: size.height)
            }
        }
    }
}
