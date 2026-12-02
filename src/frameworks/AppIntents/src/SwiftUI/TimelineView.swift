// SwiftUI compatibility runtime: TimelineView.
import AppKit

public protocol TimelineSchedule {
    typealias Mode = TimelineScheduleMode
    associatedtype Entries: Sequence where Entries.Element == Date
    func entries(from startDate: Date, mode: Mode) -> Entries
}

public enum TimelineScheduleMode: Hashable, Sendable {
    case normal
    case lowFrequency
}

public struct AnimationTimelineSchedule: TimelineSchedule, Sendable {
    fileprivate let interval: Double
    fileprivate let paused: Bool

    public init(minimumInterval: Double? = nil, paused: Bool = false) {
        interval = minimumInterval ?? 1.0 / 120
        self.paused = paused
    }
    public func entries(from start: Date, mode: TimelineScheduleMode) -> Entries {
        Entries(date: start, interval: interval, paused: paused || mode == .lowFrequency)
    }
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        fileprivate var date: Date
        fileprivate let interval: Double
        fileprivate let paused: Bool

        public mutating func next() -> Date? {
            guard !paused else { return nil }
            let result = date
            date.addTimeInterval(interval)
            return result
        }

        fileprivate mutating func coalescing(_ pending: Date, through now: Date) -> Date {
            guard !paused, interval > 0, interval.isFinite else { return pending }
            let elapsed = now.timeIntervalSince(pending)
            guard elapsed.isFinite, elapsed >= interval else { return pending }

            let skipped = floor(elapsed / interval)
            guard skipped.isFinite else { return pending }
            var current = pending.addingTimeInterval(skipped * interval)
            // Rounding must never select a date later than the callback's clock.
            if current > now { current = pending.addingTimeInterval((skipped - 1) * interval) }
            let following = current.addingTimeInterval(interval)
            guard current >= pending, current <= now, following > current,
                  following.timeIntervalSinceReferenceDate.isFinite else { return pending }

            date = following
            return current
        }
    }
}

public extension TimelineSchedule where Self == AnimationTimelineSchedule {
    static var animation: AnimationTimelineSchedule { .init() }
    static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> AnimationTimelineSchedule {
        .init(minimumInterval: minimumInterval, paused: paused)
    }
}

public struct EveryMinuteTimelineSchedule: TimelineSchedule, Sendable {
    public init() {}
    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        Entries(date: Date(timeIntervalSinceReferenceDate: floor(startDate.timeIntervalSinceReferenceDate / 60) * 60))
    }
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        fileprivate var date: Date
        public mutating func next() -> Date? {
            let result = date
            date.addTimeInterval(60)
            return result
        }
    }
}

public extension TimelineSchedule where Self == EveryMinuteTimelineSchedule {
    static var everyMinute: EveryMinuteTimelineSchedule { .init() }
}

public struct TimelineView<Schedule: TimelineSchedule, Content> {
    fileprivate let schedule: Schedule
    fileprivate let content: (Context) -> Content

    public struct Context {
        public enum Cadence: Comparable, Hashable, Sendable {
            case live
            case seconds
            case minutes

            public static func < (lhs: Self, rhs: Self) -> Bool {
                func level(_ value: Self) -> Int {
                    switch value { case .live: return 0; case .seconds: return 1; case .minutes: return 2 }
                }
                return level(lhs) < level(rhs)
            }
        }
        public let date: Date
        public let cadence: Cadence
    }
}

public typealias TimelineViewDefaultContext = TimelineView<EveryMinuteTimelineSchedule, Never>.Context

extension TimelineView: View where Content: View {
    public var body: Never { fatalError() }

    @_disfavoredOverload public nonisolated init(_ schedule: Schedule, content: @escaping (Context) -> Content) {
        self.schedule = schedule
        self.content = content
    }
    public nonisolated init(_ schedule: Schedule, content: @escaping (TimelineViewDefaultContext) -> Content) {
        self.schedule = schedule
        self.content = { context in
            let cadence: TimelineViewDefaultContext.Cadence
            switch context.cadence { case .live: cadence = .live; case .seconds: cadence = .seconds; case .minutes: cadence = .minutes }
            return content(TimelineViewDefaultContext(date: context.date, cadence: cadence))
        }
    }
}

extension TimelineView: HostingContent where Content: View {
    internal func hostingContents(in bounds: CGRect) -> [any View] { [NativeTimelineContent(schedule: schedule, content: content)] }
}

private struct NativeTimelineContent<Schedule: TimelineSchedule, Content: View>: NativeTransparentContent {
    let schedule: Schedule
    let content: (TimelineView<Schedule, Content>.Context) -> Content

