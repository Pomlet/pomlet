// SwiftUI compatibility runtime: Image.
import AppKit

public struct SymbolRenderingMode: Sendable {
    fileprivate enum Storage: Sendable, Equatable {
        case monochrome, multicolor, hierarchical, palette
        case preferred, hierarchicalUnlessSlashed, hierarchicalSlashBadge, paletteSlashBadge
    }

    fileprivate let storage: Storage
    public static let monochrome = Self(storage: .monochrome)
    public static let multicolor = Self(storage: .multicolor)
    public static let hierarchical = Self(storage: .hierarchical)
    public static let palette = Self(storage: .palette)
}

@_objcRuntimeName(PomletSwiftUIImageProviderBox) public final class AnyImageProviderBox {
    enum Source {
        case native(NSImage)
        case named(String, Bundle?)
        case systemSymbol(String)
        case symbolRendering(Image, SymbolRenderingMode?)
    }
    let source: Source
    let resizing: (EdgeInsets, Image.ResizingMode)?
    init(_ source: Source, resizing: (EdgeInsets, Image.ResizingMode)? = nil) {
        self.source = source
        self.resizing = resizing
    }
    var effectiveResizing: (EdgeInsets, Image.ResizingMode)? {
        if let resizing { return resizing }

        if case .symbolRendering(let base, _) = source {
            return base.provider.effectiveResizing
        }

        return nil
    }
    func resolve() -> NSImage? {
        switch source {
        case .native(let image): return image
        case .symbolRendering(let base, _): return base.provider.resolve()
        case .systemSymbol:
            // Keep system symbol ownership and identity separate from bundle assets.
            // Mounted vector symbols resolve using their current environment.
            return nil
        case .named(let name, let bundle):
            if let bundle {
                if let path = bundle.path(forResource: name, ofType: nil), let image = NSImage(contentsOfFile: path) { return image }
                for type in ["png", "tiff", "pdf", "jpg"] {
                    if let path = bundle.path(forResource: name, ofType: type), let image = NSImage(contentsOfFile: path) { return image }
                }
                return nil
            }
            return NSImage(named: NSImage.Name(name))
        }
    }
}

@frozen public struct Image: Equatable, View {
    public var provider: AnyImageProviderBox
    public enum ResizingMode: Hashable { case tile, stretch }
    public enum Scale: Hashable, Sendable { case small, medium, large }
    public func resizable(capInsets: EdgeInsets = EdgeInsets(_all: 0), resizingMode: ResizingMode = .stretch) -> Image {
        Image(provider: AnyImageProviderBox(provider.source, resizing: (capInsets, resizingMode)))
    }
    public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> Image {
        Image(provider: AnyImageProviderBox(.symbolRendering(self, mode)))
    }
    private init(provider: AnyImageProviderBox) { self.provider = provider }
    public init(systemName: String) {
        provider = AnyImageProviderBox(.systemSymbol(systemName))
        NativeSystemSymbolTrace.constructed(systemName)
    }
    public init(nsImage: NSImage) { provider = AnyImageProviderBox(.native(nsImage)) }
    public init(_ name: String, bundle: Bundle? = nil) { provider = AnyImageProviderBox(.named(name, bundle)) }
    public init(decorative name: String, bundle: Bundle? = nil) { self.init(name, bundle: bundle) }
    public var body: Never { fatalError() }
    public static func == (lhs: Image, rhs: Image) -> Bool {
        switch (lhs.provider.resizing, rhs.provider.resizing) {
        case (.none, .none): break
        case (.some(let a), .some(let b)): if a.0 != b.0 || a.1 != b.1 { return false }
        default: return false
        }
        switch (lhs.provider.source, rhs.provider.source) {
        case (.native(let a), .native(let b)): return a === b
        case (.systemSymbol(let a), .systemSymbol(let b)): return a == b
        case (.symbolRendering(let a, let am), .symbolRendering(let b, let bm)):
            return a == b && am?.storage == bm?.storage
        case (.named(let a, let ab), .named(let b, let bb)): return a == b && ab?.bundlePath == bb?.bundlePath
        default: return false
        }
    }
}

private enum NativeSystemSymbolTrace {
    private static let lock = NSLock()
    private static var constructedNames: Set<String> = []

    static var enabled: Bool {
        guard let value = getenv("POMLET_SWIFTUI_TRACE") else { return false }
        return value[0] == 49 && value[1] == 0
    }

    static func nameField(_ name: String) -> String {
        // Symbol identifiers are single catalog tokens. Never emit arbitrary
        // text, paths, control characters or unbounded payloads as an identifier.
        guard !name.isEmpty, name.utf8.count <= 128,
              name.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 46 || $0 == 95 || $0 == 45 }) else {
            return "<invalid-system-symbol-name>"
        }
        return name
    }

    static func constructed(_ name: String) {
        guard enabled else { return }
        let field = nameField(name)
        lock.lock()
        let first = constructedNames.count < 16384 && constructedNames.insert(field).inserted
        lock.unlock()
        if first {
            print("SwiftUI symbol stage=construct name=\(field)")
            fflush(nil)
        }
    }
}

extension AnyImageProviderBox {
    fileprivate var systemSymbolRequest: (name: String, mode: SymbolRenderingMode?)? {
        switch source {
        case .systemSymbol(let name): return (name, nil)
        case .symbolRendering(let base, let mode):
            guard let request = base.provider.systemSymbolRequest else { return nil }
            // The outermost modifier supplies the current preference, including
            // an explicit nil that resets an inner rendering preference.
            return (request.name, mode)
        case .native, .named: return nil
        }
    }
}

