@testable import SwiftUI
import AppKit

@main struct HierarchyProbe {
    @MainActor static func main() {
        precondition(MemoryLayout<HierarchicalShapeStyle>.size == 4)
        precondition(MemoryLayout<HierarchicalShapeStyle>.alignment == 4)
        let styles: [HierarchicalShapeStyle] = [.primary,.secondary,.tertiary,.quaternary,.quinary]
        for (index,style) in styles.enumerated() {
            precondition(withUnsafeBytes(of: style) { $0.load(as: UInt32.self) } == UInt32(index))
        }
        let overlay = _OverlayStyleModifier(style: HierarchicalShapeStyle.secondary, ignoresSafeAreaEdges: [.top,.leading])
        precondition(overlay.ignoresSafeAreaEdges == [.top,.leading])
        precondition(MemoryLayout<_OverlayStyleModifier<HierarchicalShapeStyle>>.size == 5)
        precondition(MemoryLayout<_OverlayStyleModifier<HierarchicalShapeStyle>>.stride == 8)
        let erased = AnyView(Rectangle().fill(.secondary).overlay(HierarchicalShapeStyle.tertiary))
        withExtendedLifetime(erased) {}
        var environment = EnvironmentValues()
        environment.foregroundColor = Color(.sRGB,red:0.2,green:0.4,blue:0.8,opacity:0.8)
        for (index,style) in styles.enumerated() {
            let color = style.nativeColor(in: environment).usingColorSpace(.sRGB)!
            let factors: [CGFloat] = [1,0.5,0.25,0.18,0.18]
            precondition(abs(Double(color.alphaComponent - 0.8 * factors[index])) < 0.0001)
            precondition(abs(Double(color.redComponent - 0.2)) < 0.0001)
            precondition(abs(Double(color.blueComponent - 0.8)) < 0.0001)
        }
        let hosted = overlay.hostingContent(Rectangle())
        precondition(hosted is NativeLayersContent<Rectangle, _ShapeView<Rectangle, HierarchicalShapeStyle>>)
        let host = NSHostingController(rootView: Rectangle().fill(Color(.sRGB,red:1,green:0,blue:0,opacity:1)).overlay(HierarchicalShapeStyle.secondary))
        _ = host.view
        host.view.layoutSubtreeIfNeeded()
        precondition(!host.view.subviews.isEmpty)
        let layers = NativeLayersController()
        layers.view.frame = CGRect(x:0,y:0,width:20,height:20)
        let red = Color(.sRGB,red:1,green:0,blue:0,opacity:1)
        let blue = Color(.sRGB,red:0,green:0,blue:1,opacity:0.5)
        layers.update(primary:Rectangle().fill(red), secondary:Rectangle().fill(blue),isOverlay:true,alignment:.center)
        precondition(layers.view.subviews.count == 2)
        precondition(layers.view.subviews.allSatisfy { $0.frame == layers.view.bounds })
        var pixels = [UInt8](repeating:0,count:20*20*4)
        pixels.withUnsafeMutableBytes { bytes in
            let context = CGContext(data:bytes.baseAddress!,width:20,height:20,bitsPerComponent:8,bytesPerRow:80,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext:context,flipped:true)
            for layer in layers.view.subviews { layer.draw(layer.bounds) }
            NSGraphicsContext.restoreGraphicsState()
        }
        let offset = 10*80+10*4
        precondition(abs(Int(pixels[offset])-128) <= 1)
        precondition(pixels[offset+1] == 0)
        precondition(abs(Int(pixels[offset+2])-128) <= 1)
        precondition(pixels[offset+3] == 255)
        layers.removeLayers()
        print("HierarchicalStyle owned PASS")
    }
}
