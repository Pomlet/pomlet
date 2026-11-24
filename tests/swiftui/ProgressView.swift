@testable import SwiftUI
import AppKit

private final class ProgressCounts {
    var made = 0
    var updated = 0
    var dismantled = 0
    weak var view: NSView?
}
private struct ProgressChild: NSViewControllerRepresentable {
    let counts: ProgressCounts
    func makeCoordinator() -> ProgressCounts { counts }
    func makeNSViewController(context: Context) -> NSViewController {
        counts.made += 1
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: 30, height: 4))
        counts.view = controller.view
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) { counts.updated += 1 }
    static func dismantleNSViewController(_ controller: NSViewController, coordinator: ProgressCounts) { coordinator.dismantled += 1 }
}

@MainActor private func renderProgress(_ view: NSView, width: Int, height: Int) -> [UInt8] {
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    pixels.withUnsafeMutableBytes { bytes in
        let context = CGContext(data: bytes.baseAddress!, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        view.displayIgnoringOpacity(view.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
    }
    return pixels
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let cases: [(Double?, Double, Double?)] = [(nil,1,nil),(-1,1,nil),(2,1,1),(0.5,2,0.25),(.nan,1,nil),(1,0,1),(0,0,nil),(.infinity,1,1),(0.5,.infinity,0),(1,-1,nil)]
        for (value,total,expected) in cases { precondition(progressFraction(value,total:total) == expected) }
        let indicator = NativeProgressIndicator(frame: CGRect(x: 0, y: 0, width: 100, height: 8))
        indicator.tint = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        indicator.layout = .bar
        indicator.fraction = 0.25
        let bar = renderProgress(indicator,width:100,height:8)
        precondition(bar[4*400+10*4] > 245 && bar[4*400+10*4+3] > 245)
        precondition(bar[4*400+80*4+3] > 30 && bar[4*400+80*4+3] < 45)
        indicator.fraction = 0
        let empty = renderProgress(indicator,width:100,height:8)
        precondition(empty[4*400+10*4+3] < 45)
        indicator.fraction = 1
        let full = renderProgress(indicator,width:100,height:8)
        precondition(full[4*400+80*4+3] > 245)
        indicator.layout = .circular
        indicator.setFrameSize(CGSize(width:24,height:24))
        indicator.fraction = 0.5
        let circle = renderProgress(indicator,width:24,height:24)
        let opaque = stride(from:3,to:circle.count,by:4).filter { circle[$0] > 200 }.count
        precondition(opaque > 20 && opaque < 120, "determinate circular arc pixels")
        precondition(circle[12*96+12*4+3] == 0,"circle center remains transparent")
        for i in stride(from:0,to:circle.count,by:4) where circle[i+3] > 200 {
            precondition(circle[i] > 200 && circle[i+1] < 10 && circle[i+2] < 10,"explicit tint colors indicator")
        }
        let labelCounts = ProgressCounts(), valueCounts = ProgressCounts()
        let configuration = ProgressViewStyleConfiguration(fractionCompleted:0.25,label:.init(content:AnyView(ProgressChild(counts:labelCounts))),currentValueLabel:.init(content:AnyView(ProgressChild(counts:valueCounts))),alwaysIndeterminate:false)
        var controller: NativeProgressController? = NativeProgressController()
        controller!.update(configuration:configuration,layout:.circular,tint:.red)
        let labelView = labelCounts.view!, valueView = valueCounts.view!
        controller!.update(configuration:configuration,layout:.bar,tint:.blue)
        precondition(labelCounts.made == 1 && valueCounts.made == 1)
        precondition(labelCounts.view === labelView && valueCounts.view === valueView)
        precondition(labelCounts.updated == 2 && valueCounts.updated == 2)
        controller!.dismantle()
        precondition(labelCounts.dismantled == 1 && valueCounts.dismantled == 1)
        controller = nil
        precondition(labelCounts.dismantled == 1 && valueCounts.dismantled == 1)
        weak var released: NativeProgressIndicator?
        autoreleasepool {
            var animated: NativeProgressIndicator? = NativeProgressIndicator(frame:CGRect(x:0,y:0,width:24,height:24))
            released = animated
            animated!.tint = .red
            animated!.fraction = nil
            precondition(animated!.timer == nil,"detached indicator has no timer")
            let window = NSWindow(contentRect:animated!.frame,styleMask:.borderless,backing:.buffered,defer:false)
            window.contentView = animated
            precondition(animated!.timer != nil,"window attachment starts timer")
            let firstPhase = animated!.phase
            let firstPixels = renderProgress(animated!,width:24,height:24)
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.14))
            precondition(animated!.phase != firstPhase,"real run-loop timer advances animation")
            precondition(renderProgress(animated!,width:24,height:24) != firstPixels,"timer changes displayed arc pixels")
            animated!.fraction = 0.5
            animated!.updateAnimation()
            precondition(animated!.timer == nil,"determinate update stops timer")
            animated!.fraction = nil
            animated!.updateAnimation()
            precondition(animated!.timer != nil)
            window.contentView = nil
            precondition(animated!.timer == nil,"window detachment stops timer")
            let stopped = animated!.phase
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.08))
            precondition(animated!.phase == stopped)
            animated = nil
        }
        precondition(released == nil,"timer weak target does not retain detached view")
        print("ProgressView owned PASS")
    }
}