extension NativeImageController {
    fileprivate func traceSymbol(_ provider: AnyImageProviderBox, environment: EnvironmentValues) {
        guard NativeSystemSymbolTrace.enabled, let request = provider.systemSymbolRequest else { return }
        let mode = request.mode.map { String(describing: $0.storage) } ?? "automatic"
        let pointSize: String
        let weight: String
        let fontSource: String
        if let font = environment.font?.provider {
            pointSize = String(describing: font.size)
            if font.nativeFont != nil && !font.weightOverride {
                weight = "unresolved-native-font"
                fontSource = "native-font"
            } else {
                weight = String(describing: font.weight.value)
                fontSource = "declared"
            }
        } else {
            pointSize = "unset"
            weight = "unset"
            fontSource = "unset"
        }
        let record = "name=\(NativeSystemSymbolTrace.nameField(request.name)) fontPointSize=\(pointSize) fontWeight=\(weight) fontSource=\(fontSource) mode=\(mode) scale=unavailable"
        guard lastSymbolTrace != record else { return }
        lastSymbolTrace = record
        print("SwiftUI symbol stage=mount \(record)")
        fflush(nil)
    }
}

private struct NativeImageContent: NSViewControllerRepresentable {
    let image: Image
    func makeNSViewController(context: Context) -> NativeImageController { NativeImageController() }

    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeImageController, context: Context) -> CGSize? {
        let view = controller.view as! NativeImageView
        let intrinsic = view.symbolDisplay?.document.canvas ?? view.image?.size ?? .zero
        guard view.resizing != nil else { return intrinsic }

        // Native symbols use their glyph image rectangle as the resizable ideal,
        // while ordinary images retain their original dimensions.
        let ideal = view.symbolDisplay?.document.imageRect.size ?? intrinsic
        return CGSize(width: proposal.width ?? ideal.width, height: proposal.height ?? ideal.height)
    }

    func updateNSViewController(_ controller: NativeImageController, context: Context) {
        let view = controller.view as! NativeImageView
        controller.traceSymbol(image.provider, environment: context.environment)
        if let request = image.provider.systemSymbolRequest {
            let result = NativeSymbolResolver.resolve(name: request.name, mode: request.mode, environment: context.environment)
            controller.symbolResolution = result
            let resizing = image.provider.effectiveResizing
            let state: NativeSymbolDisplayState?
            if case .display(let display) = result {
                state = NativeSymbolDisplayState(display: display, bounds: view.bounds, resizing: resizing)
                if state == nil || state != view.appliedSymbolState || view.image != nil {
                    view.symbolDisplay = display
                }
            } else {
                state = nil
                view.symbolDisplay = nil
            }
            if view.image != nil { view.image = nil }
            view.resizing = resizing
            view.appliedSymbolState = state
            controller.traceSymbolResolution(result, name: request.name)
        } else {
            controller.symbolResolution = nil
            view.symbolDisplay = nil
            view.image = image.provider.resolve()
            view.resizing = image.provider.effectiveResizing
            // Native images and resource lookups can change behind stable identities.
            view.needsDisplay = true
        }
        view.traceSymbolGeometry(stage: "mount")
    }
}

@MainActor private final class NativeImageController: NSViewController {
    fileprivate var lastSymbolTrace: String?
    fileprivate var lastSymbolResultTrace: String?
    fileprivate var symbolResolution: NativeSymbolResolution?

    fileprivate func traceSymbolResolution(_ result: NativeSymbolResolution, name: String) {
        guard NativeSystemSymbolTrace.enabled else { return }
        let record = "name=\(NativeSystemSymbolTrace.nameField(name)) status=\(result.traceStatus)"
        guard record != lastSymbolResultTrace else { return }
        lastSymbolResultTrace = record
        print("SwiftUI symbol stage=resolve \(record)")
        fflush(nil)
    }

    override func loadView() {
        let imageView = NativeImageView(frame: NSRect(x: 0, y: 0, width: 320, height: 240))
        imageView.imageScaling = .scaleNone
        view = imageView
    }
}

@MainActor private final class NativeImageView: NSImageView {
    fileprivate var appliedSymbolState: NativeSymbolDisplayState?
    var symbolDisplay: NativeSymbolDisplay? {
        didSet {
            appliedSymbolState = nil
            renderingIssue = nil
            invalidateIntrinsicContentSize()
            needsDisplay = true
        }
    }
    private(set) var renderingIssue: NativeSymbolIssue?
    private var lastMountedGeometry: String?
    private var lastDrawnGeometry: String?

    fileprivate func traceSymbolGeometry(stage: String) {
        if stage == "mount" {
            NativeSymbolGeometryTrace.emit(stage: stage, view: self, last: &lastMountedGeometry)
        } else {
            NativeSymbolGeometryTrace.emit(stage: stage, view: self, last: &lastDrawnGeometry)
        }
    }

    override var intrinsicContentSize: NSSize {
        symbolDisplay?.document.canvas ?? super.intrinsicContentSize
    }

