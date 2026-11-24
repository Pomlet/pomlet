@testable import SwiftUI
import AppKit

private final class Counts { var made=0; var updated=0; var dismantled=0; weak var view:NSView? }
@MainActor private final class PaintView: NSView {
    override func draw(_ dirtyRect:NSRect) { NSColor.red.setFill(); NSBezierPath(rect:bounds).fill() }
}
private struct Child: NSViewControllerRepresentable {
    let counts: Counts
    func makeCoordinator() -> Counts { counts }
    func makeNSViewController(context:Context) -> NSViewController {
        counts.made += 1
        let c=NSViewController();c.view=PaintView(frame:CGRect(x:0,y:0,width:100,height:100));counts.view=c.view;return c
    }
    func updateNSViewController(_ controller:NSViewController,context:Context) { counts.updated += 1 }
    static func dismantleNSViewController(_ controller:NSViewController,coordinator:Counts) { coordinator.dismantled += 1 }
}
@MainActor private final class FlippedParent: NSView { override var isFlipped:Bool {true} }
private struct RingShape: Shape {
    typealias AnimatableData = EmptyAnimatableData
    var body:_ShapeView<Self,ForegroundStyle> { _ShapeView(shape:self,style:ForegroundStyle()) }
    func path(in rect:CGRect) -> Path {
        let p=CGMutablePath();p.addRect(rect);p.addRect(rect.insetBy(dx:25,dy:25));return Path(p)
    }
}
private final class Token: @unchecked Sendable {}
private struct HeldShape: Shape {
    let token:Token
    typealias AnimatableData = EmptyAnimatableData
    var body:_ShapeView<Self,ForegroundStyle> { _ShapeView(shape:self,style:ForegroundStyle()) }
    func path(in rect:CGRect) -> Path { Path(rect) }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let counts=Counts(), controller=NativeContentShapeController()
        let container=controller.view as! NativeContentShapeContainer
        container.setFrameSize(CGSize(width:100,height:100))
        controller.update(primary:Child(counts:counts),secondary:EmptyView(),isOverlay:false,alignment:.center)
        let child=counts.view!
        container.path = { RoundedRectangle(cornerRadius:20,style:.circular).path(in:$0) }
        precondition(container.hitTest(CGPoint(x:50,y:50)) === child)
        precondition(container.hitTest(CGPoint(x:1,y:1)) == nil)
        precondition(container.hitTest(CGPoint(x:50,y:1)) === child)
        precondition(!container.responds(to:NSSelectorFromString("_darlingClippingPath")))

        var pixels=[UInt8](repeating:0,count:100*100*4)
        pixels.withUnsafeMutableBytes { bytes in
            let context=CGContext(data:bytes.baseAddress,width:100,height:100,bitsPerComponent:8,bytesPerRow:400,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            container.displayIgnoringOpacity(container.bounds,in:NSGraphicsContext(cgContext:context,flipped:false))
        }
        precondition(pixels[4+3]==255 && pixels[50*400+50*4+3]==255,"content shape must not clip corner pixels")

        container.path = { RingShape().path(in:$0) }
        container.eoFill=true
        precondition(container.hitTest(CGPoint(x:50,y:50)) == nil)
        precondition(container.hitTest(CGPoint(x:10,y:10)) === child)
        container.eoFill=false
        precondition(container.hitTest(CGPoint(x:50,y:50)) === child)
        container.kind = .accessibility
        container.eoFill=true
        precondition(container.hitTest(CGPoint(x:50,y:50)) === child,"noninteraction kind must retain normal hit testing")
        container.kind = [.interaction,.accessibility]
        precondition(container.hitTest(CGPoint(x:50,y:50)) == nil)

        let parent=FlippedParent(frame:CGRect(x:40,y:30,width:200,height:200))
        parent.addSubview(container)
        container.frame=CGRect(x:10,y:15,width:100,height:100)
        container.bounds=CGRect(x:20,y:30,width:100,height:100)
        container.path = { UnevenRoundedRectangle(topLeadingRadius:40,style:.circular).path(in:$0) }
        let inside=container.convert(CGPoint(x:70,y:80),to:parent)
        let outside=container.convert(CGPoint(x:21,y:31),to:parent)
        precondition(container.hitTest(inside) === child)
        precondition(container.hitTest(outside) == nil)
        container.isHidden=true
        precondition(container.hitTest(inside) == nil)
        container.isHidden=false
        controller.update(primary:Child(counts:counts),secondary:EmptyView(),isOverlay:false,alignment:.center)
        precondition(counts.made==1 && counts.updated==2 && counts.dismantled==0 && counts.view===child)
        weak var weakToken:Token?
        do { let token=Token();weakToken=token;let shape=HeldShape(token:token);container.path={shape.path(in:$0)} }
        precondition(weakToken != nil)
        container.path=nil
        precondition(weakToken == nil)
        controller.removeLayers()
        precondition(counts.dismantled==1 && child.superview==nil)
        fputs("CONTENT SHAPE OWNED HIT TEST PIXELS PASS\n",stderr)
        fflush(stderr)
    }
}