    func makeNSViewController(context: Context) -> NativeTimelineController<Schedule, Content> { NativeTimelineController() }
    func updateNSViewController(_ controller: NativeTimelineController<Schedule, Content>, context: Context) {
        controller.configure(schedule: schedule, content: content)
    }
    static func dismantleNSViewController(_ controller: NativeTimelineController<Schedule, Content>, coordinator: Void) {
        controller.stopTimeline()
        controller.removeLayers()
    }
}

@MainActor private final class NativeTimelineTimerTarget: NSObject {
    var callback: (() -> Void)?
    @objc func fire(_ timer: Timer) { callback?() }
}

@MainActor private final class NativeTimelineController<Schedule: TimelineSchedule, Content: View>: NativeLayersController {
    private var schedule: Schedule?
    private var content: ((TimelineView<Schedule, Content>.Context) -> Content)?
    private var iterator: Schedule.Entries.Iterator?
    private var date: Date?
    private var timer: Timer?
    private var pendingDate: Date?
    private var target: NativeTimelineTimerTarget?
    private var generation: UInt = 0

    override func loadView() {
        super.loadView()
        windowChanged = { [weak self] mounted in self?.mountChanged(mounted) }
    }
    deinit { timer?.invalidate() }

    func configure(schedule: Schedule, content: @escaping (TimelineView<Schedule, Content>.Context) -> Content) {
        generation &+= 1
        let version = generation
        let unchanged: Bool
        if let old = self.schedule as? AnimationTimelineSchedule, let new = schedule as? AnimationTimelineSchedule {
            unchanged = old.interval == new.interval && old.paused == new.paused
        } else { unchanged = false }
        self.schedule = schedule
        self.content = content
        if unchanged, let date {
            let pending = pendingDate
            cancelTimer()
            render(date)
            if generation == version, view.window != nil { scheduleNext(pending) }
            return
        }
        cancelTimer()
        resetEntries()
        if generation == version, view.window != nil { scheduleNext() }
    }

    private func resetEntries(renderInitial: Bool = true) {
        guard let schedule else { return }
        let now = Date()
        iterator = schedule.entries(from: now, mode: .normal).makeIterator()
        let first = iterator?.next()
        if renderInitial { render(first ?? now) }
    }
    private func render(_ date: Date) {
        self.date = date
        guard let content else { return }
        let version = generation
        let child = NativeEnvironmentScope.withController(self) { content(.init(date: date, cadence: .live)) }
        guard generation == version else { return }
        update(primary: child, secondary: EmptyView(), isOverlay: false, alignment: .center)
    }
    private func mountChanged(_ mounted: Bool) {
        generation &+= 1
        cancelTimer()
        guard mounted, content != nil else { return }
        resetEntries(renderInitial: false)
        scheduleNext()
    }
    private func scheduleNext(_ scheduledDate: Date? = nil) {
        guard timer == nil, content != nil, view.window != nil, let next = scheduledDate ?? iterator?.next() else { return }
        pendingDate = next
        let delay = next.timeIntervalSinceNow
        // Non-increasing schedules must not create an unbounded immediate timer loop.
        var boundedDelay = delay > 0 && delay.isFinite ? delay : 1.0 / 120
        // An animation timeline renders once per frame of its screen, as with a display
        // link; the entries between frames are coalesced. Rendering every 1/120 s entry drew twice per frame
        // of a 60 Hz screen. Test: tests/swiftui/Timeline.swift
        if schedule is AnimationTimelineSchedule {
            let screen = view.window?.screen ?? NSScreen.main
            boundedDelay = max(boundedDelay, screen?.minimumRefreshInterval ?? 1.0 / 60)
        }
        let version = generation
        let target = NativeTimelineTimerTarget()
        target.callback = { [weak self] in
            guard let self, self.generation == version else { return }
            self.timer = nil
            self.pendingDate = nil
            self.target = nil
            guard self.view.window != nil, self.content != nil else { return }
            var current = next
            if self.schedule is AnimationTimelineSchedule,
               var entries = self.iterator as? AnimationTimelineSchedule.Entries {
                current = entries.coalescing(next, through: Date())
                self.iterator = entries as? Schedule.Entries.Iterator
            }
            self.render(current)
            guard self.generation == version else { return }
            self.scheduleNext()
        }
        let timer = Timer(timeInterval: boundedDelay, target: target, selector: #selector(NativeTimelineTimerTarget.fire(_:)), userInfo: nil, repeats: false)
        self.target = target
        self.timer = timer
        RunLoop.main.add(timer, forMode: .default)
        RunLoop.main.add(timer, forMode: .eventTracking)
        RunLoop.main.add(timer, forMode: .modalPanel)
    }
    private func cancelTimer() {
        timer?.invalidate()
        timer = nil
        pendingDate = nil
        target = nil
    }
    func stopTimeline() {
        generation &+= 1
        cancelTimer()
        iterator = nil
        content = nil
        schedule = nil
        date = nil
    }
}
