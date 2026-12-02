@testable import SwiftUI
import AppKit
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_ShadowEffect>.size == 32)
        precondition(!_ShadowEffect._requiresMainThread && _ShadowEffect._tracksEnvironmentDependencies)
        let colors: [[Float]] = [[0,0,0,128],[128,128,128,128],[95.2621,76.311386,56.999043,128],[103.99713,112.59742,83.9103,128],[47.605865,60.842533,109.72829,128],[41.767536,45.583004,55.76134,89.6]]
        let inputs: [[Double]] = [[0,0,0,1],[1,1,1,1],[1,0,0,1],[0,1,0,1],[0,0,1,1],[0.2,0.4,0.6,0.7]]
        for (rgba,expected) in zip(inputs,colors) {
            let effect = _ShadowEffect(color:Color(.sRGB,red:rgba[0],green:rgba[1],blue:rgba[2],opacity:rgba[3]),radius:-3,offset:CGSize(width:2,height:4))
            var resolved = effect.resolve(in:EnvironmentValues())
            let data = resolved.animatableData
            let values = [data.first.first,data.first.second.first,data.first.second.second.first,data.first.second.second.second]
            for (a,b) in zip(values,expected) { precondition(abs(Double(a)-Double(b)) < 0.00015) }
            resolved.animatableData = data
            let again = resolved.animatableData
            precondition(abs(Double(again.first.first)-Double(data.first.first)) < 0.00015)
            precondition(again.second.first == -3 && again.second.second.first == 2 && again.second.second.second == 4)
            var half = data
            half.scale(by: 0.5)
            resolved.animatableData = half
            let result = resolved.animatableData
            precondition(abs(Double(result.first.second.second.second) - Double(data.first.second.second.second) / 2) < 0.00015)
            precondition(result.second.first == -1.5 && result.second.second.first == 1 && result.second.second.second == 2)
        }
        var value = _ShadowEffect(color:.red,radius:5,offset:.zero)
        let copy=value;value.color = .blue
        precondition(copy.color == .red && value != copy)
        let host=NSHostingController(rootView:Rectangle().fill(Color.red).shadow(radius:2,x:3,y:4))
        let view=host.view
        host.rootView=Rectangle().fill(Color.blue).shadow(radius:3,x:4,y:2)
        precondition(host.view === view)
        func shape(_ view:NSView) -> NativeShapeView? {
            if let result=view as? NativeShapeView { return result }
            return view.subviews.lazy.compactMap { shape($0) }.first
        }
        func group(_ view:NSView) -> NativeShadowContainer? {
            if let result=view as? NativeShadowContainer { return result }
            return view.subviews.lazy.compactMap { group($0) }.first
        }
        let retained=shape(view)!
        let retainedGroup=group(view)!
        host.rootView=Rectangle().fill(Color.red).shadow(radius:4,x:2,y:1)
        precondition(shape(view) === retained && group(view) === retainedGroup)
        view.frame.size=CGSize(width:40,height:20);view.layoutSubtreeIfNeeded()
        precondition(retained.frame.size == retainedGroup.bounds.size)
        let container=NativeShadowContainer(frame:CGRect(x:0,y:0,width:10,height:10))
        let child=NativeShapeView(frame:container.bounds)
        child.path={Path(CGPath(rect:$0,transform:nil))};child.paint = .solid(NSColor.red)
        container.addSubview(child)
        container.effect = _ShadowEffect(color:.blue,radius:0,offset:CGSize(width:5,height:0)).resolve(in:EnvironmentValues())
        let rect=container.paintBounds()
        let image=container.renderImage()!
        let c=CGContext(data:nil,width:image.width,height:image.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(image,in:CGRect(origin:.zero,size:CGSize(width:image.width,height:image.height)))
        let p=c.data!.assumingMemoryBound(to:UInt8.self)
        func pixel(_ x:Int,_ y:Int)->[UInt8] {(0..<4).map{p[y*c.bytesPerRow+(x-Int(rect.minX))*4+$0]}}
        precondition(pixel(7,5)==[255,0,0,255] && pixel(13,5)==[0,0,255,255])
        container.frame.size=CGSize(width:6,height:6);child.frame=container.bounds
        child.paint = .solid(NSColor.red.withAlphaComponent(0.5))
        container.effect = _ShadowEffect(color:Color(.sRGB,red:0,green:0,blue:1,opacity:0.5),radius:2,offset:CGSize(width:10,height:0)).resolve(in:EnvironmentValues())
        let blurred=container.renderImage()!
        let blur=CGContext(data:nil,width:blurred.width,height:blurred.height,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        blur.draw(blurred,in:CGRect(origin:.zero,size:CGSize(width:blurred.width,height:blurred.height)))
        let bytes=blur.data!.assumingMemoryBound(to:UInt8.self)
        let native=[2,5,12,22,34,44,49,49,44,34,22,12,5,2,0]
        for (x,expected) in zip(6...20,native) {
            let alpha=Int(bytes[10*blur.bytesPerRow+(x-Int(container.paintBounds().minX))*4+3])
            precondition(abs(alpha-expected)<=2)
        }
        if ProcessInfo.processInfo.environment["POMLET_RENDERED_SUBTREE_TEST"] == "1" {
            let root=NSView(frame:CGRect(x:0,y:0,width:30,height:30))
            container.frame=CGRect(x:10,y:10,width:10,height:10);child.frame=container.bounds
            child.paint = .solid(NSColor.red)
            container.effect = _ShadowEffect(color:.blue,radius:0,offset:CGSize(width:5,height:0)).resolve(in:EnvironmentValues())
            root.addSubview(container)
            let window=NSWindow(contentRect:root.frame,styleMask:.borderless,backing:.buffered,defer:false)
            window.contentView=root;window.orderFront(nil);root.display()
            let port=window.graphicsContext!.cgContext
            let capture=CGContext(data:nil,width:30,height:30,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            capture.draw(port.makeImage()!,in:root.bounds)
            let data=capture.data!.assumingMemoryBound(to:UInt8.self)
            precondition((0..<4).map{data[15*capture.bytesPerRow+23*4+$0]} == [0,0,255,255])
            container.effect = _ShadowEffect(color:Color(.sRGB,red:0,green:1,blue:0,opacity:1),radius:0,offset:CGSize(width:5,height:0)).resolve(in:EnvironmentValues())
            container.needsDisplay=true;root.displayIfNeeded()
            capture.clear(root.bounds);capture.draw(port.makeImage()!,in:root.bounds)
            precondition((0..<4).map{data[15*capture.bytesPerRow+23*4+$0]} == [0,255,0,255])
            window.orderOut(nil);container.removeFromSuperview()
            fputs("SHADOW ACTUAL WINDOW OUTSETS UPDATE PIXELS PASS\n",stderr)
        }
        weak var released:NativeShadowContainer?
        autoreleasepool {
            let transient=NativeShadowContainer(frame:CGRect(x:0,y:0,width:6,height:6))
            released=transient
            _=transient.renderImage()
        }
        precondition(released==nil)
        fputs("SHADOW OWNED OFFSET BLUR ALPHA RETAINED UPDATE RESIZE ARC PASS\n",stderr)
        fputs("SHADOW SDK ABI ANIMATION COPY HOST PASS\n",stderr)
    }
}
