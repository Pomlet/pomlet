@testable import SwiftUI
import AppKit
@main struct ScaleProbe {
 @MainActor static func main() {
  func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(Double(a-b))<0.001 }
  NSApplication.shared.setActivationPolicy(.prohibited)
  precondition(MemoryLayout<_ScaleEffect>.size == 32)
  precondition(MemoryLayout<ProjectionTransform>.size == 72)
  let host = NSHostingController(rootView: Color.red.scaleEffect(0.5))
  host.view.frame = CGRect(x:0,y:0,width:200,height:100)
  let wrapper=host.view.subviews[0], surface=wrapper.subviews[0], child=surface.subviews[0]
  print("POS",wrapper.frame,surface.frame,surface.bounds,child.frame,child.bounds)
  precondition(wrapper.frame.size == CGSize(width:200,height:100))
  precondition(near(surface.frame.minX,50) && near(surface.frame.minY,25))
  precondition(near(surface.frame.width,100) && near(surface.frame.height,50))
  host.rootView = Color.blue.scaleEffect(0)
  precondition(surface.isHidden && surface.subviews[0] === child)
  host.rootView = Color.blue.scaleEffect(-1)
  precondition(!surface.isHidden && surface.subviews[0] === child)
  let p0=child.convert(CGPoint(x:0,y:0),to:wrapper)
  let p1=child.convert(CGPoint(x:200,y:100),to:wrapper)
  print("NEG",wrapper.frame,surface.frame,surface.bounds,child.frame,child.bounds,p0,p1)
  precondition(near(p0.x,200) && near(p0.y,100) && near(p1.x,0) && near(p1.y,0))
  host.rootView = Color.blue.scaleEffect(0.5,anchor:.topLeading)
  precondition(surface.subviews[0] === child)
  let top=child.convert(CGPoint(x:0,y:100),to:wrapper)
  print("TOP", surface.frame,top)
  precondition(near(top.x,0) && near(top.y,100))
  print("Native scale layout anchors zero reflection updates: PASS")
 }
}