    var resizing: (EdgeInsets, Image.ResizingMode)?
    override func draw(_ dirtyRect: NSRect) {
        if let display = symbolDisplay {
            traceSymbolGeometry(stage: "draw")
            guard let context = NSGraphicsContext.current?.cgContext else { return }
            let canvas = display.document.canvas
            let destination = resizing == nil
                ? CGRect(x: bounds.midX - canvas.width / 2, y: bounds.midY - canvas.height / 2,
                         width: canvas.width, height: canvas.height) : bounds
            context.saveGState()
            defer { context.restoreGState() }
            context.clip(to: bounds)
            do { try display.document.draw(in: context, rect: destination, mode: display.mode, colors: display.colors, state: .staticDefault) }
            catch let issue as NativeSymbolIssue { renderingIssue = issue }
            catch { renderingIssue = .unsupported("drawing") }
            return
        }
        guard let (insets, mode) = resizing else { super.draw(dirtyRect); return }
        guard let image, image.size.width > 0, image.size.height > 0 else { return }
        // Preserve the four caps while resizing the center and edges.
        func divisions(_ length: CGFloat, _ first: CGFloat, _ last: CGFloat) -> [CGFloat] {
            let first = max(0, first), last = max(0, last)
            let scale = first + last > length ? length / (first + last) : 1
            return [0, first * scale, length - last * scale, length]
        }
        let sx = divisions(image.size.width, insets.leading, insets.trailing)
        let sy = divisions(image.size.height, insets.bottom, insets.top)
        let dx = divisions(bounds.width, sx[1], image.size.width - sx[2])
        let dy = divisions(bounds.height, sy[1], image.size.height - sy[2])
        for row in 0..<3 {
            for column in 0..<3 {
                let source = NSRect(x: sx[column], y: sy[row], width: sx[column + 1] - sx[column], height: sy[row + 1] - sy[row])
                let destination = NSRect(x: bounds.minX + dx[column], y: bounds.minY + dy[row], width: dx[column + 1] - dx[column], height: dy[row + 1] - dy[row])
                guard source.width > 0, source.height > 0, destination.width > 0, destination.height > 0 else { continue }
                if mode == .stretch || (row != 1 && column != 1) {
                    image.draw(in: destination, from: source, operation: .sourceOver, fraction: 1)
                    continue
                }
                let tileWidth = column == 1 ? source.width : destination.width
                let tileHeight = row == 1 ? source.height : destination.height
                var y = destination.minY
                while y < destination.maxY {
                    var x = destination.minX
                    let height = min(tileHeight, destination.maxY - y)
                    while x < destination.maxX {
                        let width = min(tileWidth, destination.maxX - x)
                        let part = NSRect(x: source.minX, y: source.minY, width: source.width * width / tileWidth, height: source.height * height / tileHeight)
                        image.draw(in: NSRect(x: x, y: y, width: width, height: height), from: part, operation: .sourceOver, fraction: 1)
                        x += tileWidth
                    }
                    y += tileHeight
                }
            }
        }
    }
}

extension Image: HostingContent {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeImageContent(image: self)] }
}

// Exact native system-symbol vector records. Production catalog integration is separate.

private enum NativeSymbolMode: String { case monochrome, hierarchical, palette, multicolor }

// Variable drawing is an explicit mode; layer participation alone does not enable it.
private enum NativeSymbolRenderState {
    case staticDefault
    case variableDraw(value: Double)
}

private enum NativeSymbolScale: String { case `default`, small, medium, large }

private enum NativeSymbolFont: Hashable {
    case `default`
    case explicit(pointSize: Double, weight: Double)
}

private struct NativeSymbolKey: Hashable {
    let name: String
    let font: NativeSymbolFont
    let scale: NativeSymbolScale
    let locale: String

    init(name: String, font: NativeSymbolFont, scale: NativeSymbolScale, locale: String) {
        self.name = name
        self.font = font
        self.scale = scale
        self.locale = locale
    }

    init(name: String, pointSize: Double, weight: Double, scale: NativeSymbolScale, locale: String) {
        self.init(name: name, font: .explicit(pointSize: pointSize, weight: weight), scale: scale, locale: locale)
    }
}

private enum NativeSymbolIssue: Error, Equatable {
    case malformed(String)
    case unsupported(String)
    case missingMode
    case missingColor
}

private struct NativeSymbolColors {
    let foreground: CGColor
    var hierarchy: [CGColor] = []
    var palette: [CGColor] = []
    var semantic: [String: CGColor] = [:]
}

private struct NativeSymbolLayer {
    let path: CGPath?
    let children: [NativeSymbolLayer]
    let opacity: CGFloat
    let index: Int
    let hierarchyLevel: Int?
    let colorName: String?
    let color: CGColor?
    let isEraser: Bool
    let participatesInVariableDraw: Bool
}

@_silgen_name("CGPathEqualToPath") private func nativeImagePathsEqual(_ lhs: CGPath, _ rhs: CGPath) -> Bool
@_silgen_name("CGColorEqualToColor") private func nativeImageColorsEqual(_ lhs: CGColor, _ rhs: CGColor) -> Bool

private enum NativeSymbolPaintOperation: Equatable {
    case fill(CGPath, CGColor)
    case erase(CGPath)

    static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case let (.fill(aPath, aColor), .fill(bPath, bColor)):
            return nativeImagePathsEqual(aPath, bPath) && nativeImageColorsEqual(aColor, bColor)
        case let (.erase(a), .erase(b)):
            return nativeImagePathsEqual(a, b)
        default:
            return false
        }
    }
}

private struct NativeSymbolDisplayState: Equatable {
    let key: NativeSymbolKey
    let canvas: CGSize
    let alignment: CGRect
    let imageRect: CGRect
    let scale: CGFloat
    let baseline: CGFloat
    let capHeight: CGFloat
    let mode: NativeSymbolMode
    let paints: [NativeSymbolPaintOperation]
    let bounds: CGRect
    let capInsets: EdgeInsets?
    let resizingMode: Image.ResizingMode?

    init?(display: NativeSymbolDisplay, bounds: CGRect, resizing: (EdgeInsets, Image.ResizingMode)?) {
        // Check source colors before layer opacity can copy away a pattern callback.
        let colors = [display.colors.foreground] + display.colors.hierarchy
            + display.colors.palette + Array(display.colors.semantic.values)
        guard colors.allSatisfy({ $0.colorSpace?.model != .pattern && $0.pattern == nil }) else { return nil }
        guard let paints = try? display.document.preparedPaints(mode: display.mode, colors: display.colors) else { return nil }
        // Pattern callbacks can observe mutable state even through an immutable CGColor.
        for case .fill(_, let color) in paints {
            guard color.colorSpace?.model != .pattern, color.pattern == nil else { return nil }
        }

        let document = display.document
        key = document.key
        canvas = document.canvas
        alignment = document.alignment
        imageRect = document.imageRect
        scale = document.scale
        baseline = document.baseline
        capHeight = document.capHeight
        mode = display.mode
        self.paints = paints
        self.bounds = bounds
        capInsets = resizing?.0
        resizingMode = resizing?.1
    }
}

