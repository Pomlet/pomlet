import Foundation
import QuartzCore

final class Recorder: NSObject, CALayerDelegate {
    var stages: [String] = []
    var images: [CGImage] = []
    var transforms: [CGAffineTransform] = []
    var clips: [CGRect] = []
    var alphas: [CGImageAlphaInfo] = []
    var widths: [Int] = []
    var heights: [Int] = []

    var configure = false
    var skipPainting = false

    func layerWillDraw(_ layer: CALayer) {
        stages.append("will")
        if configure {
            layer.isOpaque = true
            layer.contentsScale = 2
        }
    }

    func draw(_ layer: CALayer, in context: CGContext) {
        stages.append("delegate")
        capture(layer, context)
    }

    func capture(_ layer: CALayer, _ context: CGContext) {
        precondition(layer.needsDisplay(), "drawing callback observes dirty state")
        widths.append(context.width)
        heights.append(context.height)
        alphas.append(context.alphaInfo)
        transforms.append(context.ctm)
        if !skipPainting {
            clips.append(context.boundingBoxOfClipPath)
            context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 0.5))
            context.fill(layer.bounds)
        }
        images.append(context.makeImage()!)
    }
}

final class DrawnLayer: CALayer {
    var recorder: Recorder?

    override func draw(in context: CGContext) {
        recorder!.stages.append("subclass")
        recorder!.capture(self, context)
    }
}

final class SuppliedDelegate: NSObject, CALayerDelegate {
    var displays = 0
    var draws = 0
    var wills = 0

    func display(_ layer: CALayer) {
        displays += 1
        layer.contents = NSObject()
    }

    func layerWillDraw(_ layer: CALayer) { wills += 1 }
    func draw(_ layer: CALayer, in context: CGContext) { draws += 1 }
}

@main struct Main {
    static func main() {
        for (bounds, scale, opaque) in [
            (CGRect(x: 10, y: 20, width: 2, height: 3), CGFloat(1), false),
            (CGRect(x: 10, y: 20, width: 2, height: 3), 2, false),
            (CGRect(x: 10, y: 20, width: 3.2, height: 2.4), 1.5, false),
            (CGRect(x: 10, y: 20, width: 2, height: 3), 2, true)
        ] {
            let layer = CALayer()
            let recorder = Recorder()
            layer.delegate = recorder
            layer.bounds = bounds
            layer.contentsScale = scale
            layer.isOpaque = opaque
            layer.setNeedsDisplay()
            layer.displayIfNeeded()
            guard recorder.images.count == 1 else {
                fputs("CALAYER BITMAP BASELINE FAIL draw callbacks=\(recorder.images.count)\n", stderr)
                exit(21)
            }
            precondition(recorder.stages == ["will", "delegate"] && !layer.needsDisplay() && layer.contents != nil)
            let width = Int(ceil(bounds.width * scale))
            let height = Int(ceil(bounds.height * scale))
            precondition(recorder.widths == [width] && recorder.heights == [height])
            precondition(recorder.alphas == [opaque ? .noneSkipFirst : .premultipliedFirst])
            precondition(recorder.transforms == [CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                                                 tx: -bounds.minX * scale, ty: -bounds.minY * scale)])
            let clip = recorder.clips[0]
            precondition(abs(clip.minX - bounds.minX) < 0.000001 && abs(clip.minY - bounds.minY) < 0.000001)
            precondition(abs(clip.width - CGFloat(width) / scale) < 0.000001 &&
                         abs(clip.height - CGFloat(height) / scale) < 0.000001, "rounded pixel clip")
            let captured = recorder.images[0]
            precondition(captured.width == width && captured.height == height)
            let bitmap = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                   bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            bitmap.draw(captured, in: CGRect(x: 0, y: 0, width: width, height: height))
            let pixels = bitmap.data!.assumingMemoryBound(to: UInt8.self)
            precondition(stride(from: 0, to: width * height * 4, by: 4).contains { pixels[$0] > 0 }, "red pixels survive callback context")
            if bounds.width == 2 {
                precondition(pixels[3] == (opaque ? 255 : 128), "native opacity alpha")
            }
#if POMLET_CALAYER_OWNED_CONTENTS
            // The owned provider stores a public CGImage; native Core Animation may use private contents objects.
            let supplied = layer.contents as! CGImage
            precondition(supplied.width == width && supplied.height == height)
            layer.contents = nil
            bitmap.clear(CGRect(x: 0, y: 0, width: width, height: height))
            bitmap.draw(supplied, in: CGRect(x: 0, y: 0, width: width, height: height))
            precondition(stride(from: 0, to: width * height * 4, by: 4).contains { pixels[$0] > 0 }, "contents image survives context and layer release")
#endif
            layer.bounds = .zero
            layer.setNeedsDisplay()
            layer.displayIfNeeded()
            precondition(recorder.images.count == 1 && layer.contents == nil && !layer.needsDisplay(), "zero bounds skip drawing and clear contents")
            layer.delegate = nil
        }

        let subclass = DrawnLayer()
        let recorder = Recorder()
        subclass.recorder = recorder
        subclass.delegate = recorder
        subclass.bounds = CGRect(x: 0, y: 0, width: 2, height: 3)
        recorder.configure = true
        subclass.setNeedsDisplay()
        subclass.displayIfNeeded()
        precondition(recorder.stages == ["will", "subclass"] && recorder.widths == [4] &&
                     recorder.heights == [6] && recorder.alphas == [.noneSkipFirst],
                     "layerWillDraw configures bitmap before dynamic subclass draw")

        let supplied = DrawnLayer()
        let delegate = SuppliedDelegate()
        supplied.recorder = Recorder()
        supplied.delegate = delegate
        supplied.bounds = CGRect(x: 0, y: 0, width: 2, height: 3)
        supplied.setNeedsDisplay()
        supplied.displayIfNeeded()
        precondition(delegate.displays == 1 && delegate.draws == 0 && delegate.wills == 0 &&
                     supplied.recorder!.images.isEmpty && !supplied.needsDisplay(), "displayLayer bypasses all bitmap drawing")
        supplied.delegate = nil
        subclass.delegate = nil
#if POMLET_CALAYER_OWNED_CONTENTS
        let tiny = CALayer()
        let tinyRecorder = Recorder()
        tinyRecorder.skipPainting = true
        tiny.delegate = tinyRecorder
        tiny.bounds = CGRect(x: 0, y: 0, width: 1e-200, height: 1e-200)
        tiny.contentsScale = 1e-200
        tiny.setNeedsDisplay()
        tiny.displayIfNeeded()
        precondition(tinyRecorder.widths == [1] && tinyRecorder.heights == [1] &&
                     tiny.contents != nil && !tiny.needsDisplay(), "local minimum-pixel policy handles positive extent underflow")
        tiny.delegate = nil
#endif
        fputs("CALAYER BITMAP DELEGATE/SUBCLASS PRIORITY, WILLDRAW CONFIG, SCALE/ORIGIN/CLIP, FRACTIONAL DIMENSIONS, ALPHA/PIXELS, ZERO AND IMAGE LIFETIME PASS\n", stderr)
    }
}
