import SwiftUI
import AppKit

final class Recorder {
    var proposals: [ProposedViewSize] = []
    var ran = false
}
struct Child: NSViewControllerRepresentable {
    let recorder: Recorder
    let responsive: Bool
    func makeNSViewController(context: Context) -> NSViewController { let c = NSViewController(); c.view = NSView(); return c }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController: NSViewController, context: Context) -> CGSize? {
        recorder.proposals.append(proposal)
        return CGSize(width: responsive ? proposal.width ?? 30 : 30, height: responsive ? proposal.height ?? 50 : 50)
    }
}
struct Oracle: Layout {
    let recorder: Recorder
    let label: String
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        if !recorder.ran {
            recorder.ran = true
            for offered in [ProposedViewSize.unspecified, .zero, .infinity, .init(width: 10, height: 20), .init(width: 60, height: 80), .init(width: 100, height: 200), .init(width: 60, height: nil)] {
                recorder.proposals = []
                let size = subviews[0].sizeThatFits(offered)
                print("RESULT",label,"offered",offered,"reported",size,"child",recorder.proposals)
            }
        }
        return CGSize(width: 100, height: 200)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: 100, height: 200))
    }
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        let cases: [(String, CGFloat?, CGFloat?, CGFloat?)] = [
            ("none",nil,nil,nil), ("min",100,nil,nil), ("max",nil,nil,100), ("range",100,nil,150),
            ("ideal",nil,110,nil), ("rangeIdeal",100,120,150), ("expand",0,nil,.infinity),
            ("maxInf",nil,nil,.infinity), ("minInf",.infinity,nil,nil), ("negative",-20,nil,100),
            ("nan",.nan,nil,.nan), ("reverse",150,nil,100)
        ]
        for responsive in [false,true] {
            for (label, minimum, ideal, maximum) in cases {
                let recorder = Recorder()
                let host = NSHostingController(rootView: Oracle(recorder: recorder,label: label + (responsive ? "-responsive" : "-fixed")) {
                    Child(recorder: recorder,responsive: responsive).frame(minHeight: minimum,idealHeight: ideal,maxHeight: maximum)
                })
                host.view.frame = CGRect(x: 0,y: 0,width: 200,height: 100)
                host.view.layoutSubtreeIfNeeded()
            }
        }
    }
}
