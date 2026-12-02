// SwiftUI compatibility runtime: MatchedGeometry.
import AppKit

private struct NativeMatchedTransaction {
    let generation: UInt64
    let animation: Animation
}

private final class NativeMatchedTransactionBox: NSObject {
    let transaction: NativeMatchedTransaction

    init(_ transaction: NativeMatchedTransaction) { self.transaction = transaction }
}

private enum NativeMatchedAnimationScope {
    private static let key = "org.pomlet.SwiftUI.matchedAnimationTransaction"
    private static let generationLock = NSLock()
    static var generation: UInt64 = 0

    static var current: NativeMatchedTransaction? {
        get { (Thread.current.threadDictionary[key] as? NativeMatchedTransactionBox)?.transaction }
        set {
            if let newValue { Thread.current.threadDictionary[key] = NativeMatchedTransactionBox(newValue) }
            else { Thread.current.threadDictionary.removeObject(forKey: key) }
        }
    }

    static func withAnimation<Result>(_ animation: Animation?, _ body: () throws -> Result) rethrows -> Result {
        let previous = current
        generationLock.lock()
        generation &+= 1
        let nextGeneration = generation
        generationLock.unlock()

        current = animation.map { NativeMatchedTransaction(generation: nextGeneration, animation: $0) }
        defer { current = previous }
        return try body()
    }
}

public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
    try NativeMatchedAnimationScope.withAnimation(animation, body)
}

extension _AnimationModifier: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeMatchedAnimationContent(content: content, modifier: self)
    }
}

private struct NativeMatchedAnimationContent<Content: View, Value: Equatable>: NSViewControllerRepresentable {
    let content: Content
    let modifier: _AnimationModifier<Value>

    func makeNSViewController(context: Context) -> NativeMatchedAnimationController<Content, Value> { NativeMatchedAnimationController() }
    func updateNSViewController(_ controller: NativeMatchedAnimationController<Content, Value>, context: Context) {
        controller.configure(content: content, modifier: modifier)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeMatchedAnimationController<Content, Value>, context: Context) -> CGSize? {
        controller.measurePrimary(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeMatchedAnimationController<Content, Value>, coordinator: Void) { controller.removeLayers() }
}

@MainActor private final class NativeMatchedAnimationController<Content: View, Value: Equatable>: NativeLayersController {
    private var value: Value?
    private var hasValue = false

    func configure(content: Content, modifier: _AnimationModifier<Value>) {
        let changed = hasValue && value != modifier.value
        value = modifier.value
        hasValue = true
        if changed {
            NativeMatchedAnimationScope.withAnimation(modifier.animation) {
                update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
            }
        } else {
            update(primary: content, secondary: EmptyView(), isOverlay: false, alignment: .center)
        }
    }
}

private func nativeMatchedProgress(_ elapsed: Double, curve: UInt8) -> CGFloat {
    let x = max(0, min(1, elapsed))
    if curve == 3 { return CGFloat(x) }
    let firstX = curve == 2 ? 0.0 : 0.42
    let secondX = curve == 1 ? 1.0 : 0.58
    // Invert cubic x(t), then evaluate cubic y(t) for the SDK easing controls.
    var low = 0.0, high = 1.0
    for _ in 0..<24 {
        let t = (low + high) / 2
        let inverse = 1 - t
        let value = 3 * inverse * inverse * t * firstX + 3 * inverse * t * t * secondX + t * t * t
        if value < x { low = t } else { high = t }
    }
    let t = (low + high) / 2
    return CGFloat(3 * (1 - t) * t * t + t * t * t)
}

@frozen public struct MatchedGeometryProperties: OptionSet {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let position = Self(rawValue: 1)
    public static let size = Self(rawValue: 2)
    public static let frame: Self = [.position, .size]
}

@frozen public struct _MatchedGeometryEffect<ID: Hashable>: ViewModifier {
    public var id: ID
    public var namespace: Namespace.ID
    public var args: (properties: MatchedGeometryProperties, anchor: UnitPoint, isSource: Bool)

