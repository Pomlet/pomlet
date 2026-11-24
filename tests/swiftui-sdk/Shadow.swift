import SwiftUI
import AppKit
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        precondition(MemoryLayout<_ShadowEffect>.size == 32)
        precondition(!_ShadowEffect._requiresMainThread && _ShadowEffect._tracksEnvironmentDependencies)
        let colors: [[Float]] = [[0,0,0,128],[128,128,128,128],[95.2621,76.311386,56.999043,128],[103.99713,112.59742,83.9103,128],[47.605865,60.842533,109.72829,128],[41.767536,45.583004,55.76134,89.6]]
        let inputs: [[Double]] = [[0,0,0,1],[1,1,1,1],[1,0,0,1],[0,1,0,1],[0,0,1,1],[0.2,0.4,0.6,0.7]]
        for (rgba,expected) in zip(inputs,colors) {
            let effect = _ShadowEffect(color:Color(.sRGB,red:rgba[0],green:rgba[1],blue:rgba[2],opacity:rgba[3]),radius:-3,offset:CGSize(width:2,height:4))
            var resolved = effect.resolve(in:EnvironmentValues())
            let data = resolved.animatableData
            let values = [data.first.first,data.first.second.first,data.first.second.second.first,data.first.second.second.second]
            for (a,b) in zip(values,expected) { precondition(abs(Double(a)-Double(b)) < 0.00015) }
            resolved.animatableData = data
            let again = resolved.animatableData
            precondition(abs(Double(again.first.first)-Double(data.first.first)) < 0.00015)
            precondition(again.second.first == -3 && again.second.second.first == 2 && again.second.second.second == 4)
            var half = data
            half.scale(by: 0.5)
            resolved.animatableData = half
            let result = resolved.animatableData
            precondition(abs(Double(result.first.second.second.second) - Double(data.first.second.second.second) / 2) < 0.00015)
            precondition(result.second.first == -1.5 && result.second.second.first == 1 && result.second.second.second == 2)
        }
        var value = _ShadowEffect(color:.red,radius:5,offset:.zero)
        let copy=value;value.color = .blue
        precondition(copy.color == .red && value != copy)
        let host=NSHostingController(rootView:Rectangle().fill(Color.red).shadow(radius:2,x:3,y:4))
        let view=host.view
        host.rootView=Rectangle().fill(Color.blue).shadow(radius:3,x:4,y:2)
        precondition(host.view === view)
        fputs("SHADOW SDK ABI ANIMATION COPY HOST PASS\n",stderr)
    }
}
