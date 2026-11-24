import AppKit

@main struct NoIntrinsicMetricProbe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let view = NSView(frame:CGRect(x:0,y:0,width:35,height:19))
        precondition(NSView.noIntrinsicMetric == -1)
        precondition(view.intrinsicContentSize == NSSize(width:-1,height:-1))
        print("APPKIT NO INTRINSIC METRIC SENTINEL AND PLAIN VIEW PASS")
    }
}