private struct NativeSymbolDocument {
    let key: NativeSymbolKey
    let canvas: CGSize
    let alignment: CGRect
    let imageRect: CGRect
    let scale: CGFloat
    let baseline: CGFloat
    let capHeight: CGFloat
    let outline: CGPath
    let hierarchy: NativeSymbolLayer?
    let multicolor: NativeSymbolLayer?
    // Monochrome shape cleared after the outline fill; only the built-in stand-ins set it.
    var cutout: CGPath? = nil

    // Validate every paint before touching a destination context.
    func preparedPaints(
        mode: NativeSymbolMode, colors: NativeSymbolColors, state: NativeSymbolRenderState = .staticDefault
    ) throws -> [NativeSymbolPaintOperation] {
        guard case .staticDefault = state else {
            throw NativeSymbolIssue.unsupported("variable drawing")
        }

        // Default records contain complete static paths, including variable-capable layers.
        var paints: [NativeSymbolPaintOperation] = []

        func prepared(_ path: CGPath, _ color: CGColor, _ opacity: CGFloat) throws -> NativeSymbolPaintOperation {
            guard let components = color.components, components.allSatisfy({ $0.isFinite }),
                color.colorSpace?.model != .pattern else {
                throw NativeSymbolIssue.unsupported("paint components")
            }
            guard color.alpha.isFinite, (0...1).contains(color.alpha),
                let final = opacity == 1 ? color : color.copy(alpha: color.alpha * opacity)
            else {
                throw NativeSymbolIssue.unsupported("paint alpha")
            }
            return .fill(path, final)
        }

        if mode == .monochrome {
            paints = [try prepared(outline, colors.foreground, 1)]
            if let cutout { paints.append(.erase(cutout)) }
        } else {
            guard let root = mode == .multicolor ? multicolor : hierarchy else {
                throw NativeSymbolIssue.missingMode
            }
            func collect(_ layer: NativeSymbolLayer) throws {
                if let path = layer.path {
                    if layer.isEraser {
                        // Native erase nodes clear even when their paint opacity is zero.
                        paints.append(.erase(path))
                    } else {
                        let color: CGColor?
                        switch mode {
                        case .hierarchical:
                            color = layer.hierarchyLevel.flatMap {
                                colors.hierarchy.indices.contains($0) ? colors.hierarchy[$0] : nil
                            }
                        case .palette:
                            color = layer.hierarchyLevel.flatMap { level in
                                colors.palette.isEmpty ? nil : colors.palette[min(level, colors.palette.count - 1)]
                            }
                        case .multicolor:
                            color =
                                layer.colorName.flatMap { colors.semantic[$0] }
                                ?? (layer.colorName == nil ? layer.color : nil)
                        case .monochrome: color = colors.foreground
                        }
                        guard let color else { throw NativeSymbolIssue.missingColor }
                        paints.append(try prepared(path, color, layer.opacity))
                    }
                }
                for child in layer.children { try collect(child) }
            }
            try collect(root)
        }
        return paints
    }

    func draw(
        in context: CGContext, rect: CGRect, mode: NativeSymbolMode, colors: NativeSymbolColors,
        state: NativeSymbolRenderState = .staticDefault
    ) throws {
        let paints = try preparedPaints(mode: mode, colors: colors, state: state)
        guard rect.width.isFinite, rect.height.isFinite, rect.minX.isFinite, rect.minY.isFinite,
            rect.width > 0, rect.height > 0
        else {
            throw NativeSymbolIssue.malformed("destination rectangle")
        }
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / canvas.width, y: rect.height / canvas.height)
        context.translateBy(x: imageRect.minX, y: imageRect.minY + imageRect.height)
        context.scaleBy(x: scale, y: -scale)
        let isolated = paints.contains { operation in
            if case .erase = operation { return true }
            return false
        }
        if isolated { context.beginTransparencyLayer(auxiliaryInfo: nil) }

        for operation in paints {
            switch operation {
            case .fill(let path, let color):
                if isolated { context.setBlendMode(.normal) }
                context.setFillColor(color)
                context.addPath(path)
            case .erase(let path):
                context.setBlendMode(.clear)
                context.addPath(path)
            }
            context.fillPath()
        }
        if isolated { context.endTransparencyLayer() }
    }
}

private enum NativeSymbolLookup {
    case found(NativeSymbolDocument)
    case missingConfiguration
    case invalidRecord(NativeSymbolIssue)
}

private struct NativeSymbolCatalog {
    let sourceOS: String
    private let records: [NativeSymbolKey: Result<NativeSymbolDocument, NativeSymbolIssue>]

    init(data: Data) throws {
        guard data.count <= 16 * 1024 * 1024 else { throw NativeSymbolIssue.malformed("catalog size") }
        let json: Any
        do { json = try JSONSerialization.jsonObject(with: data) } catch {
            throw NativeSymbolIssue.malformed("catalog JSON")
        }
        guard let root = json as? [String: Any],
            [1, 2].contains(try NativeSymbolDecoder.number(root["version"])),
            let source = root["sourceOS"] as? String,
            let entries = root["records"] as? [[String: Any]], entries.count <= 4096
        else {
            throw NativeSymbolIssue.malformed("catalog header")
        }
        sourceOS = source
        var result: [NativeSymbolKey: Result<NativeSymbolDocument, NativeSymbolIssue>] = [:]
        for entry in entries {
            let key = try NativeSymbolDecoder.key(entry)
            guard result[key] == nil else {
                throw NativeSymbolIssue.malformed("duplicate exact configuration")
            }
            do { result[key] = .success(try NativeSymbolDecoder.document(entry, key: key)) } catch let
                issue as NativeSymbolIssue
            { result[key] = .failure(issue) }
        }
        records = result
    }

    func resolve(_ key: NativeSymbolKey) -> NativeSymbolLookup {
        guard let record = records[key] else { return .missingConfiguration }
        switch record {
        case .success(let document): return .found(document)
        case .failure(let issue): return .invalidRecord(issue)
        }
    }
}

