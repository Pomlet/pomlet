import AppKit
import SwiftUI
import Foundation
@main private struct Main {
    @MainActor static func main() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let catalog = directory.appendingPathComponent("image-idle.json")
        try idleCatalog().write(to: catalog)
        setenv("POMLET_SWIFTUI_SYMBOL_CATALOG", catalog.path, 1)
        _ = NSApplication.shared
        let image = Image(systemName: "chevron.down")
        precondition(image == Image(systemName: "chevron.down") && image != Image(systemName: "chevron.up"))
        precondition(image != Image("chevron.down"))
        let resized = image.resizable(capInsets: EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4), resizingMode: .stretch)
        precondition(resized != image && resized == image.resizable(capInsets: EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4), resizingMode: .stretch))
        let copies = [image, image, resized, resized]
        func views(_ view: NSView) -> [NSImageView] {
            (view as? NSImageView).map { [$0] } ?? view.subviews.flatMap(views)
        }
        let host = NSHostingController(rootView: copies[0])
        let native = views(host.view).first!
        host.rootView = copies[2]
        precondition(views(host.view).first === native)
        for _ in 0..<64 {
            let array = [Image(systemName: "chevron.down"), Image(systemName: "chevron.up").resizable()]
            precondition(array[0] == image && array[1] != image)
        }
        precondition(EnvironmentValues().isEnabled)
        verifyIdleImages()
        fputs("System Image SDK constructor, distinct source identity, owned array copies, resizing and native view lifecycle: PASS; SF rasterization pending\n", stderr)
        fflush(stderr)
    }

    private static func idleCatalog() throws -> Data {
        // Synthetic geometry tests invalidation, not native SF Symbol fidelity.
        let square: [[Int]] = [[0, 0, 0], [1, 8, 0], [1, 8, 8], [1, 0, 8], [4]]
        let triangle: [[Int]] = [[0, 0, 0], [1, 8, 0], [1, 4, 8], [4]]
        func layer(_ path: [[Int]], level: Int, color: String) -> [String: Any] {
            ["class": "image-idle", "name": "layer", "gradientType": 0, "strokeWidth": 0,
             "opacity": 1, "participatesInVariableDraw": 0, "valueThreshold": "inf",
             "index": level, "isEraserLayer": 0, "hierarchyLevel": level,
             "fillColorName": color, "path": path]
        }
        let left = [[0, 0, 0], [1, 4, 0], [1, 4, 8], [1, 0, 8], [4]]
        let right = [[0, 4, 0], [1, 8, 0], [1, 8, 8], [1, 4, 8], [4]]
        var hierarchy = layer(square, level: 0, color: "tintColor")
        hierarchy.removeValue(forKey: "path")
        var translucentPrimary = layer(left, level: 0, color: "tintColor")
        translucentPrimary["opacity"] = 0.5
        hierarchy["layers"] = [translucentPrimary, layer(right, level: 1, color: "white")]
        let records = [("pomlet.test.square", square), ("pomlet.test.triangle", triangle)].map { entry -> [String: Any] in
            let (name, outline) = entry
            return ["name": name, "fontConfiguration": "default", "symbolScale": "default", "locale": "default",
             "canvas": [8, 8], "alignmentRect": [0, 0, 8, 8], "imageRect": [0, 0, 8, 8],
             "scaleFactor": 1, "baseline": 0, "capHeight": 8, "outline": outline,
             "hierarchical": hierarchy,
             "multicolor": hierarchy]
        }
        return try JSONSerialization.data(withJSONObject: ["version": 2, "sourceOS": "synthetic test", "records": records])
    }

    @MainActor private static func imageView(_ view: NSView) -> NSImageView? {
        if let image = view as? NSImageView { return image }
        return view.subviews.lazy.compactMap(imageView).first
    }

    @MainActor private static func verifyIdleImages() {
        let blue = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)
        func root(_ name: String = "pomlet.test.square", mode: SymbolRenderingMode = .monochrome,
                  primary: Color = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1),
                  secondary: Color = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1), resize: Int = 0) -> AnyView {
            var image = Image(systemName: name).symbolRenderingMode(mode)
            if resize == 1 { image = image.resizable() }
            if resize == 2 { image = image.resizable(capInsets: EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)) }
            if resize == 3 { image = image.resizable(resizingMode: .tile) }
            return AnyView(image.foregroundStyle(primary, secondary))
        }
        let host = NSHostingController(rootView: root())
        host.view.frame = CGRect(x: 0, y: 0, width: 64, height: 64)
        guard let field = imageView(host.view) else { fatalError("System image native leaf missing") }
        for _ in 0..<3 { host.rootView = root() }

        func update(_ image: AnyView, redraw: Bool, label: String) {
            field.needsDisplay = false
            host.rootView = image
            precondition(imageView(host.view) === field, "\(label): preserve image leaf identity")
            precondition(field.needsDisplay == redraw, "\(label): expected image redraw=\(redraw)")
        }
        for _ in 0..<8 {
            update(root(primary: Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)),
                   redraw: false, label: "identical resolved symbol")
        }
        update(root("pomlet.test.triangle"), redraw: true, label: "changed symbol name and path")
        update(root("pomlet.test.triangle", mode: .palette), redraw: true, label: "changed symbol mode")
        update(root("pomlet.test.triangle", mode: .palette, secondary: blue), redraw: true, label: "changed palette color")
        update(root("pomlet.test.triangle", mode: .palette, primary: blue, secondary: blue), redraw: true, label: "changed foreground color")
        let translucent = Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 0.5)
        update(root("pomlet.test.triangle", mode: .palette, primary: blue, secondary: translucent),
               redraw: true, label: "changed paint alpha")
        for _ in 0..<8 {
            update(root("pomlet.test.triangle", mode: .palette, primary: blue, secondary: translucent),
                   redraw: false, label: "identical palette")
        }
        for resize in 1...3 {
            let image = root("pomlet.test.triangle", resize: resize)
            let beforeBounds = field.bounds
            update(image, redraw: true, label: "changed resizing \(resize)")
            host.view.layoutSubtreeIfNeeded()
            let settledFrame = field.frame, settledBounds = field.bounds
            if resize == 1 {
                precondition(beforeBounds == CGRect(x: 0, y: 0, width: 8, height: 8)
                             && settledBounds == CGRect(x: 0, y: 0, width: 64, height: 64)
                             && settledFrame == CGRect(x: 0, y: 0, width: 64, height: 64),
                             "resizable symbol must expand from its 8x8 canvas to the 64x64 proposal")
            }
            if settledBounds != beforeBounds {
                // Layout can change the leaf bounds after its representable update.
                // Prime the settled state without requiring a particular damage timing.
                host.rootView = image
                precondition(imageView(host.view) === field
                             && field.frame == settledFrame && field.bounds == settledBounds,
                             "resizing geometry must settle without replacing the image leaf")
            }
            for _ in 0..<8 {
                update(image, redraw: false, label: "identical settled resizing \(resize)")
                precondition(field.frame == settledFrame && field.bounds == settledBounds,
                             "unchanged resizable symbol geometry must remain stable")
            }
        }
        field.bounds.origin = CGPoint(x: 2, y: 3)
        update(root("pomlet.test.triangle", resize: 3), redraw: true, label: "changed bounds")
        let unexpected = NSImage(size: CGSize(width: 2, height: 2))
        field.image = unexpected
        update(root("pomlet.test.triangle", resize: 3), redraw: true, label: "restore externally assigned native image")
        precondition(field.image == nil)

        func bitmap(_ color: NSColor) -> NSBitmapImageRep {
            let context = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(color.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            return NSBitmapImageRep(cgImage: context.makeImage()!)
        }
        let native = NSImage(size: CGSize(width: 2, height: 2))
        let initial = bitmap(.red), replacement = bitmap(.blue)
        native.addRepresentation(initial)
        let nativeImage = Image(nsImage: native)
        let nativeHost = NSHostingController(rootView: nativeImage)
        guard let nativeField = imageView(nativeHost.view) else { fatalError("Native image leaf missing") }
        nativeField.needsDisplay = false
        nativeHost.rootView = nativeImage
        precondition(nativeField.needsDisplay, "mutable native image must remain conservative even without an identity change")
        native.removeRepresentation(initial)
        native.addRepresentation(replacement)
        nativeField.needsDisplay = false
        nativeHost.rootView = nativeImage
        precondition(nativeField.needsDisplay && nativeField.image === native)
        precondition(nativeField.image!.representations.first === replacement, "updated native contents must be retained")

        let pattern = NSColor(patternImage: native)
        precondition(pattern.cgColor.pattern != nil, "pattern control must retain its drawing callback")
        let patternImage = root(mode: .palette, primary: Color(nsColor: pattern))
        let patternHost = NSHostingController(rootView: patternImage)
        guard let patternField = imageView(patternHost.view) else { fatalError("Pattern symbol image leaf missing") }
        if pattern.cgColor.colorSpace?.model == .rgb {
            // Darling's current pattern constructor uses RGB, so preparedPaints' existing
            // pattern-color-space rejection alone cannot protect mutable callbacks.
            precondition(patternField.intrinsicContentSize == CGSize(width: 8, height: 8),
                         "RGB-backed pattern control must reach a resolved symbol")
        }
        for _ in 0..<3 { patternHost.rootView = patternImage }
        patternField.needsDisplay = false
        patternHost.rootView = patternImage
        precondition(patternField.needsDisplay, "pattern-backed symbol paints must stay conservative")
        native.removeRepresentation(replacement)
        native.addRepresentation(initial)
        patternField.needsDisplay = false
        patternHost.rootView = patternImage
        precondition(patternField.needsDisplay, "same pattern callback must redraw changed backing image contents")

        let named = Image("pomlet.image-idle.missing.asset")
        let namedHost = NSHostingController(rootView: named)
        guard let namedField = imageView(namedHost.view) else { fatalError("Named resource image leaf missing") }
        namedField.needsDisplay = false
        namedHost.rootView = named
        precondition(namedField.needsDisplay, "named resources must be resolved and redrawn conservatively")
        print("System Image resolved symbols stable; name mode colors alpha resizing bounds external image native contents and mutable pattern changes PASS")
    }

}
