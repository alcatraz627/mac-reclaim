import AppKit

/// The app icon, drawn: the disk as a ring of the five colours of what it costs to lose things.
enum IconArt {
    static func draw(_ side: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let k = side / 1024
            let tile = NSBezierPath(roundedRect: rect.insetBy(dx: 100 * k, dy: 100 * k), xRadius: 186 * k, yRadius: 186 * k)
            NSGraphicsContext.saveGraphicsState()
            tile.addClip()
            NSGradient(starting: rgb(0x2B3140), ending: rgb(0x12151D))!.draw(in: rect, angle: -90)
            NSGraphicsContext.restoreGraphicsState()
            let center = NSPoint(x: rect.midX, y: rect.midY)
            // Shares of a turn, from the top, clockwise; the last stretch is free room.
            let parts: [(Double, UInt32)] = [(0.08, 0x3CD3BD), (0.12, 0x5C9DFF), (0.24, 0xF0AE45), (0.12, 0xFF7468), (0.20, 0xA897D9)]
            var at = 0.0
            func arc(_ from: Double, _ to: Double, _ colour: NSColor, _ radius: CGFloat, _ width: CGFloat) {
                let path = NSBezierPath()
                path.appendArc(withCenter: center, radius: radius * k, startAngle: 90 - from * 360, endAngle: 90 - to * 360, clockwise: true)
                path.lineWidth = width * k
                colour.setStroke()
                path.stroke()
            }
            arc(0, 1, NSColor.white.withAlphaComponent(0.09), 262, 132)
            for (share, colour) in parts {
                arc(at + 0.006, at + share - 0.006, rgb(colour), 262, 132)
                at += share
            }
            rgb(0xFFFFFF).withAlphaComponent(0.9).setFill()
            NSBezierPath(ovalIn: NSRect(x: center.x - 58 * k, y: center.y - 58 * k, width: 116 * k, height: 116 * k)).fill()
            return true
        }
    }

    private static func rgb(_ v: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }

    static func writeIconset(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for side in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = side * scale
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                draw(CGFloat(pixels)).draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
                NSGraphicsContext.restoreGraphicsState()
                let name = "icon_\(side)x\(side)\(scale == 2 ? "@2x" : "").png"
                try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
            }
        }
    }
}
