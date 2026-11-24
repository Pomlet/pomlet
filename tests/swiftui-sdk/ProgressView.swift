import SwiftUI
import AppKit

@MainActor private final class Capture {
    var fractions: [Double?] = []
    var labels: [(Bool,Bool)] = []
}
private struct CapturingStyle: ProgressViewStyle {
    let capture: Capture
    func makeBody(configuration: Configuration) -> some View {
        capture.fractions.append(configuration.fractionCompleted)
        capture.labels.append((configuration.label != nil, configuration.currentValueLabel != nil))
        return CircularProgressViewStyle(tint:.red).makeBody(configuration:configuration)
    }
}
private final class Owner {}
private struct OwnedLabel: View {
    let owner: Owner
    var body: some View { Text("progress") }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let cases: [(Double?,Double,Double?)] = [(nil,1,nil),(-1,1,nil),(2,1,1),(0.5,2,0.25),(.nan,1,nil),(1,0,1),(0,0,nil),(.infinity,1,1),(0.5,.infinity,0),(1,-1,nil)]
        for (value,total,expected) in cases {
            let capture = Capture()
            let host = NSHostingController(rootView:ProgressView(value:value,total:total).progressViewStyle(CapturingStyle(capture:capture)))
            host.view.layoutSubtreeIfNeeded()
            precondition(capture.fractions.last! == expected)
            precondition(capture.labels.last!.0 == false && capture.labels.last!.1 == false)
        }
        let capture = Capture()
        let indeterminate = NSHostingController(rootView:ProgressView().progressViewStyle(CapturingStyle(capture:capture)))
        indeterminate.view.layoutSubtreeIfNeeded()
        precondition(capture.fractions.count > 0 && capture.fractions.last! == nil)
        weak var released: Owner?
        autoreleasepool {
            let owner = Owner()
            released = owner
            let labeled = ProgressView(value:0.5,label:{OwnedLabel(owner:owner)},currentValueLabel:{OwnedLabel(owner:owner)})
            let copies = [labeled,labeled]
            let host = NSHostingController(rootView:copies[0].progressViewStyle(CapturingStyle(capture:capture)))
            host.view.layoutSubtreeIfNeeded()
            precondition(capture.labels.last!.0 && capture.labels.last!.1)
            let spinner = NSHostingController(rootView:ProgressView(label:{OwnedLabel(owner:owner)}).progressViewStyle(CircularProgressViewStyle(tint:.blue)))
            spinner.view.layoutSubtreeIfNeeded()
            _ = ProgressView("Loading")
            _ = ProgressView("Loading",value:Float(0.25),total:Float(1))
            precondition(released === owner)
        }
        precondition(released == nil,"progress labels release after copied and hosted values")
        print("ProgressView SDK PASS")
    }
}
