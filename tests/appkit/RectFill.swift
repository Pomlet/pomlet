import AppKit
import CoreGraphics

private let sRGB=CGColorSpace(name:CGColorSpace.sRGB)!
private func color(_ red:CGFloat,_ green:CGFloat,_ blue:CGFloat,_ alpha:CGFloat)->CGColor {
    CGColor(colorSpace:sRGB,components:[red,green,blue,alpha])!
}
@main private struct Main {
    @MainActor static func main() {
        let c=CGContext(data:nil,width:16,height:16,bitsPerComponent:8,bytesPerRow:0,space:sRGB,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        NSGraphicsContext.current=NSGraphicsContext(cgContext:c,flipped:false)
        func pixel(_ x:Int,_ y:Int)->[UInt8] {
            let bytes=c.data!.assumingMemoryBound(to:UInt8.self)
            return (0..<4).map{bytes[(15-y)*c.bytesPerRow+x*4+$0]}
        }
        func bounds()->[Int] {
            var xs:[Int]=[],ys:[Int]=[]
            for y in 0..<16 {for x in 0..<16 {if pixel(x,y)[3]>0 {xs.append(x);ys.append(y)}}}
            precondition(!xs.isEmpty)
            return [xs.min()!,xs.max()!,ys.min()!,ys.max()!]
        }
        func clear() {c.clear(CGRect(x:0,y:0,width:16,height:16));c.setFillColor(color(1,0,0,1))}
        clear();CGRect(x:2,y:3,width:7,height:5).fill()
        precondition(bounds()==[2,8,3,7] && pixel(4,4)==[255,0,0,255])
        clear();c.saveGState();c.translateBy(x:3,y:2)
        CGRect(x:2,y:3,width:7,height:5).fill(using:.copy);c.restoreGState()
        precondition(bounds()==[5,11,5,9])
        clear();CGRect(x:-2,y:3,width:7,height:5).fill(using:.sourceOver)
        precondition(bounds()==[0,4,3,7])
        clear();CGRect(x:9,y:9,width:-4,height:-3).fill(using:.copy)
        precondition((0..<16).allSatisfy { y in (0..<16).allSatisfy { pixel($0,y)==[0,0,0,0] } })
        clear();c.setFillColor(color(1,0,0,0.5));CGRect(x:2,y:2,width:6,height:6).fill(using:.copy)
        precondition(pixel(3,3)==[128,0,0,128])
        c.setFillColor(color(0,0,1,0.5));CGRect(x:2,y:2,width:6,height:6).fill(using:.sourceOver)
        let mixed=pixel(3,3)
        precondition(abs(Int(mixed[0])-64)<=1 && mixed[1]==0 && abs(Int(mixed[2])-128)<=1 && abs(Int(mixed[3])-192)<=1)
        CGRect(x:3,y:3,width:2,height:2).fill(using:.clear)
        precondition(pixel(3,3)==[0,0,0,0] && pixel(2,2)==mixed)
        c.setFillColor(color(0,1,0,1));c.fill(CGRect(x:3,y:3,width:1,height:1))
        precondition(pixel(3,3)==[0,255,0,255])
        fputs("CGRECT FILL SDK ABI BOUNDS CTM SIGNED ALPHA COPY OVER CLEAR STATE PASS\n",stderr)
    }
}
