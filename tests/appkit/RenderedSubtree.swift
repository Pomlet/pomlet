import AppKit
import CoreGraphics

@MainActor private final class Child: NSView {
    var draws = 0
    var presses = 0
    override func mouseDown(with event: NSEvent) { presses += 1 }
    override func draw(_ dirtyRect: NSRect) { draws += 1; let c=NSGraphicsContext.current!.cgContext; c.setFillColor(CGColor(red:1,green:0,blue:0,alpha:1)); c.fill(bounds) }
}
@MainActor private final class Group: NSView {
    let child = Child(frame: CGRect(x:0,y:0,width:10,height:10))
    var color = NSColor.blue
    var captures = 0
    private var image: CGImage?
    override init(frame: NSRect) { super.init(frame:frame); addSubview(child) }
    required init?(coder:NSCoder) { nil }
    @objc(_darlingRenderedSubtreeBounds) func paintBounds() -> CGRect { bounds.insetBy(dx:-4,dy:-4) }
    @objc(_darlingRenderedSubtreeImage) func render() -> CGImage? {
        captures += 1
        let rect = paintBounds()
        let c = CGContext(data:nil,width:Int(rect.width),height:Int(rect.height),bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(color.cgColor); c.fill(CGRect(origin:.zero,size:rect.size))
        c.translateBy(x:-rect.minX,y:-rect.minY)
        child.displayIgnoringOpacity(child.bounds,in:NSGraphicsContext(cgContext:c,flipped:false))

        image = c.makeImage(); return image
    }
}
@MainActor private final class WindowRoot: NSView {
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let c=NSGraphicsContext.current!.cgContext
        c.setFillColor(CGColor(red:1,green:1,blue:1,alpha:1)); c.fill(bounds)
    }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let parent = NSView(frame:CGRect(x:0,y:0,width:30,height:30))
        let group = Group(frame:CGRect(x:10,y:10,width:10,height:10)); parent.addSubview(group)
        let c = CGContext(data:nil,width:30,height:30,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        func draw() { c.clear(parent.bounds); parent.displayIgnoringOpacity(parent.bounds,in:NSGraphicsContext(cgContext:c,flipped:false)) }
        func pixel(_ x:Int,_ y:Int)->[UInt8] { let p=c.data!.assumingMemoryBound(to:UInt8.self);return (0..<4).map{p[y*c.bytesPerRow+x*4+$0]} }
        draw()
        fputs("pixels \(pixel(7,7)) \(pixel(12,12)) \(pixel(4,4)) counts \(group.captures) \(group.child.draws)\n",stderr)
        precondition(pixel(7,7)==[0,0,255,255] && pixel(12,12)==[255,0,0,255] && pixel(4,4)==[0,0,0,0])
        precondition(group.captures==1 && group.child.draws==1)
        precondition(parent.hitTest(CGPoint(x:12,y:12))===group.child)
        group.color = .green; group.child.needsDisplay=true
        precondition(group.needsDisplay)
        draw();precondition(pixel(7,7)==[0,255,0,255] && group.child.draws==2)
        group.frame.size=CGSize(width:12,height:12);draw();precondition(pixel(24,10)==[0,255,0,255])
        let cropped=NSView(frame:CGRect(x:0,y:0,width:12,height:12)); cropped.clipsToBounds=true; group.removeFromSuperview();cropped.addSubview(group)
        c.clear(parent.bounds);cropped.displayIgnoringOpacity(cropped.bounds,in:NSGraphicsContext(cgContext:c,flipped:false))
        precondition(pixel(13,13)==[0,0,0,0])

        group.removeFromSuperview()
        let root=WindowRoot(frame:parent.frame);root.addSubview(group)
        let window=NSWindow(contentRect:parent.frame,styleMask:.borderless,backing:.buffered,defer:false)
        window.contentView=root;window.orderFront(nil);root.display()
        guard let port=window.graphicsContext?.cgContext,let screenImage=port.makeImage() else { preconditionFailure("window image") }
        let reference=CGContext(data:nil,width:30,height:30,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        reference.draw(screenImage,in:parent.bounds)
        let bytes=reference.data!.assumingMemoryBound(to:UInt8.self)
        let p=(0..<4).map{bytes[10*reference.bytesPerRow+24*4+$0]}
        fputs("window outside \(p)\n",stderr)
        precondition(p==[0,255,0,255])
        group.color = .blue; group.child.needsDisplay=true;root.displayIfNeeded()
        reference.clear(parent.bounds);reference.draw(port.makeImage()!,in:parent.bounds)
        precondition((0..<4).map{bytes[10*reference.bytesPerRow+24*4+$0]}==[0,0,255,255])
        group.frame.origin=CGPoint(x:15,y:10);root.displayIfNeeded()
        reference.clear(parent.bounds);reference.draw(port.makeImage()!,in:parent.bounds)
        precondition((0..<4).map{bytes[10*reference.bytesPerRow+7*4+$0]}==[255,255,255,255])
        let event=NSEvent.mouseEvent(with:.leftMouseDown,location:CGPoint(x:17,y:12),modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
        window.sendEvent(event);precondition(group.child.presses==1)
        window.orderOut(nil)
        weak var released:Group?
        autoreleasepool {
            let ephemeral=Group(frame:CGRect(x:0,y:0,width:10,height:10))
            released=ephemeral
            let holder=NSView(frame:ephemeral.frame);holder.addSubview(ephemeral)
            _=ephemeral.render()
            ephemeral.removeFromSuperview()
        }
        precondition(released==nil)
        fputs("RENDERED SUBTREE WINDOW PIXELS PASS\n",stderr)
        fputs("RENDERED SUBTREE OFFSCREEN OUTSETS UPDATE RESIZE HIT CLIP PASS\n",stderr)
    }
}