    public init(id: ID, namespace: Namespace.ID, properties: MatchedGeometryProperties, anchor: UnitPoint, isSource: Bool) {
        self.id = id
        self.namespace = namespace
        args = (properties, anchor, isSource)
    }
    public func body(content: _ViewModifier_Content<Self>) -> Never { fatalError() }
}

extension _MatchedGeometryEffect: HostedViewModifier {
    internal func hostingContent<Content: View>(_ content: Content) -> any View {
        NativeMatchedContent(content: content, effect: self)
    }
}

public extension View {
    nonisolated func matchedGeometryEffect<ID: Hashable>(id: ID, in namespace: Namespace.ID, properties: MatchedGeometryProperties = .frame, anchor: UnitPoint = .center, isSource: Bool = true) -> some View {
        modifier(_MatchedGeometryEffect(id: id, namespace: namespace, properties: properties, anchor: anchor, isSource: isSource))
    }
}

private struct NativeMatchedKey: Hashable {
    let namespace: Namespace.ID
    let id: AnyHashable
}

@MainActor private protocol NativeMatchedMember: AnyObject {
    var matchedView: NSView { get }
    var matchedAnchor: UnitPoint { get }
    var matchedSource: Bool { get }
    var matchedTransaction: NativeMatchedTransaction? { get }
    func placeMatched(source: (frame: CGRect, anchor: CGPoint)?, transaction: NativeMatchedTransaction?)
}

@MainActor private final class NativeMatchedWeakMember {
    weak var value: (any NativeMatchedMember)?
    init(_ value: any NativeMatchedMember) { self.value = value }
}

@MainActor private final class NativeMatchedAncestor {
    weak var view: NSView?
    let originalPostsFrameChanges: Bool
    init(_ view: NSView) {
        self.view = view
        originalPostsFrameChanges = view.postsFrameChangedNotifications
        view.postsFrameChangedNotifications = true
    }
    func restore() { view?.postsFrameChangedNotifications = originalPostsFrameChanges }
}

@MainActor private final class NativeMatchedRegistry: NSObject {
    weak var window: NSWindow?
    private var groups: [NativeMatchedKey: [NativeMatchedWeakMember]] = [:]
    private var updating: Set<NativeMatchedKey> = []
    private var ancestors: [ObjectIdentifier: NativeMatchedAncestor] = [:]
    private var pending: Set<NativeMatchedKey> = []
    private var pendingTransactions: [NativeMatchedKey: NativeMatchedTransaction] = [:]

    init(window: NSWindow) {
        self.window = window
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(ancestorChanged(_:)), name: NSView.frameDidChangeNotification, object:nil)
    }
    deinit {
        NotificationCenter.default.removeObserver(self)
        let retainedAncestors = Array(ancestors.values)
        DispatchQueue.main.async { for ancestor in retainedAncestors { ancestor.restore() } }
    }
    private func updateAncestors() {
        var required: [ObjectIdentifier: NSView] = [:]
        for member in groups.values.flatMap({ $0 }).compactMap(\.value) {
            var view: NSView? = member.matchedView
            while let ancestor = view, ancestor.window === window {
                required[ObjectIdentifier(ancestor)] = ancestor
                view = ancestor.superview
            }
        }
        // The union supplies shared ownership across members and namespaces.
        // A view's flag is restored only after the last interested member leaves.
        for identity in Array(ancestors.keys) where required[identity] == nil {
            ancestors.removeValue(forKey:identity)?.restore()
        }
        for (identity, view) in required where ancestors[identity] == nil {
            ancestors[identity] = NativeMatchedAncestor(view)
        }
    }
    @objc private func ancestorChanged(_ notification: Notification) {
        guard let changed = notification.object as? NSView, ancestors[ObjectIdentifier(changed)] != nil else { return }
        for (key, members) in groups {
            let affected = members.compactMap(\.value).contains { member in
                var view: NSView? = member.matchedView
                while let ancestor = view {
                    if ancestor === changed { return true }
                    view = ancestor.superview
                }
                return false
            }
            if affected { requestRefresh(key) }
        }
    }

    func register(_ member: any NativeMatchedMember, key: NativeMatchedKey) {
        var members = groups[key] ?? []
        members.removeAll { $0.value == nil }
        if !members.contains(where: { $0.value === member }) { members.append(NativeMatchedWeakMember(member)) }
        groups[key] = members
        updateAncestors()
        requestRefresh(key)
    }
    func remove(_ member: any NativeMatchedMember, key: NativeMatchedKey) {
        guard var members = groups[key] else { return }
        members.removeAll { $0.value == nil || $0.value === member }
        if members.isEmpty { groups.removeValue(forKey: key) }
        else { groups[key] = members; refresh(key) }
        updateAncestors()
    }
    func prune(_ key: NativeMatchedKey) {
        guard var members = groups[key] else { return }
        members.removeAll { $0.value == nil }
        if members.isEmpty { groups.removeValue(forKey:key) }
        else { groups[key] = members; refresh(key) }
        updateAncestors()
    }
    func requestRefresh(_ key: NativeMatchedKey) {
        guard !updating.contains(key) else { return }
        let transaction = (groups[key] ?? []).compactMap(\.value).compactMap(\.matchedTransaction).first
        if let transaction { pendingTransactions[key] = transaction }
        refresh(key, transaction: transaction)
        guard pending.insert(key).inserted else { return }
        // Ancestor layout can relocate an unchanged member frame. Reconcile after
        // the synchronous layout pass, retaining the initiating transaction.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pending.remove(key)
            let transaction = self.pendingTransactions.removeValue(forKey:key)
            self.refresh(key, transaction:transaction)
        }
    }
    func refresh(_ key: NativeMatchedKey, transaction: NativeMatchedTransaction? = nil) {
        guard !updating.contains(key) else { return }
        updating.insert(key)
        defer { updating.remove(key) }
        let members = (groups[key] ?? []).compactMap(\.value)
        let source = members.first { $0.matchedSource && $0.matchedView.window === window }
        var reference: (frame: CGRect, anchor: CGPoint)?
        if let source {
            let view = source.matchedView
            let bounds = view.bounds
            let local = CGPoint(x: bounds.minX + bounds.width * source.matchedAnchor.x, y: bounds.minY + bounds.height * source.matchedAnchor.y)
            reference = (view.convert(bounds, to: nil), view.convert(local, to: nil))
        }
        for member in members {
            member.placeMatched(source: member.matchedSource ? nil : reference, transaction: transaction ?? source?.matchedTransaction)
        }
    }
}

