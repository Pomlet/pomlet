import AppKit

final class Parent: NSView {
    var parentFlip = false
    override var isFlipped: Bool { parentFlip }
    override func draw(_ dirtyRect: NSRect) { NSColor.white.setFill(); bounds.fill() }
}
final class Field: NSTextField {
    override func draw(_ dirtyRect: NSRect) {
        let context = NSGraphicsContext.current!
        fputs("FIELD DRAW viewFlip \(isFlipped) contextFlip \(context.isFlipped) ctm \(context.cgContext.ctm) rect \(dirtyRect)\n", stderr)
        precondition(context.isFlipped == isFlipped)
        super.draw(dirtyRect)
    }
}
func pixels(_ view: NSView, _ width: Int, _ height: Int, _ contextFlip: Bool = false) -> Int {
    let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    fputs("CAPTURE viewFlip \(view.isFlipped) requestedContextFlip \(contextFlip)\n", stderr)
    cg.translateBy(x: 3, y: 5)
    cg.scaleBy(x: 1.1, y: 1.1)
    let before = cg.ctm
    let previous = NSGraphicsContext.current
    let supplied = NSGraphicsContext(cgContext: cg, flipped: contextFlip)
    let screen = supplied.isDrawingToScreen
    view.displayIgnoringOpacity(view.bounds, in: supplied)
    precondition(NSGraphicsContext.current === previous)
    precondition(supplied.isFlipped == contextFlip && supplied.isDrawingToScreen == screen)
    let after = cg.ctm
    let differences = zip([before.a,before.b,before.c,before.d,before.tx,before.ty], [after.a,after.b,after.c,after.d,after.tx,after.ty]).map { abs(Double($0)-Double($1)) }
    fputs("CALLER CTM before \(before) after \(after)\n", stderr)
    if CommandLine.arguments.contains("--require-state") { precondition(differences.allSatisfy { $0 < 1e-9 }) }
    let p = cg.data!.assumingMemoryBound(to: UInt8.self)
    return stride(from: 0, to: width*height*4, by: 4).filter { p[$0]<100 && p[$0+1]<100 && p[$0+2]<100 && p[$0+3]>200 }.count
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        for flip in [false, true] {
            let parent = Parent(frame: CGRect(x: 0, y: 0, width: 120, height: 80))
            parent.parentFlip = flip
            parent.bounds.origin = CGPoint(x: 5, y: 7)
            let field = Field(frame: CGRect(x: 20, y: 20, width: 50, height: 20))
            field.bounds.origin = CGPoint(x: 2, y: 3)
            field.stringValue = "fixture"
            field.font = .systemFont(ofSize: 13)
            field.textColor = .black
            field.isBordered = false; field.drawsBackground = false; field.isEditable = false
            parent.addSubview(field)
            let sibling = NSView(frame: CGRect(x: 20, y: 20, width: 50, height: 20))
            parent.addSubview(sibling)
            fputs("CONVERT flip \(flip) fieldOrigin \(field.convert(CGPoint.zero, to: parent)) fieldBounds \(field.convert(field.bounds, to: parent)) siblingOrigin \(sibling.convert(CGPoint.zero, to: parent))\n", stderr)
            let window = NSWindow(contentRect: parent.bounds, styleMask: [.titled], backing: .buffered, defer: false)
            window.contentView = parent
            fputs("WINDOW flip \(flip) fieldVisible \(field.visibleRect) siblingVisible \(sibling.visibleRect)\n", stderr)
            let direct = pixels(field, 50, 20)
            let directTrue = pixels(field, 50, 20, true)
            let whole = pixels(parent, 120, 80)
            let wholeTrue = pixels(parent, 120, 80, true)
            fputs("PIXELS flip \(flip) direct \(direct) directTrue \(directTrue) whole \(whole) wholeTrue \(wholeTrue)\n", stderr)
            precondition(direct > 0 && directTrue > 0 && whole > 0 && wholeTrue > 0)
            withExtendedLifetime((parent, field, sibling, window)) {}
        }
        fputs("MIXED TEXT FLIP PASS\n", stderr)
    }
}
