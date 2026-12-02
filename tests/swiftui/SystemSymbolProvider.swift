@testable import SwiftUI
import AppKit

@MainActor private func symbolViewPixels(_ view: NativeImageView, width: Int, height: Int) -> [UInt8] {
    view.setFrameSize(CGSize(width: width, height: height))
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    view.draw(view.bounds)
    NSGraphicsContext.restoreGraphicsState()
    precondition(view.renderingIssue == nil)
    return Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
}

@MainActor private func verifySymbolImageMeasurement() {
    // Native macOS 26.3.1: fixed person.3.fill is 28x15; its resizable
    // ideal is the 24x13 glyph rectangle. Bitmap ideals retain image size.
    let bitmap = NSImage(size: CGSize(width: 32, height: 18))
    let proposals = [
        ProposedViewSize(width: nil, height: nil),
        ProposedViewSize(width: 0, height: 0),
        ProposedViewSize(width: 80, height: 60),
        ProposedViewSize(width: 80, height: nil),
        ProposedViewSize(width: nil, height: 60),
        ProposedViewSize(width: .infinity, height: .infinity)
    ]

    for (image, intrinsic, ideal) in [
        (Image(systemName: "person.3.fill"), CGSize(width: 28, height: 15), CGSize(width: 24, height: 13)),
        (Image(nsImage: bitmap), CGSize(width: 32, height: 18), CGSize(width: 32, height: 18))
    ] {
        for resizable in [false, true] {
            let mount = HostedControllerMount(NativeImageContent(image: resizable ? image.resizable() : image))
            for proposal in proposals {
                let expected = resizable
                    ? CGSize(width: proposal.width ?? ideal.width, height: proposal.height ?? ideal.height)
                    : intrinsic
                precondition(mount.measure(proposal) == expected)
            }
            mount.dismantle()
        }
    }

    // Both foreground wrappers must transmit proposals through the mounted chain.
    let symbol = Image(systemName: "person.3.fill")
    let green = Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1)
    let content = NativeSingleForegroundContent(content: symbol.foregroundStyle(Color.red, green), style: Color.red)
    let mount = HostedControllerMount(content)
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 60),
        styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = mount.controller.view
    precondition(mount.controller.view.window === window)
    for proposal in proposals {
        precondition(mount.measure(proposal) == CGSize(width: 28, height: 15))
    }

    let resized = NativeSingleForegroundContent(content: symbol.resizable().foregroundStyle(Color.red, green), style: Color.red)
    mount.update(resized)
    for proposal in proposals {
        precondition(mount.measure(proposal) == CGSize(width: proposal.width ?? 24, height: proposal.height ?? 13))
    }
    mount.dismantle()
    withExtendedLifetime(window) {}
    print("SYSTEM SYMBOL IMAGE MEASUREMENT FIXED RESIZABLE BITMAP FOREGROUND MOUNT PASS")
}

@main private struct SystemSymbolProviderOwned {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("catalog.json")
        try Data(nativeSymbolProviderCatalog.utf8).write(to: url)
        setenv("POMLET_SWIFTUI_SYMBOL_CATALOG", url.path, 1)
        guard case .available(let catalog) = NativeSymbolResource.load(path: url.path) else { fatalError("bounded catalog load") }
        guard case .unavailable = NativeSymbolResource.load(path: nil) else { fatalError("missing catalog") }

        verifySymbolImageMeasurement()

        let oversized = directory.appendingPathComponent("oversized")
        try Data(repeating: 0, count: 16 * 1024 * 1024 + 1).write(to: oversized)
        guard case .invalid(.malformed("catalog size")) = NativeSymbolResource.load(path: oversized.path) else {
            fatalError("catalog read limit")
        }

