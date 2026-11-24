@testable import SwiftUI
import AppKit

@MainActor private final class Counter {
    var height: CGFloat = 17
    var onAllocatedMeasure: (() -> Void)?
    var calls = 0
    var proposals: [String: Int] = [:]
    func record(_ proposal: ProposedViewSize) {
        calls += 1
        let key = "\(proposal.width.map { String(Double($0)) } ?? "nil"),\(proposal.height.map { String(Double($0)) } ?? "nil")"
        proposals[key, default: 0] += 1
    }
    func reset() { calls = 0; proposals = [:] }
}
private struct MeasuredLeaf: NSViewControllerRepresentable {
    let counter: Counter
    func makeNSViewController(context: Context) -> NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: 20, height: 17))
        return controller
    }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NSViewController, context: Context) -> CGSize? {
        counter.record(proposal)
        let result = CGSize(width: 20, height: counter.height)
        if proposal.width == 100 && proposal.height == 50, let callback = counter.onAllocatedMeasure {
            counter.onAllocatedMeasure = nil
            callback()
        }
        return result
    }
}

@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for alternating in [false, true] {
            for depth in 0...7 {
                let counter = Counter()
                var content = AnyView(MeasuredLeaf(counter: counter))
                for level in 0..<depth {
                    if alternating && level % 2 == 1 { content = AnyView(VStack(spacing: 0) { content }) }
                    else { content = AnyView(HStack(spacing: 0) { content }) }
                }
                let native = nativeControllerContent(content)!
                let mount = HostedControllerMount(native)
                let startup = counter.calls
                counter.reset()
                let measured = mount.measure(ProposedViewSize(width: 100, height: 50))!
                precondition(measured == CGSize(width: 20, height: 17))
                print("MEASUREMENT", alternating ? "alternating" : "horizontal", "depth", depth,
                    "startup", startup, "leaf-calls", counter.calls, "unique-proposals", counter.proposals.count,
                    "max-duplicate", counter.proposals.values.max() ?? 0)
                fflush(stdout)
                precondition(counter.calls <= counter.proposals.count * 3, "owned nested stacks must not multiply identical proposals exponentially")
                precondition(startup <= max(1, depth * depth) * 50, "construction measurement work must stay bounded by nesting")
                mount.dismantle()
            }
        }

        let proposal = ProposedViewSize(width: 100, height: 50)
        let directCounter = Counter()
        let direct = HostedControllerMount(MeasuredLeaf(counter: directCounter))
        NativeMeasurementScope.withPass {
            _ = direct.measure(proposal)
            directCounter.height = 29
            precondition(direct.measure(proposal)?.height == 29)
        }
        precondition(directCounter.calls == 2, "public representable callbacks remain uncached")
        direct.dismantle()

        let counter = Counter()
        let content = HStack(spacing: 0) { MeasuredLeaf(counter: counter) }
        let mount = HostedControllerMount(nativeControllerContent(content)!)
        counter.reset()
        NativeMeasurementScope.withPass {
            precondition(mount.measure(proposal)?.height == 17)
            let once = counter.calls
            precondition(mount.measure(proposal)?.height == 17 && counter.calls == once)
            counter.height = 29
            mount.update(nativeControllerContent(content)!)
            precondition(mount.measure(proposal)?.height == 29 && counter.calls > once)
        }
        counter.height = 41
        precondition(mount.measure(proposal)?.height == 41, "next pass must not keep previous geometry")

        let text = HostedControllerMount(NativeTextContent(text: Text(verbatim: "WiA").font(.system(size: 13))))
        let field = text.controller.view as! NSTextField
        let reference = NSAttributedString(string: "WiA", attributes: [.font: field.font!]).size()
        NativeMeasurementScope.withPass {
            let ideal = text.measure(ProposedViewSize(width: nil, height: nil))!
            precondition(abs(Double(ideal.width - ceil(reference.width))) < 0.1)
            precondition(abs(Double(ideal.height - ceil(reference.height))) < 0.1)
            precondition(text.measure(ProposedViewSize(width: .infinity, height: .infinity)) == ideal)
            precondition(text.measure(ProposedViewSize(width: 0, height: 0)) == .zero)
            let narrow = text.measure(ProposedViewSize(width: 10, height: nil))!
            precondition(narrow.width <= 10 && narrow.height > ideal.height)
        }
        var small: CGSize = .zero
        NativeMeasurementScope.withPass {
            small = text.measure(proposal)!
            text.update(NativeTextContent(text: Text(verbatim: "WiA").font(.system(size: 26))))
            let larger = text.measure(proposal)!
            precondition(larger.height > small.height && larger.width > small.width)
            var environment = EnvironmentValues()
            environment.foregroundColor = .red
            NativeEnvironmentScope.withValue(environment) {
                text.update(NativeTextContent(text: Text(verbatim: "WiA").font(.system(size: 26))))
            }
            let field = text.controller.view as! NSTextField
            precondition(field.textColor == NSColor.red)
        }

        // A callback updating another mounted view invalidates in-flight results.
        counter.height = 17
        counter.onAllocatedMeasure = {
            counter.height = 29
            text.update(NativeTextContent(text: Text(verbatim: "changed").font(.system(size: 13))))
        }
        NativeMeasurementScope.withPass {
            precondition(mount.measure(proposal)?.height == 17)
            precondition(mount.measure(proposal)?.height == 29, "reentrant update must prevent stale cache insertion")
        }
        text.dismantle()
        mount.dismantle()

        weak var released: NSViewController?
        NativeMeasurementScope.withPass {
            var temporary: HostedControllerMount? = HostedControllerMount(NativeTextContent(text: Text(verbatim: "lifetime")))
            released = temporary!.controller
            _ = temporary!.measure(proposal)
            temporary!.dismantle()
            temporary = nil
            precondition(released == nil, "transient measurement cache must not retain controllers")
        }
        print("MEASUREMENT TRAVERSAL COUNTS DIMENSIONS UPDATE NEXT-PASS FONT ENVIRONMENT REENTRY PUBLIC CALLBACK LIFETIME PASS")
    }
}
