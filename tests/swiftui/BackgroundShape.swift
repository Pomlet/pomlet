@testable import SwiftUI
import AppKit

private final class Counts { var made=0;var updated=0;var dismantled=0;weak var view:NSView? }
@MainActor private final class ForegroundView:NSView {
    override func draw(_ dirtyRect:NSRect) { NSColor.blue.setFill();NSBezierPath(rect:CGRect(x:40,y:40,width:20,height:20)).fill() }
}
private struct Child:NSViewControllerRepresentable {
    let counts:Counts
    func makeCoordinator()->Counts {counts}
    func makeNSViewController(context:Context)->NSViewController {
        counts.made += 1
        let c=NSViewController();c.view=ForegroundView(frame:CGRect(x:0,y:0,width:100,height:100));counts.view=c.view;return c
    }
    func updateNSViewController(_ controller:NSViewController,context:Context) {counts.updated += 1}
    static func dismantleNSViewController(_ controller:NSViewController,coordinator:Counts) {coordinator.dismantled += 1}
}
@MainActor private func pixels(_ view:NSView)->[UInt8] {
    var bytes=[UInt8](repeating:0,count:100*100*4)
    bytes.withUnsafeMutableBytes { b in
        let context=CGContext(data:b.baseAddress,width:100,height:100,bitsPerComponent:8,bytesPerRow:400,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        view.displayIgnoringOpacity(view.bounds,in:NSGraphicsContext(cgContext:context,flipped:false))
    }
    return bytes
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let counts=Counts()
        let shape=RoundedRectangle(cornerRadius:20,style:.circular)
        let host=NSHostingController(rootView:Child(counts:counts).background(Color.red,in:shape,fillStyle:FillStyle(antialiased:false)))
        host.view.setFrameSize(CGSize(width:100,height:100))
        let c=host.children[0] as! NativeLayersController
        let child=counts.view!,background=c.view.subviews[0]
        precondition(c.view.subviews.count==2 && c.view.subviews[1]===child && background is NativeShapeView)
        precondition(background.frame==c.view.bounds && child.frame==c.view.bounds)
        let first=pixels(c.view)
        precondition(first[50*400+50*4+2]==255 && first[50*400+50*4]==0,"background must remain below foreground")
        precondition(first[50*400+4]==255 && first[50*400+7]==255,"un-inset background fills its edge")
        precondition(first[4+3]==0,"rounded background corner stays transparent")
        c.update(primary:Child(counts:counts),secondary:shape.fill(Color(.sRGB,red:0,green:1,blue:0,opacity:1),style:FillStyle(antialiased:false)),isOverlay:false,alignment:.center)
        precondition(c.view.subviews[0]===background && counts.view===child && counts.made==1 && counts.updated==2)
        c.view.setFrameSize(CGSize(width:80,height:60))
        precondition(background.frame==c.view.bounds && child.frame==c.view.bounds)
        c.view.setFrameSize(CGSize(width:100,height:100))
        c.update(primary:Child(counts:counts),secondary:shape.inset(by:4).fill(Color.red,style:FillStyle(antialiased:false)),isOverlay:false,alignment:.center)
        let second=pixels(c.view)
        precondition(second[50*400+2*4+3]==0 && second[50*400+6*4]==255 && second[50*400+6*4+3]==255,"explicit inset shrinks background geometry")
        precondition(second[50*400+50*4+2]==255 && counts.made==1 && counts.dismantled==0)
        c.update(primary:Child(counts:counts),secondary:shape.fill(BackgroundStyle()),isOverlay:false,alignment:.center)
        let defaultPaint=pixels(c.view)
        precondition(defaultPaint[50*400+10*4+3]>0,"default background paints")
        c.removeLayers()
        precondition(counts.dismantled==1 && child.superview==nil)
        fputs("BACKGROUND SHAPE OWNED PIXELS LIFECYCLE PASS\n",stderr);fflush(stderr)
    }
}