        var environment = EnvironmentValues()
        environment.nativeForegroundPaints = NativeForegroundPaints(primary: .solid(.red), secondary: .solid(.green))
        precondition(environment.nativeForegroundPaints!.palette.count == 2)
        let context = NativeImageContent.Context(coordinator: (), environment: environment)
        let content = NativeImageContent(image: Image(systemName: "person.3.fill").symbolRenderingMode(.palette))
        let controller = content.makeNSViewController(context: context)
        content.updateNSViewController(controller, context: context)
        guard case .display? = controller.symbolResolution else { fatalError("mounted vector resolution") }
        let view = controller.view as! NativeImageView
        precondition(view.intrinsicContentSize == CGSize(width: 28, height: 15))
        let normal = symbolViewPixels(view, width: 28, height: 15)
        let green = (3 * 28 + 6) * 4
        precondition(normal[green + 1] > 240 && normal[green] < 10)

        let automatic = NativeImageContent(image: Image(systemName: "person.3.fill"))
        automatic.updateNSViewController(controller, context: context)
        precondition(symbolViewPixels(view, width: 28, height: 15) == normal)

        let tile = NativeImageContent(image: Image(systemName: "person.3.fill").symbolRenderingMode(.palette).resizable(resizingMode: .tile))
        tile.updateNSViewController(controller, context: context)
        let tiled = symbolViewPixels(view, width: 56, height: 30)
        let stretch = NativeImageContent(image: Image(systemName: "person.3.fill").symbolRenderingMode(.palette).resizable())
        stretch.updateNSViewController(controller, context: context)
        let enlarged = symbolViewPixels(view, width: 56, height: 30)
        precondition(enlarged == tiled && enlarged.contains { $0 > 0 })

        let capInsets = EdgeInsets(top: 3, leading: 4, bottom: 2, trailing: 4)
        let capped = NativeImageContent(image: Image(systemName: "person.3.fill").symbolRenderingMode(.palette).resizable(capInsets: capInsets))
        capped.updateNSViewController(controller, context: context)
        precondition(symbolViewPixels(view, width: 56, height: 30) == enlarged)

        var single = environment
        single.nativeForegroundPaints = NativeForegroundPaints(single: .solid(.red))
        precondition(single.nativeForegroundPaints!.levels.count == 4 && single.nativeForegroundPaints!.palette.count == 1)
        content.updateNSViewController(controller, context: .init(coordinator: (), environment: single))
        let oneColor = symbolViewPixels(view, width: 28, height: 15)
        precondition(oneColor[green] > 240 && oneColor[green + 1] == 0)

        automatic.updateNSViewController(controller, context: .init(coordinator: (), environment: single))
        guard case .display(let automaticSingle)? = controller.symbolResolution else { fatalError("automatic single") }
        precondition(automaticSingle.mode == .monochrome)

        var missingFont = environment
        missingFont.font = .system(size: 17)
        content.updateNSViewController(controller, context: .init(coordinator: (), environment: missingFont))
        guard case .missingConfiguration? = controller.symbolResolution else { fatalError("exact configuration miss") }
        precondition(view.symbolDisplay == nil)

        var gradient = environment
        gradient.nativeForegroundPaints = NativeForegroundPaints(single: .linear(Gradient(colors: [.red, .blue]), .leading, .trailing))
        guard case .invalid(.unsupported("gradient-paint")) = NativeSymbolResolver.resolve(name: "person.3.fill", mode: .palette,
            environment: gradient, resource: .available(catalog)) else { fatalError("unsupported gradient paint") }
        for mode in [SymbolRenderingMode.monochrome, .palette, .hierarchical] {
            let circle = NativeImageContent(image: Image(systemName: "circle").symbolRenderingMode(mode))
            circle.updateNSViewController(controller, context: .init(coordinator: (), environment: single))
            guard case .display? = controller.symbolResolution else { fatalError("static default circle resolution") }
            let pixels = symbolViewPixels(view, width: 15, height: 15)
            precondition(pixels[(7 * 15 + 7) * 4 + 3] == 0)
            precondition(pixels[(1 * 15 + 7) * 4 + 3] > 100)
        }
        print("SYSTEM SYMBOL PROVIDER STATIC DEFAULT CIRCLE MODES PASS")
        print("SYSTEM SYMBOL PROVIDER BOUNDED RESOURCE MOUNT INTRINSIC PALETTE TILE STRETCH EXACT MISS UNSUPPORTED PASS")
    }
}

