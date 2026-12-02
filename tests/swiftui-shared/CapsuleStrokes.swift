#if POMLET_SWIFTUI_SDK
import SwiftUI
#else
@testable import SwiftUI
#endif
import AppKit

final class ElementBox { var values: [(Int32, [CGFloat])] = [] }
func elements(_ path: CGPath) -> [(Int32, [CGFloat])] {
    let box = ElementBox()
    path.apply(info: Unmanaged.passUnretained(box).toOpaque()) { info, pointer in
        let box = Unmanaged<ElementBox>.fromOpaque(info!).takeUnretainedValue()
        let e = pointer.pointee
        let n = [1,1,2,3,0][Int(e.type.rawValue)]
        box.values.append((e.type.rawValue, (0..<n).flatMap { [e.points[$0].x, e.points[$0].y] }))
    }
    return box.values
}
func assertPath(_ actual: CGPath, _ expected: CGPath) {
    let a = elements(actual), b = elements(expected)
    precondition(a.count == b.count, "element count \(a.count) != \(b.count)")
    for i in a.indices {
        precondition(a[i].0 == b[i].0 && a[i].1.count == b[i].1.count)
        for j in a[i].1.indices {
            precondition(abs(Double(a[i].1[j]) - Double(b[i].1[j])) < 0.00002 || a[i].1[j] == b[i].1[j], "coordinate \(i),\(j)")
        }
    }
}
struct Polyline: Shape {
    var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    var animatableData: EmptyAnimatableData { get { .init() } set {} }
    func path(in rect: CGRect) -> Path {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 10, y: 10))
        p.addLine(to: CGPoint(x: 40, y: 10))
        p.addLine(to: CGPoint(x: 12, y: 20))
        return Path(p)
    }
}
final class Token {}
struct OwnedBackground: View {
    let token: Token
    var body: EmptyView { EmptyView() }
}
@main struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<Capsule>.size == 1)
        precondition(MemoryLayout<StrokeStyle>.size == 40 && MemoryLayout<StrokeStyle>.stride == 40)
        precondition(MemoryLayout<StrokeShapeView<Capsule, Color, EmptyView>>.size == 80)
        for style in [RoundedCornerStyle.circular, .continuous] {
            for size in [CGSize(width:100,height:40), CGSize(width:40,height:100), CGSize(width:40,height:40), CGSize(width:0,height:40)] {
                let rect = CGRect(origin:CGPoint(x:3,y:5),size:size)
                let shape = Capsule(style:style)
                assertPath(shape.path(in:rect).cgPath, RoundedRectangle(cornerRadius:min(size.width,size.height)/2,style:style).path(in:rect).cgPath)
                for amount in [CGFloat(0),3,-3] {
                    let inset = shape.inset(by:amount)
                    precondition(MemoryLayout.size(ofValue:inset) == 8)
                    let r = rect.insetBy(dx:amount,dy:amount)
                    assertPath(inset.path(in:rect).cgPath, Capsule(style:style).path(in:r).cgPath)
                    assertPath(inset.inset(by:2).path(in:rect).cgPath, Capsule(style:style).path(in:rect.insetBy(dx:amount+2,dy:amount+2)).cgPath)
                    var animated = inset
                    precondition(unsafeBitCast(animated.animatableData,to:CGFloat.self) == amount)
                    animated.animatableData = unsafeBitCast(CGFloat(5),to:type(of:animated.animatableData))
                    assertPath(animated.path(in:rect).cgPath,Capsule(style:style).path(in:rect.insetBy(dx:5,dy:5)).cgPath)
                }
            }
        }
        var animatedStyle = StrokeStyle(lineWidth:3,lineCap:.round,lineJoin:.bevel,miterLimit:7,dash:[2,4],dashPhase:9)
        precondition(animatedStyle.animatableData.first == 3 && animatedStyle.animatableData.second.first == 7 && animatedStyle.animatableData.second.second == 9)
        animatedStyle.animatableData = .init(11,.init(13,15))
        precondition(animatedStyle.lineWidth == 11 && animatedStyle.miterLimit == 13 && animatedStyle.dashPhase == 15 && animatedStyle.dash == [2,4] && animatedStyle.lineCap == .round && animatedStyle.lineJoin == .bevel)
        let shape = Polyline(), rect = CGRect(x:0,y:0,width:60,height:40)
        for cap in [CGLineCap.butt,.round,.square] {
            for join in [CGLineJoin.miter,.round,.bevel] {
                for miter in [CGFloat(1),10] {
                    for dash in [[],[CGFloat(4),3]] {
                        let style = StrokeStyle(lineWidth:4,lineCap:cap,lineJoin:join,miterLimit:miter,dash:dash,dashPhase:2)
                        let path = shape.path(in:rect).cgPath
                        let centerline = dash.isEmpty ? path : path.copy(dashingWithPhase:2,lengths:dash)
                        let outline = centerline.copy(strokingWithWidth:4,lineCap:cap,lineJoin:join,miterLimit:miter)
                        assertPath(shape.stroke(style:style).path(in:rect).cgPath,outline)
                        assertPath(shape.path(in:rect).strokedPath(style).cgPath,outline)
                    }
                }
            }
        }
        weak var weakToken: Token?
        var stored: StrokeShapeView<Capsule,Color,OwnedBackground>?
        do {
            let token = Token()
            weakToken = token
            stored = StrokeShapeView(shape:Capsule(style:.circular),style:Color.blue,strokeStyle:StrokeStyle(lineWidth:4),isAntialiased:false,background:OwnedBackground(token:token))
        }
        precondition(weakToken != nil && stored!.shape.style == .circular && !stored!.isAntialiased)
        var copy = stored!
        stored = nil
        copy.shape = Capsule(style:.continuous)
        copy.strokeStyle = StrokeStyle(lineWidth:9,dash:[1,2])
        copy.isAntialiased = true
        precondition(weakToken != nil && copy.shape.style == .continuous && copy.strokeStyle.dash == [1,2] && copy.isAntialiased)
        copy.background = OwnedBackground(token:Token())
        precondition(weakToken == nil)
        do {
            let host = NSHostingController(rootView:copy)
            let native = host.view
            native.layoutSubtreeIfNeeded()
            host.rootView = copy
            native.layoutSubtreeIfNeeded()
            precondition(host.view === native)
        }
        let border = NSHostingController(rootView:Capsule().inset(by:2).stroke(style:StrokeStyle(lineWidth:4)).fill(Color.red))
        border.view.layoutSubtreeIfNeeded()
        fputs("CAPSULE STROKES PASS\n",stderr)
    }
}
