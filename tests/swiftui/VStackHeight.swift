@testable import SwiftUI
import AppKit

private final class Owner {
 var made=0
 var dismantled=0
 var colors:[Color?]=[]
 var proposals:[Int:ProposedViewSize]=[:]
 var views:[Int:NSView]=[:]
}
@MainActor private final class Paint:NSView {
 override func draw(_ rect:NSRect) {NSColor.red.setFill();NSBezierPath(rect:bounds).fill()}
}
private struct Child:NSViewControllerRepresentable {
 let owner:Owner
 let id:Int
 let fixed:CGFloat?
 var cap:CGFloat?=nil
 var width:CGFloat=10
 func makeCoordinator()->Owner { owner }
 func makeNSViewController(context:Context)->NSViewController {
  owner.made += 1
  let controller=NSViewController();controller.view=Paint(frame:.zero);owner.views[id]=controller.view
  return controller
 }
 func updateNSViewController(_ controller:NSViewController,context:Context) {owner.colors.append(context.environment.foregroundColor)}
 func sizeThatFits(_ proposal:ProposedViewSize,nsViewController:NSViewController,context:Context)->CGSize? {
  owner.proposals[id]=proposal
  return CGSize(width:width,height:fixed ?? min(cap ?? .infinity,proposal.height ?? 30))
 }
 static func dismantleNSViewController(_ controller:NSViewController,coordinator:Owner) {coordinator.dismantled += 1}
}
@MainActor private func content(_ name:String,_ owner:Owner)->AnyView {
 switch name {
 case "fixed-flex-fixed":return AnyView(VStack(spacing:8,content:{TupleView((Child(owner:owner,id:0,fixed:17),Child(owner:owner,id:1,fixed:nil),Child(owner:owner,id:2,fixed:17)))}))
 case "equal-flex":return AnyView(VStack(spacing:8,content:{TupleView((Child(owner:owner,id:0,fixed:nil),Child(owner:owner,id:1,fixed:nil)))}))
 case "capped-flex":return AnyView(VStack(spacing:8,content:{TupleView((Child(owner:owner,id:0,fixed:nil),Child(owner:owner,id:1,fixed:nil,cap:50)))}))
 default:return AnyView(VStack(spacing:8,content:{TupleView((Child(owner:owner,id:0,fixed:120),Child(owner:owner,id:1,fixed:90)))}))
 }
}
@main private struct Main {
 @MainActor static func main() {
  _=NSApplication.shared
  let heights:[CGFloat?]=[nil,0,80,200,.infinity]
  let cases:[(String,[CGFloat])]=[("fixed-flex-fixed",[80,50,80,200,.infinity]),("equal-flex",[68,8,80,200,.infinity]),("capped-flex",[68,8,80,200,.infinity]),("overflow-fixed",[218,218,218,218,218])]
  for (name,expected) in cases {
   let owner=Owner();let mount=HostedControllerMount(nativeControllerContent(content(name,owner))!)
   for i in heights.indices {
    let actual=mount.measure(ProposedViewSize(width:100,height:heights[i]))
    guard actual==CGSize(width:10,height:expected[i]) else {fputs("VSTACK HEIGHT FAIL \(name) offer=\(String(describing:heights[i])) actual=\(String(describing:actual)) expected10x\(expected[i])\n",stderr);exit(21)}
   }
   mount.controller.view.frame=CGRect(x:0,y:0,width:100,height:200)
   switch name {
   case "fixed-flex-fixed":precondition(owner.views[1]!.frame.height==150 && owner.views[0]!.frame.height==17 && owner.views[2]!.frame.height==17)
   case "equal-flex":precondition(owner.views[0]!.frame.height==96 && owner.views[1]!.frame.height==96)
   case "capped-flex":precondition(owner.views[0]!.frame.height==142 && owner.views[1]!.frame.height==50)
   default:precondition(owner.views[0]!.frame.height==120 && owner.views[1]!.frame.height==90 && mount.controller.view.frame.height==200)
   }
   precondition(owner.proposals.values.allSatisfy{$0.width==100},"consistent offered width")
   mount.dismantle();precondition(owner.made==owner.dismantled)
  }
  weak var released:Owner?
  autoreleasepool {
   let owner=Owner();released=owner
   var environment=EnvironmentValues();environment.foregroundColor = .red
   let mount=NativeEnvironmentScope.withValue(environment){HostedControllerMount(nativeControllerContent(content("fixed-flex-fixed",owner))!)}
   let root=mount.controller.view
   root.frame=CGRect(x:0,y:0,width:100,height:200)
   let middle=owner.views[1]!
   root.frame.size=CGSize(width:120,height:80)
   precondition(middle.frame.height==30 && root.frame.height==80)
   precondition(owner.views[1]===middle && owner.made==3 && owner.dismantled==0 && owner.colors.last! == .red)
   environment.foregroundColor = .blue
   NativeEnvironmentScope.withValue(environment){mount.update(nativeControllerContent(content("fixed-flex-fixed",owner))!)}
   precondition(owner.views[1]===middle && middle.frame.height==30 && owner.made==3 && owner.colors.last! == .blue)
   mount.dismantle();owner.views.removeAll()
   precondition(root.subviews.isEmpty && owner.dismantled==3)
  }
  precondition(released==nil,"VStack captures/coordinator release")
  let natural=Owner()
  let lazy=LazyVStack(spacing:8,content:{TupleView((Child(owner:natural,id:0,fixed:17),Child(owner:natural,id:1,fixed:nil),Child(owner:natural,id:2,fixed:17)))})
  let mount=HostedControllerMount(nativeControllerContent(lazy)!)
  precondition(mount.measure(ProposedViewSize(width:100,height:200))==CGSize(width:10,height:80),"lazy stack preserves ideal row heights")
  mount.dismantle()
  let real=VStack(spacing:8,content:{TupleView((Color.red.frame(width:55,height:17),ScrollView(.vertical,showsIndicators:false){Color.red.frame(width:33,height:626)},Color.red.frame(width:55,height:17)))})
  let realMount=HostedControllerMount(nativeControllerContent(real)!)
  for (h,result) in [(CGFloat?(nil),CGFloat(676)),(CGFloat?(0),50),(CGFloat?(80),80),(CGFloat?(200),200),(CGFloat?(.infinity),.infinity)] {precondition(realMount.measure(ProposedViewSize(width:300,height:h))==CGSize(width:55,height:result))}
  realMount.controller.view.frame=CGRect(x:0,y:0,width:300,height:200)
  let scroll=realMount.controller.view.subviews[1] as! NSScrollView
  precondition(scroll.frame.height==150 && scroll.documentView!.frame.height==626,"native finite viewport retains scrollable content")
  realMount.controller.view.frame.size=CGSize(width:300,height:80)
  precondition(scroll.frame.height==30 && scroll.documentView!.frame.height==626 && realMount.controller.view.frame.height==80)
  realMount.dismantle()
  for (name,alignment,narrowX) in [("leading",HorizontalAlignment.leading,CGFloat(-50)),("center",.center,45),("trailing",.trailing,140)] {
   let owner=Owner()
   let host=NSHostingController(rootView:VStack(alignment:alignment,spacing:0,content:{TupleView((Child(owner:owner,id:0,fixed:30,width:200),Child(owner:owner,id:1,fixed:30)))}).frame(width:100,height:80))
   let root=host.view;root.frame=CGRect(x:0,y:0,width:100,height:80)
   func rect(_ id:Int)->CGRect {let child=owner.views[id]!;var frame=child.convert(child.bounds,to:root);if !root.isFlipped {frame.origin.y=root.bounds.maxY-frame.maxY};return frame}
   precondition(rect(0)==CGRect(x:-50,y:10,width:200,height:30),"native fixed-width overflow")
   precondition(rect(1)==CGRect(x:narrowX,y:40,width:10,height:30),"native alignment in measured stack envelope")
   let bitmap=CGContext(data:nil,width:100,height:80,bitsPerComponent:8,bytesPerRow:400,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
   root.displayIgnoringOpacity(root.bounds,in:NSGraphicsContext(cgContext:bitmap,flipped:false))
   let bytes=bitmap.data!.assumingMemoryBound(to:UInt8.self)
   let red=stride(from:0,to:32000,by:4).filter {bytes[$0]>200 && bytes[$0+2]<50}.count
   precondition(red==(name=="center" ? 3300:3000),"native visible overflow pixels")
  }
  fputs("VSTACK HEIGHT25 NATIVE CASES, FINITE SCROLL VIEWPORT, FIXED OVERFLOW, EQUAL/CAPPED FLEX, RESIZE ENVIRONMENT IDENTITY ARC AND LAZY POLICY PASS\n",stderr)
 }
}