// Genuine native default records, not a production asset catalog.
private let nativeSymbolProviderCatalog = #"{"records":[{"alignmentRect":[0,3,28,9],"baseline":2,"canvas":[28,15],"capHeight":9,"fontConfiguration":"default","hierarchical":{"class":"CUIVectorGlyphHierarchicalLayer","gradientType":0,"hierarchyLevel":0,"index":0,"isEraserLayer":0,"isPassthrough":0,"layers":[{"class":"CUIVectorGlyphHierarchicalLayer","gradientType":0,"hierarchyLevel":1,"index":0,"isEraserLayer":0,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"hierarchical-0:secondary","opacity":1,"participatesInVariableDraw":0,"path":[[0,4.6528282,5.681196700000001],[3,5.83983875,5.681196700000001,6.8618104,4.614791500000001,6.8618104,3.237351450000001],[3,6.8618104,1.8726067000000004,5.8334911,0.8633303500000018,4.6528282,0.8633303500000018],[3,3.47851295,0.8633303500000018,2.4438459999999997,1.8979973,2.4438459999999997,3.250046750000001],[3,2.4438459999999997,4.614791500000001,3.4721653000000003,5.681196700000001,4.6528282,5.681196700000001],[4],[0,1.1171871500000001,11.41312465],[1,8.188469249999999,11.41312465],[3,8.9946208,11.41312465,9.305655649999999,11.095742150000001,9.305655649999999,10.52445365],[3,9.305655649999999,8.7661546,7.51561835,6.652387150000001,4.6528282,6.652387150000001],[3,1.79003805,6.652387150000001,7.500000001048335e-07,8.7661546,7.500000001048335e-07,10.52445365],[3,7.500000001048335e-07,11.095742150000001,0.3110356000000001,11.41312465,1.1171871500000001,11.41312465],[4]],"strokeWidth":0,"valueThreshold":"inf"},{"class":"CUIVectorGlyphHierarchicalLayer","gradientType":0,"hierarchyLevel":1,"index":1,"isEraserLayer":0,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"hierarchical-1:secondary","opacity":1,"participatesInVariableDraw":0,"path":[[0,19.2778138,5.681196700000001],[3,20.46482435,5.681196700000001,21.486796000000002,4.614791500000001,21.486796000000002,3.237351450000001],[3,21.486796000000002,1.8726067000000004,20.458476700000002,0.8633303500000018,19.2778138,0.8633303500000018],[3,18.0971509,0.8633303500000018,17.06248395,1.8979973,17.06248395,3.250046750000001],[3,17.06248395,4.614791500000001,18.0971509,5.681196700000001,19.2778138,5.681196700000001],[4],[0,15.74217275,11.41312465],[1,22.8071072,11.41312465],[3,23.61325875,11.41312465,23.924293600000002,11.095742150000001,23.924293600000002,10.52445365],[3,23.924293600000002,8.7661546,22.14060395,6.652387150000001,19.2778138,6.652387150000001],[3,16.408676,6.652387150000001,14.624986349999999,8.7661546,14.624986349999999,10.52445365],[3,14.624986349999999,11.095742150000001,14.936021199999997,11.41312465,15.74217275,11.41312465],[4]],"strokeWidth":0,"valueThreshold":"inf"},{"class":"CUIVectorGlyphHierarchicalLayer","gradientType":0,"hierarchyLevel":0,"index":2,"isEraserLayer":1,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"hierarchical-2:primary","opacity":0,"participatesInVariableDraw":0,"path":[[0,7.70604785,12.276405050000001],[1,16.22459415,12.276405050000001],[3,17.456038250000002,12.276405050000001,18.1733227,11.521034700000001,18.1733227,10.5688872],[3,18.1733227,8.4360768,15.72947745,5.8081497,11.965321,5.8081497],[3,8.207512199999998,5.8081497,5.7573193,8.4360768,5.7573193,10.5688872],[3,5.7573193,11.521034700000001,6.4809513999999995,12.276405050000001,7.70604785,12.276405050000001],[4]],"strokeWidth":0,"valueThreshold":"inf"},{"class":"CUIVectorGlyphHierarchicalLayer","gradientType":0,"hierarchyLevel":0,"index":3,"isEraserLayer":0,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"hierarchical-3:primary","opacity":1,"participatesInVariableDraw":0,"path":[[0,11.97166865,5.5352007500000004],[3,13.33006575,5.5352007500000004,14.510728649999999,4.316451950000001,14.510728649999999,2.7295394500000008],[3,14.510728649999999,1.1616699000000015,13.33006575,4.995000000107552e-05,11.97166865,4.995000000107552e-05],[3,10.613271549999999,4.995000000107552e-05,9.432608649999999,1.1870605000000012,9.432608649999999,2.7422347500000006],[3,9.432608649999999,4.316451950000001,10.606923899999998,5.5352007500000004,11.97166865,5.5352007500000004],[4],[0,7.70604785,11.41312465],[1,16.22459415,11.41312465],[3,16.9037927,11.41312465,17.3100423,11.095742150000001,17.3100423,10.5688872],[3,17.3100423,8.931193500000001,15.25975135,6.6714301,11.965321,6.6714301],[3,8.677238299999999,6.6714301,6.626947350000001,8.931193500000001,6.626947350000001,10.5688872],[3,6.626947350000001,11.095742150000001,7.03319695,11.41312465,7.70604785,11.41312465],[4]],"strokeWidth":0,"valueThreshold":"inf"}],"lineCap":1,"lineJoin":0,"name":"root","opacity":1,"participatesInVariableDraw":0,"strokeWidth":0,"valueThreshold":"inf"},"imageRect":[2,1,24,13],"locale":"default","multicolor":{"class":"CUIVectorGlyphMulticolorLayer","fillColorName":"","fillColorRGBA":[0,0,0,1],"gradientType":0,"index":0,"isEraserLayer":0,"isPassthrough":0,"layers":[{"class":"CUIVectorGlyphMulticolorLayer","fillColorName":"tintColor","fillColorRGBA":[0,0,0,1],"gradientType":0,"index":0,"isEraserLayer":0,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"multicolor-0:tintColor","opacity":1,"participatesInVariableDraw":0,"path":[[0,4.6528282,5.681196700000001],[3,5.83983875,5.681196700000001,6.8618104,4.614791500000001,6.8618104,3.237351450000001],[3,6.8618104,1.8726067000000004,5.8334911,0.8633303500000018,4.6528282,0.8633303500000018],[3,3.47851295,0.8633303500000018,2.4438459999999997,1.8979973,2.4438459999999997,3.250046750000001],[3,2.4438459999999997,4.614791500000001,3.4721653000000003,5.681196700000001,4.6528282,5.681196700000001],[4],[0,1.1171871500000001,11.41312465],[1,8.188469249999999,11.41312465],[3,8.9946208,11.41312465,9.305655649999999,11.095742150000001,9.305655649999999,10.52445365],[3,9.305655649999999,8.7661546,7.51561835,6.652387150000001,4.6528282,6.652387150000001],[3,1.79003805,6.652387150000001,7.500000001048335e-07,8.7661546,7.500000001048335e-07,10.52445365],[3,7.500000001048335e-07,11.095742150000001,0.3110356000000001,11.41312465,1.1171871500000001,11.41312465],[4]],"strokeColorName":"tintColor","strokeWidth":0,"valueThreshold":"inf"},{"class":"CUIVectorGlyphMulticolorLayer","fillColorName":"tintColor","fillColorRGBA":[0,0,0,1],"gradientType":0,"index":1,"isEraserLayer":0,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"multicolor-1:tintColor","opacity":1,"participatesInVariableDraw":0,"path":[[0,19.2778138,5.681196700000001],[3,20.46482435,5.681196700000001,21.486796000000002,4.614791500000001,21.486796000000002,3.237351450000001],[3,21.486796000000002,1.8726067000000004,20.458476700000002,0.8633303500000018,19.2778138,0.8633303500000018],[3,18.0971509,0.8633303500000018,17.06248395,1.8979973,17.06248395,3.250046750000001],[3,17.06248395,4.614791500000001,18.0971509,5.681196700000001,19.2778138,5.681196700000001],[4],[0,15.74217275,11.41312465],[1,22.8071072,11.41312465],[3,23.61325875,11.41312465,23.924293600000002,11.095742150000001,23.924293600000002,10.52445365],[3,23.924293600000002,8.7661546,22.14060395,6.652387150000001,19.2778138,6.652387150000001],[3,16.408676,6.652387150000001,14.624986349999999,8.7661546,14.624986349999999,10.52445365],[3,14.624986349999999,11.095742150000001,14.936021199999997,11.41312465,15.74217275,11.41312465],[4]],"strokeColorName":"tintColor","strokeWidth":0,"valueThreshold":"inf"},{"class":"CUIVectorGlyphMulticolorLayer","fillColorName":"tintColor","fillColorRGBA":[0,0,0,1],"gradientType":0,"index":2,"isEraserLayer":1,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"multicolor-2:tintColor","opacity":0,"participatesInVariableDraw":0,"path":[[0,7.70604785,12.276405050000001],[1,16.22459415,12.276405050000001],[3,17.456038250000002,12.276405050000001,18.1733227,11.521034700000001,18.1733227,10.5688872],[3,18.1733227,8.4360768,15.72947745,5.8081497,11.965321,5.8081497],[3,8.207512199999998,5.8081497,5.7573193,8.4360768,5.7573193,10.5688872],[3,5.7573193,11.521034700000001,6.4809513999999995,12.276405050000001,7.70604785,12.276405050000001],[4]],"strokeColorName":"tintColor","strokeWidth":0,"valueThreshold":"inf"},{"class":"CUIVectorGlyphMulticolorLayer","fillColorName":"tintColor","fillColorRGBA":[0,0,0,1],"gradientType":0,"index":3,"isEraserLayer":0,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"multicolor-3:tintColor","opacity":1,"participatesInVariableDraw":0,"path":[[0,11.97166865,5.5352007500000004],[3,13.33006575,5.5352007500000004,14.510728649999999,4.316451950000001,14.510728649999999,2.7295394500000008],[3,14.510728649999999,1.1616699000000015,13.33006575,4.995000000107552e-05,11.97166865,4.995000000107552e-05],[3,10.613271549999999,4.995000000107552e-05,9.432608649999999,1.1870605000000012,9.432608649999999,2.7422347500000006],[3,9.432608649999999,4.316451950000001,10.606923899999998,5.5352007500000004,11.97166865,5.5352007500000004],[4],[0,7.70604785,11.41312465],[1,16.22459415,11.41312465],[3,16.9037927,11.41312465,17.3100423,11.095742150000001,17.3100423,10.5688872],[3,17.3100423,8.931193500000001,15.25975135,6.6714301,11.965321,6.6714301],[3,8.677238299999999,6.6714301,6.626947350000001,8.931193500000001,6.626947350000001,10.5688872],[3,6.626947350000001,11.095742150000001,7.03319695,11.41312465,7.70604785,11.41312465],[4]],"strokeColorName":"tintColor","strokeWidth":0,"valueThreshold":"inf"}],"lineCap":1,"lineJoin":0,"name":"root","opacity":1,"participatesInVariableDraw":0,"strokeColorName":"","strokeWidth":0,"valueThreshold":"inf"},"name":"person.3.fill","outline":[[0,4.6528282,5.681196700000001],[3,5.83983875,5.681196700000001,6.8618104,4.614791500000001,6.8618104,3.237351450000001],[3,6.8618104,1.8726067000000004,5.8334911,0.8633303500000018,4.6528282,0.8633303500000018],[3,3.47851295,0.8633303500000018,2.4438459999999997,1.8979973,2.4438459999999997,3.250046750000001],[3,2.4438459999999997,4.614791500000001,3.4721653000000003,5.681196700000001,4.6528282,5.681196700000001],[4],[0,1.1171871500000001,11.41312465],[1,8.188469249999999,11.41312465],[3,8.9946208,11.41312465,9.305655649999999,11.095742150000001,9.305655649999999,10.52445365],[3,9.305655649999999,8.7661546,7.51561835,6.652387150000001,4.6528282,6.652387150000001],[3,1.79003805,6.652387150000001,7.500000001048335e-07,8.7661546,7.500000001048335e-07,10.52445365],[3,7.500000001048335e-07,11.095742150000001,0.3110356000000001,11.41312465,1.1171871500000001,11.41312465],[4],[0,19.2778138,5.681196700000001],[3,20.46482435,5.681196700000001,21.486796000000002,4.614791500000001,21.486796000000002,3.237351450000001],[3,21.486796000000002,1.8726067000000004,20.458476700000002,0.8633303500000018,19.2778138,0.8633303500000018],[3,18.0971509,0.8633303500000018,17.06248395,1.8979973,17.06248395,3.250046750000001],[3,17.06248395,4.614791500000001,18.0971509,5.681196700000001,19.2778138,5.681196700000001],[4],[0,15.74217275,11.41312465],[1,22.8071072,11.41312465],[3,23.61325875,11.41312465,23.924293600000002,11.095742150000001,23.924293600000002,10.52445365],[3,23.924293600000002,8.7661546,22.14060395,6.652387150000001,19.2778138,6.652387150000001],[3,16.408676,6.652387150000001,14.624986349999999,8.7661546,14.624986349999999,10.52445365],[3,14.624986349999999,11.095742150000001,14.936021199999997,11.41312465,15.74217275,11.41312465],[4],[0,7.70604785,12.276405050000001],[1,16.22459415,12.276405050000001],[3,17.456038250000002,12.276405050000001,18.1733227,11.521034700000001,18.1733227,10.5688872],[3,18.1733227,8.4360768,15.72947745,5.8081497,11.965321,5.8081497],[3,8.207512199999998,5.8081497,5.7573193,8.4360768,5.7573193,10.5688872],[3,5.7573193,11.521034700000001,6.4809513999999995,12.276405050000001,7.70604785,12.276405050000001],[4],[0,11.97166865,5.5352007500000004],[3,13.33006575,5.5352007500000004,14.510728649999999,4.316451950000001,14.510728649999999,2.7295394500000008],[3,14.510728649999999,1.1616699000000015,13.33006575,4.995000000107552e-05,11.97166865,4.995000000107552e-05],[3,10.613271549999999,4.995000000107552e-05,9.432608649999999,1.1870605000000012,9.432608649999999,2.7422347500000006],[3,9.432608649999999,4.316451950000001,10.606923899999998,5.5352007500000004,11.97166865,5.5352007500000004],[4],[0,7.70604785,11.41312465],[1,16.22459415,11.41312465],[3,16.9037927,11.41312465,17.3100423,11.095742150000001,17.3100423,10.5688872],[3,17.3100423,8.931193500000001,15.25975135,6.6714301,11.965321,6.6714301],[3,8.677238299999999,6.6714301,6.626947350000001,8.931193500000001,6.626947350000001,10.5688872],[3,6.626947350000001,11.095742150000001,7.03319695,11.41312465,7.70604785,11.41312465],[4]],"scaleFactor":1,"symbolScale":"default"},{"alignmentRect":[0,3,15,9],"baseline":2,"canvas":[15,15],"capHeight":9,"fontConfiguration":"default","hierarchical":{"class":"CUIVectorGlyphHierarchicalLayer","gradientType":0,"hierarchyLevel":0,"index":0,"isEraserLayer":0,"isPassthrough":0,"layers":[{"class":"CUIVectorGlyphHierarchicalLayer","gradientType":0,"hierarchyLevel":0,"index":0,"isEraserLayer":0,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"hierarchical-0:primary","opacity":1,"participatesInVariableDraw":1,"path":[[0,6.47460235,12.949199700000001],[3,10.0483293,12.949199700000001,12.94920535,10.04832365,12.94920535,6.474596700000001],[3,12.94920535,2.900869750000002,10.0483293,-6.2999999990154265e-06,6.47460235,-6.2999999990154265e-06],[3,2.9008753999999994,-6.2999999990154265e-06,-6.500000000464468e-07,2.900869750000002,-6.500000000464468e-07,6.474596700000001],[3,-6.500000000464468e-07,10.04832365,2.9008753999999994,12.949199700000001,6.47460235,12.949199700000001],[4],[0,6.47460235,11.8700992],[3,3.4912068499999993,11.8700992,1.0790998499999997,9.457992200000001,1.0790998499999997,6.474596700000001],[3,1.0790998499999997,3.491201200000001,3.4912068499999993,1.079094200000002,6.47460235,1.079094200000002],[3,9.45799785,1.079094200000002,11.87010485,3.491201200000001,11.87010485,6.474596700000001],[3,11.87010485,9.457992200000001,9.45799785,11.8700992,6.47460235,11.8700992],[4]],"strokeWidth":0,"valueThreshold":"inf"}],"lineCap":1,"lineJoin":0,"name":"root","opacity":1,"participatesInVariableDraw":0,"strokeWidth":0,"valueThreshold":"inf"},"imageRect":[1,1,13,13],"locale":"default","multicolor":{"class":"CUIVectorGlyphMulticolorLayer","fillColorName":"","fillColorRGBA":[0,0,0,1],"gradientType":0,"index":0,"isEraserLayer":0,"isPassthrough":0,"layers":[{"class":"CUIVectorGlyphMulticolorLayer","fillColorName":"tintColor","fillColorRGBA":[0,0,0,1],"gradientType":0,"index":0,"isEraserLayer":0,"isPassthrough":1,"lineCap":1,"lineJoin":0,"name":"multicolor-0:tintColor","opacity":1,"participatesInVariableDraw":1,"path":[[0,6.47460235,12.949199700000001],[3,10.0483293,12.949199700000001,12.94920535,10.04832365,12.94920535,6.474596700000001],[3,12.94920535,2.900869750000002,10.0483293,-6.2999999990154265e-06,6.47460235,-6.2999999990154265e-06],[3,2.9008753999999994,-6.2999999990154265e-06,-6.500000000464468e-07,2.900869750000002,-6.500000000464468e-07,6.474596700000001],[3,-6.500000000464468e-07,10.04832365,2.9008753999999994,12.949199700000001,6.47460235,12.949199700000001],[4],[0,6.47460235,11.8700992],[3,3.4912068499999993,11.8700992,1.0790998499999997,9.457992200000001,1.0790998499999997,6.474596700000001],[3,1.0790998499999997,3.491201200000001,3.4912068499999993,1.079094200000002,6.47460235,1.079094200000002],[3,9.45799785,1.079094200000002,11.87010485,3.491201200000001,11.87010485,6.474596700000001],[3,11.87010485,9.457992200000001,9.45799785,11.8700992,6.47460235,11.8700992],[4]],"strokeColorName":"tintColor","strokeWidth":0,"valueThreshold":"inf"}],"lineCap":1,"lineJoin":0,"name":"root","opacity":1,"participatesInVariableDraw":0,"strokeColorName":"","strokeWidth":0,"valueThreshold":"inf"},"name":"circle","outline":[[0,6.47460235,12.949199700000001],[3,10.0483293,12.949199700000001,12.94920535,10.04832365,12.94920535,6.474596700000001],[3,12.94920535,2.900869750000002,10.0483293,-6.2999999990154265e-06,6.47460235,-6.2999999990154265e-06],[3,2.9008753999999994,-6.2999999990154265e-06,-6.500000000464468e-07,2.900869750000002,-6.500000000464468e-07,6.474596700000001],[3,-6.500000000464468e-07,10.04832365,2.9008753999999994,12.949199700000001,6.47460235,12.949199700000001],[4],[0,6.47460235,11.8700992],[3,3.4912068499999993,11.8700992,1.0790998499999997,9.457992200000001,1.0790998499999997,6.474596700000001],[3,1.0790998499999997,3.491201200000001,3.4912068499999993,1.079094200000002,6.47460235,1.079094200000002],[3,9.45799785,1.079094200000002,11.87010485,3.491201200000001,11.87010485,6.474596700000001],[3,11.87010485,9.457992200000001,9.45799785,11.8700992,6.47460235,11.8700992],[4]],"scaleFactor":1,"symbolScale":"default"}],"sourceOS":"Version 26.3.1 (Build 25D2128)","version":2}"#
