import SwiftUI
import AppKit
import Foundation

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
        var adapterDate: Date?
        let adapterHost = NSHostingController(rootView:TimelineView(AnimationTimelineSchedule(paused:true)) { (context:TimelineViewDefaultContext) in
            adapterDate = context.date
            return Text(verbatim:"default context")
        })
        _ = adapterHost.view
        adapterHost.view.layoutSubtreeIfNeeded()
        precondition(adapterDate != nil)
        print("Timeline entries layout mount detach delayed animation custom backlog paused PASS")
    }
}