private enum NativeSymbolDecoder {
    static func number(_ value: Any?) throws -> Double {
        guard let value = value as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
            value.doubleValue.isFinite
        else {
            throw NativeSymbolIssue.malformed("finite numeric field")
        }
        return value.doubleValue
    }

    static func numbers(_ value: Any?, count: Int) throws -> [Double] {
        guard let values = value as? [Any], values.count == count else {
            throw NativeSymbolIssue.malformed("numeric tuple")
        }
        return try values.map(number)
    }

    static func key(_ record: [String: Any]) throws -> NativeSymbolKey {
        guard let name = record["name"] as? String, !name.isEmpty, name.utf8.count <= 128,
            let scaleName = record["symbolScale"] as? String,
            let scale = NativeSymbolScale(rawValue: scaleName),
            let locale = record["locale"] as? String, locale.utf8.count <= 128
        else { throw NativeSymbolIssue.malformed("configuration key") }
        let font: NativeSymbolFont
        switch record["fontConfiguration"] as? String ?? "explicit" {
        case "default":
            guard record["pointSize"] == nil, record["weight"] == nil else {
                throw NativeSymbolIssue.malformed("default font has explicit values")
            }
            font = .default
        case "explicit":
            let size = try number(record["pointSize"])
            let weight = try number(record["weight"])
            guard size > 0, size <= 4096, (-1...1).contains(weight) else {
                throw NativeSymbolIssue.malformed("font configuration")
            }
            font = .explicit(pointSize: size, weight: weight)
        default: throw NativeSymbolIssue.unsupported("font configuration")
        }
        if let configuration = record["fontConfiguration"], !(configuration is String) {
            throw NativeSymbolIssue.malformed("font configuration kind")
        }
        return NativeSymbolKey(name: name, font: font, scale: scale, locale: locale)
    }

    static func path(_ value: Any?, budget: inout Int) throws -> CGPath {
        guard let commands = value as? [[Any]], !commands.isEmpty else {
            throw NativeSymbolIssue.malformed("path commands")
        }
        let path = CGMutablePath()
        var started = false
        for command in commands {
            budget -= 1
            guard budget >= 0, let first = command.first else {
                throw NativeSymbolIssue.malformed("path budget")
            }
            let opcode = try number(first)
            guard opcode >= 0, opcode <= 4, opcode.rounded() == opcode else {
                throw NativeSymbolIssue.malformed("path opcode")
            }
            let counts = [3, 3, 5, 7, 1]
            let values = try numbers(command, count: counts[Int(opcode)])
            guard values.dropFirst().allSatisfy({ abs($0) <= 1_048_576 }), opcode == 0 || started else {
                throw NativeSymbolIssue.malformed("path coordinates")
            }
            switch Int(opcode) {
            case 0:
                path.move(to: CGPoint(x: values[1], y: values[2]))
                started = true
            case 1: path.addLine(to: CGPoint(x: values[1], y: values[2]))
            case 2:
                path.addQuadCurve(
                    to: CGPoint(x: values[3], y: values[4]), control: CGPoint(x: values[1], y: values[2]))
            case 3:
                path.addCurve(
                    to: CGPoint(x: values[5], y: values[6]), control1: CGPoint(x: values[1], y: values[2]),
                    control2: CGPoint(x: values[3], y: values[4]))
            default:
                path.closeSubpath()
                started = false
            }
        }
        return path.copy()!
    }

    static func layer(_ value: Any, depth: Int, budget: inout Int) throws -> NativeSymbolLayer {
        guard depth <= 32, let data = value as? [String: Any] else {
            throw NativeSymbolIssue.malformed("layer tree")
        }
        budget -= 1
        let allowed: Set<String> = [
            "class", "name", "gradientType", "index", "isEraserLayer", "isPassthrough", "layers",
            "lineCap", "lineJoin", "opacity", "participatesInVariableDraw", "path", "strokeWidth",
            "valueThreshold", "hierarchyLevel", "fillColorName", "strokeColorName", "fillColorRGBA",
            "strokeColorRGBA",
        ]
        guard budget >= 0 else { throw NativeSymbolIssue.malformed("layer budget") }
        guard Set(data.keys).isSubset(of: allowed) else {
            throw NativeSymbolIssue.unsupported("unrecognized layer field")
        }
        let opacity = try number(data["opacity"])
        guard (0...1).contains(opacity) else { throw NativeSymbolIssue.malformed("layer opacity") }
        for key in ["gradientType", "strokeWidth"] {
            guard try number(data[key]) == 0 else { throw NativeSymbolIssue.unsupported(key) }
        }
        let participation = try number(data["participatesInVariableDraw"])
        guard participation == 0 || participation == 1 else {
            throw NativeSymbolIssue.malformed("variable participation flag")
        }
        guard data["valueThreshold"] as? String == "inf" else {
            throw NativeSymbolIssue.unsupported("variable threshold")
        }
        let erase = try number(data["isEraserLayer"])
        guard erase == 0 || erase == 1 else { throw NativeSymbolIssue.malformed("erase flag") }

        let rawIndex = try number(data["index"])
        guard rawIndex >= 0, rawIndex <= 4096, rawIndex.rounded() == rawIndex else {
            throw NativeSymbolIssue.malformed("layer index")
        }
        var level: Int?
        if let value = data["hierarchyLevel"] {
            let raw = try number(value)
            guard raw >= 0, raw <= 16, raw.rounded() == raw else {
                throw NativeSymbolIssue.malformed("hierarchy level")
            }
            level = Int(raw)
        }
        if data["layers"] != nil && !(data["layers"] is [Any]) {
            throw NativeSymbolIssue.malformed("child layers")
        }
        let children = try (data["layers"] as? [Any] ?? []).map {
            try layer($0, depth: depth + 1, budget: &budget)
        }
        guard children.isEmpty || opacity == 1 else {
            throw NativeSymbolIssue.unsupported("group opacity")
        }
        guard erase == 0 || children.isEmpty else { throw NativeSymbolIssue.unsupported("group erase") }
        let shape = try data["path"].map { try path($0, budget: &budget) }
        guard shape != nil || !children.isEmpty else {
            throw NativeSymbolIssue.malformed("empty layer")
        }
        var color: CGColor?
        if let value = data["fillColorRGBA"] {
            let rgba = try numbers(value, count: 4)
            guard rgba.allSatisfy({ (0...1).contains($0) }) else {
                throw NativeSymbolIssue.unsupported("extended color")
            }
            color = CGColor(
                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: rgba.map { CGFloat($0) })
        }
        if let name = data["fillColorName"], !(name is String) {
            throw NativeSymbolIssue.malformed("semantic color name")
        }
        let name = data["fillColorName"] as? String
        return NativeSymbolLayer(
            path: shape, children: children, opacity: CGFloat(opacity), index: Int(rawIndex),
            hierarchyLevel: level, colorName: name.flatMap { $0.isEmpty ? nil : $0 }, color: color, isEraser: erase == 1,
            participatesInVariableDraw: participation == 1)
    }

