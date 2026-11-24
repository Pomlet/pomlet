import SwiftUI
import AppKit

private final class Token: @unchecked Sendable {}
private struct HeldShape: InsettableShape {
    let token: Token
    typealias AnimatableData = EmptyAnimatableData
    var body: _ShapeView<Self,ForegroundStyle> { _ShapeView(shape:self,style:ForegroundStyle()) }
    func path(in rect:CGRect) -> Path { Path(rect) }
    func inset(by amount:CGFloat) -> Self { self }
}
private struct PlainShape: Shape {
    typealias AnimatableData = EmptyAnimatableData
    var body: _ShapeView<Self,ForegroundStyle> { _ShapeView(shape:self,style:ForegroundStyle()) }
    func path(in rect:CGRect) -> Path { Path(rect) }
}
private final class Elements { var values:[(Int32,[Double])]=[] }
private func elements(_ path:CGPath) -> [(Int32,[Double])] {
    let box=Elements()
    path.apply(info:Unmanaged.passUnretained(box).toOpaque()) { info,p in
        let e=p.pointee,n=[1,1,2,3,0][Int(e.type.rawValue)]
        Unmanaged<Elements>.fromOpaque(info!).takeUnretainedValue().values.append((e.type.rawValue,(0..<n).flatMap{[Double(e.points[$0].x),Double(e.points[$0].y)]}))
    }
    return box.values
}
private func compare(_ lhs:CGPath,_ rhs:CGPath) {
    let a=elements(lhs),b=elements(rhs)
    precondition(a.count==b.count)
    for i in a.indices {
        precondition(a[i].0==b[i].0 && a[i].1.count==b[i].1.count)
        for j in a[i].1.indices { precondition(a[i].1[j]==b[i].1[j] || abs(a[i].1[j]-b[i].1[j])<0.00003) }
    }
}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_InsettableBackgroundShapeModifier<Color,RoundedRectangle>>.size==27 && MemoryLayout<_InsettableBackgroundShapeModifier<Color,RoundedRectangle>>.stride==32)
        precondition(MemoryLayout<_InsettableBackgroundShapeModifier<BackgroundStyle,RoundedRectangle>>.size==19 && MemoryLayout<BackgroundStyle>.size==0)
        var modifier=_InsettableBackgroundShapeModifier(style:Color.red,shape:RoundedRectangle(cornerRadius:8,style:.circular),fillStyle:FillStyle(eoFill:true,antialiased:false))
        let copy=modifier
        modifier.style = .blue
        modifier.shape.cornerSize=CGSize(width:3,height:5)
        precondition(copy.style==Color.red && copy.shape.cornerSize==CGSize(width:8,height:8) && copy.fillStyle.isEOFilled && !copy.fillStyle.isAntialiased)
        let rect=CGRect(x:3,y:5,width:100,height:60)
        for style in [RoundedCornerStyle.circular,.continuous] {
            let shape=RoundedRectangle(cornerSize:CGSize(width:10,height:20),style:style)
            for amount in [CGFloat(0),3,-3,10,15,20,40] {
                let inset=shape.inset(by:amount)
                precondition(MemoryLayout.size(ofValue:inset)==32)
                let bounds = amount > 30 ? CGRect.null : rect.insetBy(dx:amount,dy:amount)
                let expected = amount>=10 ? Path(bounds) : RoundedRectangle(cornerSize:CGSize(width:10-amount,height:20-amount),style:style).path(in:bounds)
                compare(inset.path(in:rect).cgPath,expected.cgPath)
                compare(inset.inset(by:2).path(in:rect).cgPath,shape.inset(by:amount+2).path(in:rect).cgPath)
            }
        }
        var inset=RoundedRectangle(cornerSize:CGSize(width:10,height:20),style:.circular).inset(by:3)
        typealias Data=AnimatablePair<RoundedRectangle.AnimatableData,CGFloat>
        let data=unsafeBitCast(inset.animatableData,to:Data.self)
        precondition(data.first.first==10 && data.first.second==20 && data.second==3)
        let changed=Data(.init(7,11),2)
        inset.animatableData=unsafeBitCast(changed,to:type(of:inset.animatableData))
        compare(inset.path(in:rect).cgPath,RoundedRectangle(cornerSize:CGSize(width:7,height:11),style:.circular).inset(by:2).path(in:rect).cgPath)
        weak var weakToken:Token?
        var held:_InsettableBackgroundShapeModifier<Color,HeldShape>?
        do { let token=Token();weakToken=token;held = .init(style:.red,shape:HeldShape(token:token),fillStyle:FillStyle()) }
        precondition(weakToken != nil)
        var heldCopy=held!
        held=nil
        precondition(weakToken != nil)
        heldCopy.shape=HeldShape(token:Token())
        precondition(weakToken == nil)
        let host=NSHostingController(rootView:Color.clear.background(Color.red,in:RoundedRectangle(cornerRadius:8)))
        let native=host.view
        native.layoutSubtreeIfNeeded()
        host.rootView=Color.clear.background(Color.blue,in:RoundedRectangle(cornerRadius:4))
        native.layoutSubtreeIfNeeded()
        precondition(host.view===native)
        let defaultHost=NSHostingController(rootView:Color.clear.background(in:Capsule()))
        defaultHost.view.layoutSubtreeIfNeeded()
        let plain=NSHostingController(rootView:Color.clear.background(Color.red,in:PlainShape()))
        plain.view.layoutSubtreeIfNeeded()
        let plainDefault=NSHostingController(rootView:Color.clear.background(in:PlainShape()))
        plainDefault.view.layoutSubtreeIfNeeded()
        fputs("BACKGROUND SHAPE SDK PASS\n",stderr);fflush(stderr)
    }
}
