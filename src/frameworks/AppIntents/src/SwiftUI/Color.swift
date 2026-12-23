// SwiftUI compatibility runtime: Color.
import AppKit

@frozen public struct Color: Hashable {
    public final class Storage: NSCopying {
        let colorSpace: RGBColorSpace
        let red: Double
        let green: Double
        let blue: Double
        let opacity: Double
        let nativeColor: NSColor?
        init(_ colorSpace: RGBColorSpace, red: Double, green: Double, blue: Double, opacity: Double, nativeColor: NSColor? = nil) {
            self.colorSpace = colorSpace
            self.red = red
            self.green = green
            self.blue = blue
            self.opacity = opacity
            self.nativeColor = nativeColor
        }
        @objc public func copy() -> Any { self }
        public func copy(with zone: NSZone? = nil) -> Any { self }
        var renderColor: NSColor {
            if let nativeColor { return nativeColor }
            func encoded(_ value: Double) -> Double {
                if colorSpace != .sRGBLinear { return value }
                return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1.0 / 2.4) - 0.055
            }
            return NSColor(srgbRed: encoded(red), green: encoded(green), blue: encoded(blue), alpha: opacity)
        }
    }
    public var storage: Storage
    public enum RGBColorSpace: UInt8 {
        case sRGB, sRGBLinear, displayP3
    }
    public init(_ colorSpace: RGBColorSpace, red: Double, green: Double, blue: Double, opacity: Double) {
        self.storage = Storage(colorSpace, red: red, green: green, blue: blue, opacity: opacity)
    }
    public init(_ colorSpace: RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) {
        self.init(colorSpace, red: white, green: white, blue: white, opacity: opacity)
    }
    public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {
        let h = (hue - hue.rounded(.down)) * 6
        let s = min(1, max(0, saturation)), v = min(1, max(0, brightness))
        let f = h - h.rounded(.down)
        let p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        let rgb: (Double, Double, Double)
        switch Int(h) % 6 {
        case 0: rgb = (v, t, p)
        case 1: rgb = (q, v, p)
        case 2: rgb = (p, v, t)
        case 3: rgb = (p, q, v)
        case 4: rgb = (t, p, v)
        default: rgb = (v, p, q)
        }
        self.init(.sRGB, red: rgb.0, green: rgb.1, blue: rgb.2, opacity: opacity)
    }
    public init(nsColor: NSColor) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
        if let rgb = nsColor.usingColorSpace(.sRGB) { rgb.getRed(&red, green: &green, blue: &blue, alpha: &alpha) }
        storage = Storage(.sRGB, red: red, green: green, blue: blue, opacity: alpha, nativeColor: nsColor)
    }
    public init(_ color: NSColor) { self.init(nsColor: color) }

    // A color missing from the bundle's asset catalog is clear.
    public init(_ name: String, bundle: Bundle? = nil) {
        self.init(nsColor: NSColor(named: name, bundle: bundle ?? .main) ?? .clear)
    }
    public init(_ color: CGColor) {
        let components = color.components ?? []
        switch color.colorSpace?.model {
        case .monochrome where components.count >= 2:
            self.init(.sRGB, white: components[0], opacity: components[1])
        case .rgb where components.count >= 4:
            self.init(.sRGB, red: components[0], green: components[1], blue: components[2], opacity: components[3])
        case .cmyk where components.count >= 5:
            self.init(.sRGB, red: (1 - components[0]) * (1 - components[3]), green: (1 - components[1]) * (1 - components[3]), blue: (1 - components[2]) * (1 - components[3]), opacity: components[4])
        default: self.init(.sRGB, white: 0, opacity: 0)
        }
    }
    public static var red: Color { Color(nsColor: .red) }
    public static var blue: Color { Color(nsColor: .blue) }
    public static var gray: Color { Color(nsColor: .gray) }
    public static var black: Color { Color(nsColor: .black) }
    public static var white: Color { Color(nsColor: .white) }
    public static var clear: Color { Color(nsColor: .clear) }
    public static var orange: Color { Color(nsColor: .orange) }
    public static var primary: Color { Color(nsColor: .labelColor) }
    public static var secondary: Color { Color(nsColor: .secondaryLabelColor) }
    public func opacity(_ opacity: Double) -> Color {
        if let native = storage.nativeColor { return Color(nsColor: native.withAlphaComponent(storage.opacity * opacity)) }
        return Color(storage.colorSpace, red: storage.red, green: storage.green, blue: storage.blue, opacity: storage.opacity * opacity)
    }
    public static func == (lhs: Color, rhs: Color) -> Bool {
        lhs.storage.colorSpace == rhs.storage.colorSpace && lhs.storage.red == rhs.storage.red && lhs.storage.green == rhs.storage.green && lhs.storage.blue == rhs.storage.blue && lhs.storage.opacity == rhs.storage.opacity
    }
    public func hash(into hasher: inout Hasher) {
        hasher.combine(storage.colorSpace.rawValue)
        hasher.combine(storage.red)
        hasher.combine(storage.green)
        hasher.combine(storage.blue)
        hasher.combine(storage.opacity)
    }

    @frozen public struct Resolved: Hashable, Sendable {
        public var linearRed: Float
        public var linearGreen: Float
        public var linearBlue: Float
        public var opacity: Float
        public init(linearRed: Float, linearGreen: Float, linearBlue: Float, opacity: Float) {
            self.linearRed = linearRed
            self.linearGreen = linearGreen
            self.linearBlue = linearBlue
            self.opacity = opacity
        }
    }
    public init(_ resolved: Resolved) {
        self.init(.sRGBLinear, red: Double(resolved.linearRed), green: Double(resolved.linearGreen), blue: Double(resolved.linearBlue), opacity: Double(resolved.opacity))
    }
    public init<Style>(_ style: Style) where Style: Hashable, Style: ShapeStyle, Style.Resolved == Resolved {
        self.init(style.resolve(in: EnvironmentValues()))
    }
    public func resolve(in environment: EnvironmentValues) -> Resolved {
        func linear(_ value: Double) -> Float {
            if storage.colorSpace == .sRGBLinear { return Float(value) }
            return Float(value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4))
        }
        return Resolved(linearRed: linear(storage.red), linearGreen: linear(storage.green), linearBlue: linear(storage.blue), opacity: Float(storage.opacity))
    }

}

extension NSColor {
    // A provider keeps colors that came from AppKit dynamic, so they follow the appearance.
    public convenience init(_ color: Color) {
        let resolved = color.storage.renderColor
        self.init(name: nil, dynamicProvider: { _ in resolved })
    }
}

extension Color: View {
    public var body: Never { fatalError() }
}

private struct NativeColorContent: NSViewControllerRepresentable {
    let color: Color
    func makeNSViewController(context: Context) -> NativeColorController { NativeColorController() }
    func updateNSViewController(_ controller: NativeColorController, context: Context) {
        let view = controller.view as! NativeColorView
        view.color = color.storage.renderColor
        view.needsDisplay = true
    }
}

@MainActor internal final class NativeColorView: NSView {
    var color = NSColor.clear
    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        NSBezierPath(rect: bounds).fill()
    }
}

@MainActor private final class NativeColorController: NSViewController {
    override func loadView() { view = NativeColorView(frame: NSRect(x: 0, y: 0, width: 640, height: 480)) }
}

extension Color: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeColorContent(color: self)] }
}