    static func document(_ data: [String: Any], key: NativeSymbolKey) throws -> NativeSymbolDocument {
        let allowed: Set<String> = [
            "name", "fontConfiguration", "pointSize", "weight", "symbolScale", "locale", "canvas", "alignmentRect",
            "imageRect", "scaleFactor", "baseline", "capHeight", "outline", "hierarchical", "multicolor",
        ]
        guard Set(data.keys).isSubset(of: allowed) else {
            throw NativeSymbolIssue.unsupported("unrecognized document field")
        }
        let canvas = try numbers(data["canvas"], count: 2)
        let align = try numbers(data["alignmentRect"], count: 4)
        let image = try numbers(data["imageRect"], count: 4)
        let scale = try number(data["scaleFactor"])
        let baseline = try number(data["baseline"])
        let cap = try number(data["capHeight"])
        guard canvas.allSatisfy({ $0 >= 1.0 / 64 && $0 <= 16384 }), image[2] > 0, image[3] > 0,
            align[2] >= 0, align[3] >= 0, scale > 0, scale <= 64
        else { throw NativeSymbolIssue.malformed("geometry") }
        var budget = 65536
        let outline = try path(data["outline"], budget: &budget)
        let hierarchy = try data["hierarchical"].map { try layer($0, depth: 0, budget: &budget) }
        let multicolor = try data["multicolor"].map { try layer($0, depth: 0, budget: &budget) }
        return NativeSymbolDocument(
            key: key, canvas: CGSize(width: canvas[0], height: canvas[1]),
            alignment: CGRect(x: align[0], y: align[1], width: align[2], height: align[3]),
            imageRect: CGRect(x: image[0], y: image[1], width: image[2], height: image[3]),
            scale: CGFloat(scale), baseline: CGFloat(baseline), capHeight: CGFloat(cap), outline: outline,
            hierarchy: hierarchy, multicolor: multicolor)
    }
}

private struct NativeSymbolDisplay {
    let document: NativeSymbolDocument
    let mode: NativeSymbolMode
    let colors: NativeSymbolColors
}

private enum NativeSymbolResource {
    case available(NativeSymbolCatalog)
    case unavailable
    case invalid(NativeSymbolIssue)

    static func load(path: String?) -> Self {
        guard let path else { return .unavailable }
        let descriptor = open(path, O_RDONLY)
        guard descriptor >= 0 else { return .unavailable }
        defer { close(descriptor) }

        let limit = 16 * 1024 * 1024
        var bytes = [UInt8](repeating: 0, count: 64 * 1024)
        var data = Data()
        while data.count <= limit {
            let remaining = limit + 1 - data.count
            let count = bytes.withUnsafeMutableBytes { buffer in
                read(descriptor, buffer.baseAddress!, min(buffer.count, remaining))
            }
            if count < 0 {
                if errno == EINTR { continue }
                return .unavailable
            }
            if count == 0 { break }
            data.append(contentsOf: bytes.prefix(count))
        }
        guard data.count <= limit else { return .invalid(.malformed("catalog size")) }

        do { return .available(try NativeSymbolCatalog(data: data)) }
        catch let issue as NativeSymbolIssue { return .invalid(issue) }
        catch { return .invalid(.malformed("catalog decoding")) }
    }
}

private enum NativeSymbolResolution {
    case display(NativeSymbolDisplay)
    case missingCatalog
    case missingConfiguration(NativeSymbolKey)
    case invalid(NativeSymbolIssue)

    var traceStatus: String {
        switch self {
        case .display: return "resolved"
        case .missingCatalog: return "missing-catalog"
        case .missingConfiguration: return "missing-configuration"
        case .invalid(let issue):
            switch issue {
            case .malformed(let field): return "malformed-\(field)"
            case .unsupported(let field): return "unsupported-\(field)"
            case .missingMode: return "missing-mode"
            case .missingColor: return "missing-color"
            }
        }
    }
}

@MainActor private enum NativeSymbolResolver {
    static let resource: NativeSymbolResource = {
        let path = getenv("POMLET_SWIFTUI_SYMBOL_CATALOG").map { String(cString: $0) }
        return .load(path: path)
    }()

