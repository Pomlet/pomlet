import AppKit
import SwiftUI
@main private struct Probe {
 @MainActor static func main() {
  _ = NSApplication.shared
  let effect = _ScaleEffect(scale: CGSize(width:2,height:0.5),anchor:.topLeading)
  precondition(MemoryLayout<_ScaleEffect>.size == 32)
  let matrix = effect.effectValue(size: CGSize(width:100,height:80))
  precondition(matrix.m11 == 2 && matrix.m22 == 0.5 && matrix.m31 == 0 && matrix.m32 == 0)
  var animated=effect
  animated.animatableData = .init(.init(0.5,0.25),.init(0.5,0.5))
  precondition(animated.scale == CGSize(width:0.5,height:0.25))
  let host=NSHostingController(rootView:Color.blue.scaleEffect(0.5))
  host.view.frame=CGRect(x:0,y:0,width:200,height:100)
  let wrapper=host.view.subviews[0], surface=wrapper.subviews[0], child=surface.subviews[0]
  precondition(wrapper.frame.size == CGSize(width:200,height:100))
  precondition(surface.frame == CGRect(x:50,y:25,width:100,height:50))
  host.rootView=Color.red.scaleEffect(0)
  precondition(surface.isHidden && surface.subviews[0] === child)
  host.rootView=Color.red.scaleEffect(-1)
  precondition(!surface.isHidden && surface.subviews[0] === child)
  let point=child.convert(CGPoint.zero,to:wrapper)
  precondition(abs(Double(point.x-200))<0.001 && abs(Double(point.y-100))<0.001)
  print("Apple SDK scale constructor, effect matrix, animation ABI and native updates: PASS")
 }
}