private final class NativeMatchedLifetime {
    weak var registry: NativeMatchedRegistry?
    let key: NativeMatchedKey
    init(registry: NativeMatchedRegistry, key: NativeMatchedKey) { self.registry = registry;self.key = key }
    deinit {
        DispatchQueue.main.async { [weak registry = registry, key] in registry?.prune(key) }
    }
}

private var nativeMatchedRegistryKey: UInt8 = 0

@MainActor private func nativeMatchedRegistry(_ window: NSWindow) -> NativeMatchedRegistry {
    if let existing = objc_getAssociatedObject(window, &nativeMatchedRegistryKey) as? NativeMatchedRegistry { return existing }
    let registry = NativeMatchedRegistry(window: window)
    objc_setAssociatedObject(window, &nativeMatchedRegistryKey, registry, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    return registry
}

private struct NativeMatchedContent<Content: View, ID: Hashable>: NSViewControllerRepresentable {
    let content: Content
    let effect: _MatchedGeometryEffect<ID>

    func makeNSViewController(context: Context) -> NativeMatchedController<Content, ID> { NativeMatchedController() }
    func updateNSViewController(_ controller: NativeMatchedController<Content, ID>, context: Context) {
        controller.configure(content: content, effect: effect)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsViewController controller: NativeMatchedController<Content, ID>, context: Context) -> CGSize? {
        controller.measurePrimary(proposal)
    }
    static func dismantleNSViewController(_ controller: NativeMatchedController<Content, ID>, coordinator: Void) {
        controller.stopMatching()
        controller.removeLayers()
    }
}

@MainActor private final class NativeMatchedSurface: LayerContainer {
    var geometryChanged: (() -> Void)?
    override var isFlipped: Bool { true }
    override var frame: NSRect { didSet { geometryChanged?() } }
}

@MainActor private final class NativeMatchedTimerTarget: NSObject {
    var fireAction: (() -> Void)?
    @objc func fire(_ timer: Timer) { fireAction?() }
}

@MainActor private final class NativeMatchedController<Content: View, ID: Hashable>: NativeLayersController, NativeMatchedMember {
    private var effect: _MatchedGeometryEffect<ID>?
    private var registry: NativeMatchedRegistry?
    private var key: NativeMatchedKey?
    private var lifetime: NativeMatchedLifetime?
    private(set) var matchedTransaction: NativeMatchedTransaction?
    private var timer: Timer?
    private var timerTarget: NativeMatchedTimerTarget?
    private var animationStart: TimeInterval = 0
    private var animationFrom = CGRect.zero
    private var animationTarget = CGRect.zero
    private var activeAnimation: Animation?
    private var placed = false
    private var presentedWindowFrame: CGRect?

    var matchedView: NSView { view }
    var matchedAnchor: UnitPoint { effect?.args.anchor ?? .center }
    var matchedSource: Bool { effect?.args.isSource ?? true }

    override func makeContainer() -> LayerContainer { NativeMatchedSurface(frame: CGRect(x:0,y:0,width:640,height:480)) }
    override func loadView() {
        super.loadView()
        windowChanged = { [weak self] _ in self?.updateRegistration() }
        (view as! NativeMatchedSurface).geometryChanged = { [weak self] in self?.refreshGeometry() }
    }
    func configure(content: Content, effect: _MatchedGeometryEffect<ID>) {
        let newKey = NativeMatchedKey(namespace: effect.namespace, id: AnyHashable(effect.id))
        if key != newKey { stopMatching(); key = newKey }
        self.effect = effect
        matchedTransaction = NativeMatchedAnimationScope.current
        if let generation = matchedTransaction?.generation {
            DispatchQueue.main.async { [weak self] in
                if self?.matchedTransaction?.generation == generation { self?.matchedTransaction = nil }
            }
        }
        let presentation = placed && !effect.args.isSource ? view.subviews.first?.frame : nil
        update(primary:content,secondary:EmptyView(),isOverlay:false,alignment:.center)
        if let presentation { view.subviews.first?.frame = presentation }
        updateRegistration()
    }
    private func updateRegistration() {
        guard let key, let window = view.window else {
            if let registry, let key { registry.remove(self, key:key) }
            registry = nil
            lifetime = nil
            placeMatched(source:nil, transaction:nil)
            return
        }
        let current = nativeMatchedRegistry(window)
        if registry !== current {
            registry?.remove(self,key:key)
            registry = current
            lifetime = NativeMatchedLifetime(registry:current,key:key)
        }
        current.register(self,key:key)
    }
    private func refreshGeometry() {
        if let registry, let key { registry.requestRefresh(key) }
        else { placeMatched(source:nil, transaction:nil) }
    }
    func placeMatched(source: (frame: CGRect, anchor: CGPoint)?, transaction: NativeMatchedTransaction?) {
        guard let child = view.subviews.first, let effect else { return }
        let bounds = view.bounds
        guard let source else { cancelAnimation(); child.frame = bounds; presentedWindowFrame = view.window == nil ? nil : view.convert(bounds,to:nil); placed = true; return }
        let sourceRect = view.convert(source.frame, from:nil)
        let properties = effect.args.properties
        let size = properties.contains(.size) ? sourceRect.size : bounds.size
        let anchor = effect.args.anchor
        let reference: CGPoint
        if properties.contains(.position) { reference = view.convert(source.anchor,from:nil) }
        else { reference = CGPoint(x:bounds.minX + size.width * anchor.x,y:bounds.minY + size.height * anchor.y) }
        let target = CGRect(x:reference.x - size.width * anchor.x,y:reference.y - size.height * anchor.y,width:size.width,height:size.height)
        let windowTarget = view.convert(target,to:nil)
        if activeAnimation != nil && animationTarget == windowTarget {
            if let presentedWindowFrame { child.frame = view.convert(presentedWindowFrame,from:nil) }
            return
        }
        let animation = (matchedTransaction ?? transaction)?.animation
        if placed, let animation, animation.box.duration.isFinite, animation.box.duration > 0, child.frame != target, view.window != nil {
            cancelAnimation()
            animationFrom = presentedWindowFrame ?? view.convert(child.frame,to:nil)
            child.frame = view.convert(animationFrom,from:nil)
            animationTarget = windowTarget
            animationStart = Date.timeIntervalSinceReferenceDate
            activeAnimation = animation
            let timerTarget = NativeMatchedTimerTarget()
            timerTarget.fireAction = { [weak self] in self?.advanceAnimation() }
            self.timerTarget = timerTarget
            let timer = Timer(timeInterval: 1.0 / 60, target: timerTarget, selector: #selector(NativeMatchedTimerTarget.fire(_:)), userInfo: nil, repeats: true)
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        } else {
            cancelAnimation()
            child.frame = target
            presentedWindowFrame = windowTarget
        }
        placed = true
    }
    private func advanceAnimation() {
        guard let animation = activeAnimation, let child = view.subviews.first, view.window != nil else { cancelAnimation(); return }
        let elapsed = (Date.timeIntervalSinceReferenceDate - animationStart) / animation.box.duration
        if elapsed >= 1 { child.frame = view.convert(animationTarget,from:nil); presentedWindowFrame = animationTarget; cancelAnimation(); return }
        let t = nativeMatchedProgress(elapsed, curve: animation.box.curve)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * t }
        let frame = CGRect(x: mix(animationFrom.minX, animationTarget.minX), y: mix(animationFrom.minY, animationTarget.minY), width: mix(animationFrom.width, animationTarget.width), height: mix(animationFrom.height, animationTarget.height))
        child.frame = view.convert(frame,from:nil)
        presentedWindowFrame = frame
    }
    private func cancelAnimation() {
        timer?.invalidate()
        timer = nil
        timerTarget = nil
        activeAnimation = nil
    }
    deinit { timer?.invalidate() }
    func stopMatching() {
        placeMatched(source:nil, transaction:nil)
        if let registry, let key { registry.remove(self,key:key) }
        registry = nil
        lifetime = nil
        key = nil
        effect = nil
        matchedTransaction = nil
        placed = false
        presentedWindowFrame = nil
    }
}