    static func resolve(name: String, mode: SymbolRenderingMode?, environment: EnvironmentValues,
                        resource: NativeSymbolResource? = nil) -> NativeSymbolResolution {
        let font: NativeSymbolFont
        if let provider = environment.font?.provider {
            guard provider.nativeFont == nil || provider.weightOverride else {
                return .invalid(.unsupported("native-font-weight"))
            }
            font = .explicit(pointSize: Double(provider.size), weight: Double(provider.weight.value))
        } else { font = .default }
        let key = NativeSymbolKey(name: name, font: font, scale: .default, locale: "default")
        let document: NativeSymbolDocument
        switch resource ?? Self.resource {
        case .unavailable:
            guard let builtin = NativeSymbolBuiltins.document(key) else { return .missingCatalog }
            document = builtin
        case .invalid(let issue): return .invalid(issue)
        case .available(let catalog):
            switch catalog.resolve(key) {
            case .found(let value): document = value
            case .missingConfiguration:
                guard let builtin = NativeSymbolBuiltins.document(key) else { return .missingConfiguration(key) }
                document = builtin
            case .invalidRecord(let issue): return .invalid(issue)
            }
        }

        let resolvedMode: NativeSymbolMode
        switch mode?.storage {
        case .none: resolvedMode = (environment.nativeForegroundPaints?.palette.count ?? 1) > 1 ? .palette : .monochrome
        case .monochrome?: resolvedMode = .monochrome
        case .hierarchical?: resolvedMode = .hierarchical
        case .palette?: resolvedMode = .palette
        case .multicolor?: resolvedMode = .multicolor
        default: return .invalid(.unsupported("rendering-mode"))
        }

        do {
            func color(_ paint: NativeShapePaint) throws -> CGColor {
                guard let color = paint.solidColor else { throw NativeSymbolIssue.unsupported("gradient-paint") }
                return color.cgColor
            }
            let primary = try environment.nativeForegroundPaints.map { try color($0.primary) }
                ?? (environment.foregroundColor?.storage.renderColor ?? .labelColor).cgColor
            let palette = resolvedMode == .palette
                ? try environment.nativeForegroundPaints.map { try $0.palette.map(color) } ?? [primary] : []
            var hierarchy: [CGColor] = []
            if resolvedMode == .hierarchical {
                let roles: [HierarchicalShapeStyle] = [.primary, .secondary, .tertiary, .quaternary, .quinary]
                if environment.nativeForegroundPaints == nil && environment.foregroundColor == nil {
                    let selectors = ["labelColor", "secondaryLabelColor", "tertiaryLabelColor", "quaternaryLabelColor"]
                    guard selectors.allSatisfy({ NSColor.responds(to: NSSelectorFromString($0)) }) else {
                        throw NativeSymbolIssue.unsupported("system-hierarchy-colors")
                    }
                }
                hierarchy = try (0...16).map { level -> CGColor in
                    if let paints = environment.nativeForegroundPaints { return try color(paints.at(UInt32(level))) }
                    return roles[min(level, roles.count - 1)].nativeColor(in: environment).cgColor
                }
            }
            var semantic: [String: CGColor] = [:]
            if resolvedMode == .multicolor {
                semantic = ["tintColor": primary, "white": NSColor.white.cgColor]
                if NSColor.responds(to: NSSelectorFromString("systemBlueColor")) { semantic["systemBlueColor"] = NSColor.systemBlue.cgColor }
                if NSColor.responds(to: NSSelectorFromString("systemRedColor")) { semantic["systemRedColor"] = NSColor.systemRed.cgColor }
            }
            let colors = NativeSymbolColors(foreground: primary, hierarchy: hierarchy, palette: palette, semantic: semantic)
            _ = try document.preparedPaints(mode: resolvedMode, colors: colors, state: .staticDefault)
            return .display(NativeSymbolDisplay(document: document, mode: resolvedMode, colors: colors))
        } catch let issue as NativeSymbolIssue { return .invalid(issue) }
        catch { return .invalid(.unsupported("paint-resolution")) }
    }
}

@MainActor private enum NativeSymbolGeometryTrace {
    private static var remaining = 512

    static func emit(stage: String, view: NativeImageView, last: inout String?) {
        guard NativeSystemSymbolTrace.enabled, remaining > 0, let display = view.symbolDisplay else { return }
        func state(_ node: NSView) -> String {
            let name = String(NSStringFromClass(type(of: node)).prefix(192))
            let pointer = Unmanaged.passUnretained(node).toOpaque()
            let rendered = node.responds(to: NSSelectorFromString("_darlingRenderedSubtreeImage"))
                && node.responds(to: NSSelectorFromString("_darlingRenderedSubtreeBounds"))
            return "class=\(name) ptr=\(pointer) frame=\(node.frame) bounds=\(node.bounds) visible=\(node.visibleRect) hidden=\(node.isHidden) hiddenChain=\(node.isHiddenOrHasHiddenAncestor) alpha=\(node.alphaValue) window=\(node.window != nil) mask=\(node.autoresizingMask.rawValue) clip=\(node.clipsToBounds) rendered=\(rendered)"
        }
        var nodes = [state(view)]
        var ancestor = view.superview
        for _ in 0..<8 {
            guard let node = ancestor else { break }
            nodes.append(state(node))
            ancestor = node.superview
        }
        var root: NSView = view
        var ancestorDepth = 0
        while let parent = root.superview, ancestorDepth < 48 {
            root = parent
            ancestorDepth += 1
        }
        let context = NSGraphicsContext.current
        let window = view.window
        let windowGeometry: String
        if let window {
            let pointer = Unmanaged.passUnretained(window).toOpaque()
            let content = window.contentView.map(state) ?? "nil"
            windowGeometry = "ptr=\(pointer) frame=\(window.frame) scale=\(window.backingScaleFactor) content=[\(content)]"
        } else {
            windowGeometry = "nil"
        }
        let record = "name=\(NativeSystemSymbolTrace.nameField(display.document.key.name)) context=\(context != nil) reportedScreen=\(context?.isDrawingToScreen ?? false) ctm=\(String(describing: context?.cgContext.ctm)) windowVisible=\(window?.isVisible ?? false) windowMini=\(window?.isMiniaturized ?? false) needsDisplay=\(view.needsDisplay) ancestorsTruncated=\(ancestor != nil) ancestorDepth=\(ancestorDepth) rootTruncated=\(root.superview != nil) windowGeometry=[\(windowGeometry)] root=[\(state(root))] nodes=[\(nodes.joined(separator: ";"))]"
        guard record != last else { return }
        last = record
        remaining -= 1
        print("SwiftUI symbol-geometry stage=\(stage) \(record)")
        fflush(nil)
    }
}

