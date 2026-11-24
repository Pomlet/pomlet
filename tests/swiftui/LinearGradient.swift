@testable import SwiftUI
import AppKit

@main struct GradientProbe {
    @MainActor static func main() {
        precondition(MemoryLayout<Gradient>.size == 8)
        precondition(MemoryLayout<Gradient.Stop>.size == 16)
        precondition(MemoryLayout<LinearGradient>.size == 40)
        precondition(MemoryLayout<LinearGradient>.stride == 40)
        precondition(Gradient(colors: []).stops.isEmpty)
        precondition(Gradient(colors: [.red]).stops.map(\.location) == [0])
        let source = Gradient(colors: [.red, .blue, .white])
        precondition(source.stops.map(\.location) == [0, 0.5, 1])
        var copy = source
        copy.stops[1].location = 0.75
        precondition(source.stops[1].location == 0.5)
        precondition(copy != source)
        let value = LinearGradient(gradient: copy, startPoint: .topLeading, endPoint: .bottomTrailing)
        let shape: _ShapeView<Rectangle, LinearGradient> = value.body
        precondition(MemoryLayout.size(ofValue: shape) >= MemoryLayout<LinearGradient>.size)
        precondition(Gradient(stops: source.stops) == source)
        precondition(shape.style.gradient == copy)
        precondition(shape.style.startPoint == .topLeading)
        precondition(shape.style.endPoint == .bottomTrailing)
        func render(_ gradient: Gradient, start: UnitPoint = .leading, end: UnitPoint = .trailing, path: CGPath? = nil, style: FillStyle = FillStyle()) -> [UInt8] {
            var pixels = [UInt8](repeating: 0, count: 100 * 20 * 4)
            pixels.withUnsafeMutableBytes { bytes in
                let context = CGContext(data: bytes.baseAddress!, width: 100, height: 20, bitsPerComponent: 8, bytesPerRow: 400, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                NativeShapePaint.linear(gradient, start, end).fill(path: path ?? CGPath(rect: CGRect(x:0,y:0,width:100,height:20), transform: nil), in: CGRect(x:0,y:0,width:100,height:20), style:style, context:context)
            }
            return pixels
        }
        let red = Color(.sRGB, red:1, green:0, blue:0, opacity:1)
        let blue = Color(.sRGB, red:0, green:0, blue:1, opacity:1)
        let pixels = render(Gradient(colors:[red,blue]))
        precondition(pixels[4000] > 245 && pixels[4002] < 10)
        precondition(pixels[4396] < 10 && pixels[4398] > 245)
        precondition(abs(Int(pixels[4200])-Int(pixels[4202])) < 5)
        let reverse = render(Gradient(colors:[red,blue]),start:.trailing,end:.leading)
        precondition(reverse[4000] < 10 && reverse[4002] > 245)
        let vertical = render(Gradient(colors:[red,blue]),start:.top,end:.bottom)
        // Bitmap rows run opposite the default CGContext y axis.
        precondition(vertical[7800] > 240 && vertical[7802] < 15)
        precondition(vertical[200] < 15 && vertical[202] > 240)
        precondition(NativeShapeView().isFlipped)
        let single = render(Gradient(colors:[red]))
        precondition(single[4200] > 245 && single[4203] == 255)
        precondition(render(Gradient(colors:[])).allSatisfy { $0 == 0 })
        let clip = render(Gradient(colors:[red,blue]), path:CGPath(rect:CGRect(x:25,y:5,width:50,height:10),transform:nil))
        precondition(clip[4003] == 0 && clip[4203] == 255 && clip[4399] == 0)
        let holes = CGMutablePath()
        holes.addRect(CGRect(x:0,y:0,width:100,height:20))
        holes.addRect(CGRect(x:40,y:5,width:20,height:10))
        let evenOdd = render(Gradient(colors:[red,blue]),path:holes,style:FillStyle(eoFill:true))
        precondition(evenOdd[4203] == 0 && evenOdd[4103] == 255)
        weak var storage: Color.Storage?
        var retained: LinearGradient?
        do {
            let color = Color(.sRGB,red:0.2,green:0.3,blue:0.4,opacity:1)
            storage = color.storage
            retained = LinearGradient(colors:[color],startPoint:.top,endPoint:.bottom)
        }
        precondition(storage != nil)
        var retainedCopy = retained
        retained = nil
        precondition(storage != nil)
        retainedCopy?.gradient.stops.removeAll()
        precondition(storage == nil)
        print("LinearGradient owned PASS")
    }
}
