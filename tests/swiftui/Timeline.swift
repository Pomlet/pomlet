@testable import SwiftUI
import AppKit
import Foundation

final class TimelineOwner {}

final class Dates {
    var values: [Date] = []
}

struct BacklogSchedule: TimelineSchedule {
    let dates: [Date]

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> [Date] { dates }
}

struct ReusedAnimationEntriesSchedule: TimelineSchedule {
    let origin: Date

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnimationTimelineSchedule.Entries {
        AnimationTimelineSchedule(minimumInterval: 0.025).entries(from: origin, mode: mode)
    }
}

@main struct TimelineProbe {
    @MainActor static func main() {
        _ = NSApplication.shared
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        for interval: Double? in [nil, 0, 0.025, 0.1, -1] {
            for paused in [false, true] {
                for mode: TimelineScheduleMode in [.normal, .lowFrequency] {
                    var entries = AnimationTimelineSchedule(minimumInterval: interval, paused: paused).entries(from: start, mode: mode)
                    for index in 0..<4 {
                        let value = entries.next()
                        if paused || mode == .lowFrequency { precondition(value == nil) }
                        else {
                            let expected = Double(index) * (interval ?? 1.0 / 120)
                            precondition(abs(value!.timeIntervalSinceReferenceDate - 1000 - expected) < 1e-8)
                        }
                    }
                }
            }
        }
        var minutes = EveryMinuteTimelineSchedule().entries(from: Date(timeIntervalSinceReferenceDate: 1001), mode: .normal)
        precondition(minutes.next()!.timeIntervalSinceReferenceDate == 960)
        precondition(minutes.next()!.timeIntervalSinceReferenceDate == 1020)
        precondition(MemoryLayout<AnimationTimelineSchedule>.size == 9)
        precondition(MemoryLayout<AnimationTimelineSchedule.Entries>.size == 17)
        precondition(MemoryLayout<TimelineView<AnimationTimelineSchedule, Text>>.size == 32)
        precondition(MemoryLayout<TimelineView<AnimationTimelineSchedule, Text>.Context>.size == 9)
        typealias Cadence = TimelineView<AnimationTimelineSchedule, Text>.Context.Cadence
        precondition(Cadence.live < .seconds && Cadence.seconds < .minutes)

        // Coalescing preserves phase without walking the missed entries.
        for interval in [0.025, 0.1, 1.0 / 120] {
            var entries = AnimationTimelineSchedule(minimumInterval: interval).entries(from: start, mode: .normal)
            let pending = entries.next()!
            let delayed = start.addingTimeInterval(100_000 * interval + interval / 3)
            let selected = entries.coalescing(pending, through: delayed)
            precondition(abs(selected.timeIntervalSince(start) / interval - 100_000) < 1e-7)
            precondition(selected <= delayed)
            precondition(abs(entries.next()!.timeIntervalSince(selected) - interval) < 1e-8)
        }
        for interval in [0, -1, .infinity, -.infinity, .nan, Double.leastNonzeroMagnitude] {
            var entries = AnimationTimelineSchedule(minimumInterval: interval).entries(from: start, mode: .normal)
            let pending = entries.next()!
            let following = entries.date
            precondition(entries.coalescing(pending, through: start.addingTimeInterval(1000)) == pending)
            if following.timeIntervalSinceReferenceDate.isNaN {
                precondition(entries.date.timeIntervalSinceReferenceDate.isNaN)
            } else { precondition(entries.date == following) }
        }
        var pausedEntries = AnimationTimelineSchedule(minimumInterval: 0.025, paused: true).entries(from: start, mode: .normal)
        precondition(pausedEntries.coalescing(start, through: start.addingTimeInterval(1000)) == start)
        precondition(pausedEntries.next() == nil)
        var futureEntries = AnimationTimelineSchedule(minimumInterval: 0.025).entries(from: start, mode: .normal)
        let future = futureEntries.next()!
        precondition(futureEntries.coalescing(future, through: start.addingTimeInterval(-1)) == future)
        precondition(futureEntries.next() == start.addingTimeInterval(0.025))

        let dates = Dates()
        let schedule = AnimationTimelineSchedule(minimumInterval: 0.04)
        let host = NSHostingController(rootView: TimelineView(schedule) { (context: TimelineView<AnimationTimelineSchedule, Text>.Context) in
            dates.values.append(context.date)
            precondition(context.cadence == .live)
            return Text(verbatim: String(context.date.timeIntervalSinceReferenceDate))
        })
        host.view.frame = CGRect(x: 0, y: 0, width: 240, height: 40)
        host.view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        let detached = dates.values.count
        precondition(detached == 1)
        let window = NSWindow(contentRect: host.view.frame, styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host.view
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.20))
        precondition(dates.values.count >= detached + 3)
        precondition(dates.values.last! > dates.values.first!)
        func labels(_ view: NSView) -> [String] {
            if let field = view as? NSTextField { return [field.stringValue] }
            return view.subviews.flatMap(labels)
        }
        precondition(labels(host.view).contains(String(dates.values.last!.timeIntervalSinceReferenceDate)))
        window.contentView = NSView(frame: .zero)
        let stopped = dates.values.count
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        precondition(dates.values.count == stopped)
        window.close()