// Pomlet's own simple drawings for the system symbols applications' default views use,
// for when no exported symbol catalog is configured. Coordinates are points at 13 pt, y down.
private enum NativeSymbolBuiltins {
    static func document(_ key: NativeSymbolKey) -> NativeSymbolDocument? {
        let size: CGFloat, weight: CGFloat
        switch key.font {
        case .default: (size, weight) = (13, 0)
        case .explicit(let pointSize, let fontWeight): (size, weight) = (CGFloat(pointSize), CGFloat(fontWeight))
        }
        guard size.isFinite, size > 0, size <= 512, weight.isFinite else { return nil }
        let line = max(0.6, 1.25 * (1 + 0.6 * min(max(weight, -1), 1)))

        func stroke(_ build: (CGMutablePath) -> Void) -> CGPath {
            let path = CGMutablePath()
            build(path)
            return path.copy(strokingWithWidth: line, lineCap: .round, lineJoin: .round, miterLimit: 10)
        }
        func lines(_ runs: [[CGPoint]]) -> CGPath { stroke { path in runs.forEach { path.addLines(between: $0) } } }
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

        let canvas: CGSize, outline: CGPath
        var cutout: CGPath?
        switch key.name {
        case "chevron.down":
            canvas = CGSize(width: 12, height: 7.5)
            outline = lines([[p(1.25, 1.25), p(6, 6), p(10.75, 1.25)]])
        case "checkmark":
            canvas = CGSize(width: 12, height: 10)
            outline = lines([[p(1.25, 5.5), p(4.5, 8.75), p(10.75, 1.25)]])
        case "xmark":
            canvas = CGSize(width: 10, height: 10)
            outline = lines([[p(1.25, 1.25), p(8.75, 8.75)], [p(8.75, 1.25), p(1.25, 8.75)]])
        case "circle":
            canvas = CGSize(width: 13, height: 13)
            outline = stroke { $0.addEllipse(in: CGRect(x: 0.75, y: 0.75, width: 11.5, height: 11.5)) }
        case "checkmark.circle.fill":
            canvas = CGSize(width: 13, height: 13)
            let disc = CGMutablePath()
            disc.addEllipse(in: CGRect(x: 0, y: 0, width: 13, height: 13))
            outline = disc
            cutout = lines([[p(3.75, 6.75), p(5.75, 8.75), p(9.25, 4.25)]])
        case "globe":
            canvas = CGSize(width: 13, height: 13)
            outline = stroke { path in
                path.addEllipse(in: CGRect(x: 0.75, y: 0.75, width: 11.5, height: 11.5))
                path.addEllipse(in: CGRect(x: 3.75, y: 0.75, width: 5.5, height: 11.5))
                path.addLines(between: [p(0.75, 6.5), p(12.25, 6.5)])
                path.addLines(between: [p(1.75, 3.75), p(11.25, 3.75)])
                path.addLines(between: [p(1.75, 9.25), p(11.25, 9.25)])
            }
        case "person.3.fill":
            canvas = CGSize(width: 22, height: 12)
            let people = CGMutablePath()
            for x: CGFloat in [4.5, 17.5] {
                people.addEllipse(in: CGRect(x: x - 2, y: 1.5, width: 4, height: 4))
                people.addRoundedRect(in: CGRect(x: x - 3.5, y: 6.5, width: 7, height: 4.5), cornerWidth: 2.25, cornerHeight: 2.25)
            }
            people.addEllipse(in: CGRect(x: 8.5, y: 0.5, width: 5, height: 5))
            people.addRoundedRect(in: CGRect(x: 6.5, y: 6, width: 9, height: 5.5), cornerWidth: 2.75, cornerHeight: 2.75)
            outline = people
        case "desktopcomputer":
            canvas = CGSize(width: 16, height: 13)
            outline = stroke { path in
                path.addRoundedRect(in: CGRect(x: 0.75, y: 0.75, width: 14.5, height: 9), cornerWidth: 1.5, cornerHeight: 1.5)
                path.addLines(between: [p(8, 9.75), p(8, 12)])
                path.addLines(between: [p(5, 12.25), p(11, 12.25)])
            }
        case "laptopcomputer":
            canvas = CGSize(width: 18, height: 11)
            outline = stroke { path in
                path.addRoundedRect(in: CGRect(x: 2.75, y: 0.75, width: 12.5, height: 8), cornerWidth: 1.25, cornerHeight: 1.25)
                path.addLines(between: [p(0.75, 10.25), p(17.25, 10.25)])
            }
        case "ipad.landscape":
            canvas = CGSize(width: 16, height: 12)
            outline = stroke { $0.addRoundedRect(in: CGRect(x: 0.75, y: 0.75, width: 14.5, height: 10.5), cornerWidth: 2, cornerHeight: 2) }
        case "iphone":
            canvas = CGSize(width: 9, height: 14)
            outline = stroke { path in
                path.addRoundedRect(in: CGRect(x: 0.75, y: 0.75, width: 7.5, height: 12.5), cornerWidth: 2, cornerHeight: 2)
                path.addLines(between: [p(3.5, 2.5), p(5.5, 2.5)])
            }
        default:
            return nil
        }

        let scale = size / 13
        let rect = CGRect(x: 0, y: 0, width: canvas.width * scale, height: canvas.height * scale)
        let eraser = cutout.map {
            NativeSymbolLayer(path: $0, children: [], opacity: 1, index: 1, hierarchyLevel: nil, colorName: nil,
                              color: nil, isEraser: true, participatesInVariableDraw: false)
        }
        let layer = NativeSymbolLayer(path: outline, children: eraser.map { [$0] } ?? [], opacity: 1, index: 0,
                                      hierarchyLevel: 0, colorName: "tintColor", color: nil, isEraser: false,
                                      participatesInVariableDraw: false)
        return NativeSymbolDocument(
            key: key, canvas: rect.size, alignment: rect, imageRect: rect, scale: scale, baseline: 0, capHeight: 9 * scale,
            outline: outline, hierarchy: layer, multicolor: layer, cutout: cutout)
    }
}
