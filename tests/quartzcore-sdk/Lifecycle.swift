import Foundation
import QuartzCore

final class Delegate: NSObject, CALayerDelegate {
    var calls = 0
    var draws = 0

    var supply = false
    var reenter = false

    var stages: [Bool] = []

    func display(_ layer: CALayer) {
        calls += 1
        stages.append(layer.needsDisplay())

        if supply {
            layer.contents = NSObject()
        }
        if reenter && calls == 1 {
            layer.setNeedsDisplay()
            layer.displayIfNeeded()
        }
    }

    func draw(_ layer: CALayer, in context: CGContext) {
        draws += 1
    }
}

final class SpyLayer: CALayer {
    var calls = 0

    override func display() {
        calls += 1
        super.display()
    }
}

@main struct Main {
    static func main() {
        let layer = SpyLayer()
        let delegate = Delegate()
        layer.delegate = delegate

        precondition(!layer.needsDisplay())
        layer.displayIfNeeded()
        precondition(layer.calls == 0 && delegate.calls == 0)

        layer.setNeedsDisplay()
        layer.displayIfNeeded()
        guard layer.calls == 1 && delegate.calls == 1 else {
            fputs("CALAYER LIFECYCLE BASELINE FAIL dirty dispatch calls=\(layer.calls) delegate=\(delegate.calls)\n", stderr)
            exit(21)
        }
        precondition(!layer.isOpaque, "native default opaque=false getter")
        precondition(delegate.stages == [true] && delegate.draws == 0 && layer.needsDisplay(),
                     "dirty dispatch honors dynamic display and delegate priority")

        layer.displayIfNeeded()
        precondition(delegate.calls == 2 && layer.needsDisplay(), "unsupplied contents stay dirty")
        layer.contents = nil
        precondition(!layer.needsDisplay(), "nil contents clears dirty")
        layer.displayIfNeeded()
        precondition(delegate.calls == 2)

        delegate.supply = true
        layer.setNeedsDisplay()
        layer.displayIfNeeded()
        precondition(delegate.calls == 3 && !layer.needsDisplay())
        layer.displayIfNeeded()
        precondition(delegate.calls == 3)

        layer.display()
        precondition(delegate.calls == 4 && delegate.stages.last == false,
                     "direct display occurs even while clean")

        let nested = SpyLayer()
        let nestedDelegate = Delegate()
        nested.delegate = nestedDelegate
        nestedDelegate.supply = true
        nestedDelegate.reenter = true
        nested.setNeedsDisplay()
        nested.displayIfNeeded()
        precondition(nested.calls == 2 && nestedDelegate.calls == 2 &&
                     nestedDelegate.stages == [true, true] && !nested.needsDisplay(),
                     "nested dirty dispatch follows native ordering")

        weak var released: NSObject?
        autoreleasepool {
            let token = NSObject()
            released = token
            layer.contents = token
        }
        precondition(released != nil, "contents retains object")

        layer.setNeedsDisplay()
        layer.contents = nil
        precondition(released == nil && !layer.needsDisplay(),
                     "contents releases object and clears dirty")
        layer.delegate = nil
        nested.delegate = nil

        fputs("CALAYER LIFECYCLE DEFAULT, DIRTY DISPATCH, DELEGATE PRIORITY, NIL/SUPPLIED CONTENTS, DYNAMIC/NESTED DISPLAY AND RETENTION PASS\n", stderr)
    }
}