        // A delayed runloop must render the current animation frame, not replay debt.
        var overdueLags: [TimeInterval] = []
        var animationDates: [Date] = []
        let overdueHost = NSHostingController(rootView: TimelineView(AnimationTimelineSchedule(minimumInterval: 0.025)) { (context: TimelineView<AnimationTimelineSchedule, Text>.Context) in
            animationDates.append(context.date)
            overdueLags.append(Date().timeIntervalSince(context.date))
            return Text(verbatim: "delayed animation")
        })
        let overdueWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 40), styleMask: [], backing: .buffered, defer: false)
        overdueWindow.isReleasedWhenClosed = false
        overdueWindow.contentView = overdueHost.view
        let beforeDelay = animationDates.count
        Thread.sleep(forTimeInterval: 0.30)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        precondition(animationDates.count > beforeDelay)
        precondition(overdueLags[beforeDelay] >= 0 && overdueLags[beforeDelay] < 0.075)
        precondition(animationDates[beforeDelay] > animationDates[beforeDelay - 1].addingTimeInterval(0.20))
        overdueWindow.contentView = NSView(frame: .zero)
        overdueWindow.close()

        // A custom schedule's entries are data: retain every overdue entry in order.
        let origin = Date()
        let expectedDates = (0..<4).map { origin.addingTimeInterval(Double($0) * 0.01) }
        var customDates: [Date] = []
        let backlogHost = NSHostingController(rootView: TimelineView(BacklogSchedule(dates: expectedDates)) { (context: TimelineView<BacklogSchedule, Text>.Context) in
            customDates.append(context.date)
            return Text(verbatim: "custom backlog")
        })
        let backlogWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 40), styleMask: [], backing: .buffered, defer: false)
        backlogWindow.isReleasedWhenClosed = false
        backlogWindow.contentView = backlogHost.view
        Thread.sleep(forTimeInterval: 0.15)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
        precondition(customDates == expectedDates)
        backlogWindow.contentView = NSView(frame: .zero)
        backlogWindow.close()

        // A custom schedule can reuse animation's iterator without opting into coalescing.
        let reusedOrigin = Date()
        var reusedDates: [Date] = []
        let reusedHost = NSHostingController(rootView: TimelineView(ReusedAnimationEntriesSchedule(origin: reusedOrigin)) { (context: TimelineView<ReusedAnimationEntriesSchedule, Text>.Context) in
            reusedDates.append(context.date)
            return Text(verbatim: "custom animation entries")
        })
        let reusedWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 40), styleMask: [], backing: .buffered, defer: false)
        reusedWindow.isReleasedWhenClosed = false
        reusedWindow.contentView = reusedHost.view
        let beforeReusedDelay = reusedDates.count
        Thread.sleep(forTimeInterval: 0.15)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.08))
        precondition(reusedDates.count > beforeReusedDelay)
        precondition(reusedDates[beforeReusedDelay] == reusedOrigin.addingTimeInterval(0.025))
        reusedWindow.contentView = NSView(frame: .zero)
        reusedWindow.close()

        let pausedDates = Dates()
        let pausedHost = NSHostingController(rootView: TimelineView(AnimationTimelineSchedule(paused: true)) { (context: TimelineView<AnimationTimelineSchedule, Text>.Context) in
            pausedDates.values.append(context.date)
            return Text(verbatim: "paused")
        })
        let pausedWindow = NSWindow(contentRect: CGRect(x: 0,y: 0,width: 120,height: 40), styleMask: [], backing: .buffered, defer: false)
        pausedWindow.isReleasedWhenClosed = false
        pausedWindow.contentView = pausedHost.view
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
        precondition(pausedDates.values.count == 1)
        pausedWindow.contentView = NSView(frame: .zero)
        pausedWindow.close()

        // A mounted animation timeline renders once per frame of its screen, not for every 1/120 s entry.
        var frames = 0
        let frameHost = NSHostingController(rootView: TimelineView(.animation) { (_: TimelineView<AnimationTimelineSchedule, Text>.Context) in
            frames += 1
            return Text(verbatim: "frames")
        })
        let frameWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 40), styleMask: [], backing: .buffered, defer: false)
        frameWindow.isReleasedWhenClosed = false
        frameWindow.contentView = frameHost.view
        let framesBefore = frames
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        let frameRate = Double((frameWindow.screen ?? NSScreen.main)?.maximumFramesPerSecond ?? 60)
        let rendered = Double(frames - framesBefore)
        print("Timeline animation renders \(rendered) in 0.5 s at \(frameRate) frames per second")
        precondition(rendered >= 5 && rendered <= 0.5 * frameRate + 2)
        frameWindow.contentView = NSView(frame: .zero)
        frameWindow.close()
        let controller = NativeTimelineController<AnimationTimelineSchedule, Text>()
        let reentrantWindow = NSWindow(contentRect: CGRect(x:0,y:0,width:120,height:40),styleMask:[],backing:.buffered,defer:false)
        reentrantWindow.isReleasedWhenClosed = false
        reentrantWindow.contentView = controller.view
        var builds = 0
        controller.configure(schedule:AnimationTimelineSchedule(minimumInterval:0.02)) { [weak controller] _ in
            builds += 1
            if builds == 2 {
                controller?.configure(schedule:AnimationTimelineSchedule(paused:true)) { _ in Text(verbatim:"replacement") }
            }
            return Text(verbatim:"stale")
        }
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.08))
        precondition(builds == 2)
        precondition(labels(controller.view).contains("replacement"))
        precondition(!labels(controller.view).contains("stale"))
        reentrantWindow.contentView = NSView(frame: .zero)
        controller.stopTimeline()
        controller.removeLayers()
        reentrantWindow.close()

        let stable = NativeTimelineController<AnimationTimelineSchedule, Text>()
        let stableWindow = NSWindow(contentRect:CGRect(x:0,y:0,width:120,height:40),styleMask:[],backing:.buffered,defer:false)
        stableWindow.isReleasedWhenClosed = false
        stableWindow.contentView = stable.view
        let stableSchedule = AnimationTimelineSchedule(minimumInterval:0.03)
        var stableDates: [Date] = []
        stable.configure(schedule:stableSchedule) { context in stableDates.append(context.date);return Text(verbatim:"first") }
        let pending = stable.pendingDate
        stable.configure(schedule:stableSchedule) { context in stableDates.append(context.date);return Text(verbatim:"second") }
        precondition(stable.pendingDate == pending)
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.10))
        precondition(stableDates.count >= 4)
        precondition(labels(stable.view).contains("second"))
        stable.stopTimeline()
        stable.removeLayers()
        let stoppedBuilds = stableDates.count
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.06))
        precondition(stableDates.count == stoppedBuilds)
        stableWindow.contentView = NSView(frame: .zero)
        stableWindow.close()

        let stoppedController = NativeTimelineController<AnimationTimelineSchedule, Text>()
        let stopWindow = NSWindow(contentRect:CGRect(x:0,y:0,width:120,height:40),styleMask:[],backing:.buffered,defer:false)
        stopWindow.isReleasedWhenClosed = false
        stopWindow.contentView = stoppedController.view
        var stopBuilds = 0
        stoppedController.configure(schedule:AnimationTimelineSchedule(minimumInterval:0.02)) { [weak stoppedController] _ in
            stopBuilds += 1
            if stopBuilds == 2 { stoppedController?.stopTimeline();stoppedController?.removeLayers() }
            return Text(verbatim:"must not remount after stop")
        }
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.08))
        precondition(stopBuilds == 2)
        precondition(stoppedController.view.subviews.isEmpty)
        precondition(stoppedController.timer == nil)
        stopWindow.contentView = NSView(frame: .zero)
        stopWindow.close()
        weak var releasedController: NativeTimelineController<AnimationTimelineSchedule,Text>?
        autoreleasepool {
        let arcWindow = NSWindow(contentRect:CGRect(x:0,y:0,width:120,height:40),styleMask:[],backing:.buffered,defer:false)
        arcWindow.isReleasedWhenClosed = false
        var arcController: NativeTimelineController<AnimationTimelineSchedule,Text>? = NativeTimelineController()
        releasedController = arcController
        weak var releasedOwner: TimelineOwner?
        arcWindow.contentView = arcController!.view
        do {
            let owner = TimelineOwner()
            releasedOwner = owner
            arcController!.configure(schedule:AnimationTimelineSchedule(minimumInterval:0.03)) { [owner] _ in
                withExtendedLifetime(owner) {}
                return Text(verbatim:"retained")
            }
        }
        precondition(releasedOwner != nil)
        precondition(arcController!.timer != nil)
        arcController!.stopTimeline()
        arcController!.removeLayers()
        precondition(releasedOwner == nil)
        arcWindow.contentView = NSView(frame: .zero)
        arcController = nil
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.04))
        arcWindow.close()
        }
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.04))
        precondition(releasedController == nil)
        print("Timeline entries layout mount detach delayed animation custom backlog paused reentrancy ARC PASS")
    }
}
