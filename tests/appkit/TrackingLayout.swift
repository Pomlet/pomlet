import AppKit

func near(_ a: CGFloat, _ b: CGFloat, _ tolerance: Double = 0.1) -> Bool {
    abs(Double(a) - Double(b)) < tolerance
}

@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let font = NSFont.systemFont(ofSize: 20)
        let bitmapFont = NSFont.userFixedPitchFont(ofSize: 20)!
        func layout(_ string: String, _ spacings: [Double?], _ chosenFont: NSFont? = nil, _ maxWidth: CGFloat = 500) -> (NSTextStorage, NSLayoutManager, NSTextContainer) {
            let storage = NSTextStorage()
            storage.setAttributedString(NSAttributedString(string: string, attributes: [.font: chosenFont ?? font, .foregroundColor: NSColor.black]))
            for (index, value) in spacings.enumerated() {
                if let value { storage.addAttribute(.kern, value: value, range: NSRange(location: index, length: 1)) }
            }
            let manager = NSLayoutManager()
            let container = NSTextContainer(containerSize: NSSize(width: maxWidth, height: 100))
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
            _ = manager.glyphRange(for: container)
            return (storage, manager, container)
        }
        func width(_ string: String, _ values: [Double?]) -> CGFloat {
            let (storage, manager, container) = layout(string, values)
            defer { withExtendedLifetime(storage) {} }
            return manager.usedRect(for: container).width
        }
        for string in ["A", "ABC", "AV", "To", "WiA"] {
            let zero = width(string, Array(repeating: nil, count: string.count))
            for spacing in [-2.0, 4.0] {
                let actual = width(string, Array(repeating: spacing, count: string.count))
                fputs("WIDTH \(string) \(spacing) \(actual) delta \(actual-zero)\n", stderr)
                precondition(near(actual-zero, CGFloat(Double(string.count)*spacing)))
            }
        }
        let mixed = width("WiA", [4, -2, nil])
        let plain = width("WiA", [nil, nil, nil])
        fputs("MIXED delta \(mixed-plain)\n", stderr)
        precondition(near(mixed-plain, 2))

        func inkStarts(_ spacing: Double?, _ values: [Double?]? = nil, _ selected: Bool = false) -> [Int] {
            let (storage, manager, container) = layout("III", values ?? Array(repeating: spacing, count: 3), bitmapFont)
            let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 100), textContainer: container)
            if selected {
                view.selectedTextAttributes = [.foregroundColor: NSColor.red]
                view.setSelectedRange(NSRange(location: 1, length: 1))
            }
            defer { withExtendedLifetime(view) {} }
            defer { withExtendedLifetime(storage) {} }
            let w = 160, h = 80
            var pixels = [UInt8](repeating: 0, count: w*h*4)
            return pixels.withUnsafeMutableBytes { bytes in
                let cg = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                let previous = NSGraphicsContext.current
                NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: false)
                defer { NSGraphicsContext.current = previous }
                manager.drawGlyphs(forGlyphRange: manager.glyphRange(for: container), at: NSPoint(x: 10, y: 20))
                var starts: [Int] = []
                var last = false
                for x in 0..<w {
                    var ink = false
                    for y in 0..<h {
                        let offset = (y*w+x)*4
                        if bytes[offset+3] > 80 { ink = true }
                    }
                    if ink && !last { starts.append(x) }
                    last = ink
                }
                return starts
            }
        }
        let zeroInk = inkStarts(nil)
        fputs("INK baseline \(zeroInk)\n", stderr)
        precondition(zeroInk.count == 3)
        for spacing in [-2.0, 4.0] {
            let starts = inkStarts(spacing)
            fputs("INK \(spacing) \(starts)\n", stderr)
            precondition(starts.count == 3)
            for index in 0..<3 { precondition(abs(starts[index]-zeroInk[index]-Int(spacing)*index) <= 1) }
            let (storage, manager, container) = layout("III", Array(repeating: spacing, count: 3), bitmapFont)
            defer { withExtendedLifetime(storage) {} }
            let selectedInk = inkStarts(spacing, nil, true)
            fputs("SELECT INK \(spacing) \(selectedInk)\n", stderr)
            precondition(selectedInk == starts)
            let middle = manager.boundingRect(forGlyphRange: NSRange(location: 1, length: 1), in: container)
            fputs("SELECT \(spacing) \(middle)\n", stderr)
            precondition(near(middle.minX, bitmapFont.maximumAdvancement.width + CGFloat(spacing), 1))
            precondition(near(middle.width, bitmapFont.maximumAdvancement.width + CGFloat(spacing), 1))
        }
        let mixedInk = inkStarts(nil, [4, -2, nil])
        fputs("MIXED INK \(mixedInk)\n", stderr)
        precondition(mixedInk.count == 3)
        precondition(mixedInk[0] == zeroInk[0] && abs(mixedInk[1]-zeroInk[1]-4) <= 1 && abs(mixedInk[2]-zeroInk[2]-2) <= 1)
        for spacing in [-2.0, 4.0] {
            let (storage, manager, container) = layout("WiA", Array(repeating: spacing, count: 3))
            defer { withExtendedLifetime(storage) {} }
            let rect = manager.boundingRect(forGlyphRange: NSRange(location: 1, length: 1), in: container)
            let wrappingWidth = width("Wi", [spacing, spacing]) + 0.5
            let (wrappedStorage, wrappedManager, _) = layout("WiA", Array(repeating: spacing, count: 3), nil, wrappingWidth)
            defer { withExtendedLifetime(wrappedStorage) {} }
            var lineRange = NSRange()
            let lineRect = wrappedManager.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: &lineRange)
            fputs("WRAP \(spacing) range \(lineRange) width \(lineRect.width)\n", stderr)
            precondition(lineRange.location == 0 && lineRange.length == 2)
            precondition(near(lineRect.width, width("Wi", [spacing, spacing]), 1))
            let prefix = width("W", [spacing])
            let glyphWidth = width("i", [spacing])
            fputs("VARIABLE SELECT \(spacing) \(rect) expected \(prefix) / \(glyphWidth)\n", stderr)
            precondition(near(rect.minX, prefix, 1) && near(rect.width, glyphWidth, 1))
        }
        fputs("TRACKING LAYOUT PASS\n", stderr)
    }
}
