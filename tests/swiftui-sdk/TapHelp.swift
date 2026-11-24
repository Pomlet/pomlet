import SwiftUI
import AppKit

private final class Owner {}
@MainActor private final class Counter { var calls = 0 }
private struct Child: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView(frame: CGRect(x:0,y:0,width:100,height:100)) }
    func updateNSView(_ view: NSView, context: Context) {}
}
@MainActor private func sendClick(_ window: NSWindow, count: Int) {
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        window.sendEvent(NSEvent.mouseEvent(with:type,location:CGPoint(x:40,y:40),modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:count,pressure:0)!)
    }
    RunLoop.current.run(until:Date(timeIntervalSinceNow:0.02))
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let counter = Counter()
            let title: Substring = "actual SDK tooltip"[...]
            let root = Child().onTapGesture(count:2) { _ = owner; counter.calls += 1 }.help(title)
            let copies = [root,root]
            let host = NSHostingController(rootView:copies[0])
            host.view.frame = CGRect(x:0,y:0,width:100,height:100)
            host.view.layoutSubtreeIfNeeded()
            let window = NSWindow(contentRect:host.view.frame,styleMask:.borderless,backing:.buffered,defer:false)
            window.contentView = host.view
            window.orderBack(nil)
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.1))
            sendClick(window,count:1)
            precondition(counter.calls == 0)
            sendClick(window,count:2)
            if NSClassFromString("NSToolTipWindow") != nil {
                precondition(counter.calls == 1,"SDK opaque API delivers real window events")
                func findTip(_ view:NSView)->String? {
                    if let tip=view.toolTip { return tip }
                    for child in view.subviews { if let tip=findTip(child) { return tip } }
                    return nil
                }
                precondition(findTip(host.view) == "actual SDK tooltip")
            }
            _ = Child().help(Text("text tooltip"))
            _ = Child().help("localized tooltip")
            window.contentView = nil
            window.orderOut(nil)
        }
        precondition(released == nil,"SDK callback captures release after copied and hosted values")
        print("TapHelp SDK PASS")
    }
}
