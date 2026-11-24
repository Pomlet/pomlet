@testable import SwiftUI
import AppKit

private struct LeftHalf: Shape {
    typealias AnimatableData=EmptyAnimatableData
    var body:_ShapeView<Self,ForegroundStyle>{_ShapeView(shape:self,style:ForegroundStyle())}
    func path(in r:CGRect)->Path{Path(CGRect(x:r.minX,y:r.minY,width:r.width/2,height:r.height))}
}
private struct Pair:NSViewControllerRepresentable {
    func makeNSViewController(context:Context)->NativeLayersController{NativeLayersController()}
    func updateNSViewController(_ c:NativeLayersController,context:Context){
        c.update(primary:LeftHalf().fill(HierarchicalShapeStyle.primary,style:FillStyle(antialiased:false)),secondary:Rectangle().fill(HierarchicalShapeStyle.secondary,style:FillStyle(antialiased:false)),isOverlay:false,alignment:.center)
    }
}
@MainActor private func samples(_ view:NSView)->(UInt8,UInt8,UInt8,UInt8){
    var data=[UInt8](repeating:0,count:40*20*4)
    data.withUnsafeMutableBytes{ b in
        let c=CGContext(data:b.baseAddress,width:40,height:20,bitsPerComponent:8,bytesPerRow:160,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        view.displayIgnoringOpacity(view.bounds,in:NSGraphicsContext(cgContext:c,flipped:false))
    }
    return(data[10*160+10*4],data[10*160+10*4+2],data[10*160+30*4],data[10*160+30*4+2])
}
@main private struct Main {
    @MainActor static func main(){
        _ = NSApplication.shared
        let red=Color(.sRGB,red:1,green:0,blue:0,opacity:1),blue=Color(.sRGB,red:0,green:0,blue:1,opacity:1)
        let host=NSHostingController(rootView:Pair().foregroundStyle(red,blue))
        host.view.setFrameSize(CGSize(width:40,height:20))
        let initial=samples(host.view)
        precondition(initial.0==255 && initial.1==0 && initial.2==0 && initial.3==255)
        let child=host.view.subviews[0]
        host.rootView=Pair().foregroundStyle(blue,red)
        precondition(host.view.subviews[0]===child)
        let swapped=samples(host.view)
        precondition(swapped.0==0 && swapped.1==255 && swapped.2==255 && swapped.3==0)
        let text=NSHostingController(rootView:Text("secondary").foregroundStyle(HierarchicalShapeStyle.secondary).foregroundStyle(red,blue))
        func field(_ view:NSView)->NSTextField?{
            if let field=view as? NSTextField{return field}
            for child in view.subviews{if let found=field(child){return found}}
            return nil
        }
        let secondary=field(text.view)!.textColor!.usingColorSpace(.sRGB)!
        precondition(secondary.blueComponent>0.99 && secondary.redComponent<0.01)
        var env=EnvironmentValues()
        env.nativeForegroundPaints=NativeForegroundPaints(primary:.solid(NSColor.red),secondary:.solid(NSColor.blue))
        let old=env.nativeForegroundPaints
        var copy=env
        copy.font = .title
        precondition(copy.nativeForegroundPaints===old && env.font==nil && copy.font != nil)
        copy.font=nil
        precondition(copy.nativeForegroundPaints===old && copy.font==nil)
        if case .solid(let tertiary)=nativePaint(HierarchicalShapeStyle.tertiary,in:env){precondition(tertiary===NSColor.blue || tertiary.isEqual(NSColor.blue))}
        else{preconditionFailure()}
        let single = NativeForegroundPaints(single: .solid(NSColor.red))
        for (level, opacity) in [1.0,0.5,0.25,0.18].enumerated() {
            if case .solid(let paint) = single.at(UInt32(level)) { precondition(abs(Double(paint.alphaComponent) - opacity) < 0.00001) }
            else { preconditionFailure() }
        }
        let gradient=LinearGradient(colors:[red,blue],startPoint:.leading,endPoint:.trailing)
        if case .linear(_,let start,let end)=nativePaint(gradient,in:env){precondition(start == .leading && end == .trailing)}
        else{preconditionFailure()}
        fputs("FOREGROUND TWO LEVEL PIXELS TEXT ENV COPY PASS\n",stderr);fflush(stderr)
    }
}
