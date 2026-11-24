@testable import SwiftUI
import AppKit
import Combine

private final class Coordinator {}
private final class Counts {
    var made=0,updated=0,coordinators=0
    var first:Coordinator?
    var colors:[Color?]=[]
}
private struct Probe:NSViewControllerRepresentable {
    let counts:Counts
    func makeCoordinator()->Coordinator {counts.coordinators += 1;return Coordinator()}
    func makeNSViewController(context:Context)->NSViewController {
        counts.made += 1;counts.first=context.coordinator
        let c=NSViewController();c.view=NSView(frame:.zero);return c
    }
    func updateNSViewController(_ controller:NSViewController,context:Context) {
        precondition(context.coordinator===counts.first)
        counts.updated += 1;counts.colors.append(context.environment.foregroundColor)
    }
}
private struct QuietPublisher: Publisher {
    typealias Output=Int
    typealias Failure=Never
    func receive<S:Subscriber>(subscriber:S) where S.Input==Int,S.Failure==Never {}
}
private enum ExpectedFailure:Error {case sample}
@main private struct Main {
    @MainActor static func main() {
        _ = NSApplication.shared
        var red=EnvironmentValues();red.foregroundColor = .red
        var blue=EnvironmentValues();blue.foregroundColor = .blue
        precondition(NativeEnvironmentScope.current.foregroundColor==nil && !NativeEnvironmentScope.isActive)
        NativeEnvironmentScope.withValue(red) {
            precondition(NativeEnvironmentScope.current.foregroundColor==Color.red)
            NativeEnvironmentScope.withValue(blue) {precondition(NativeEnvironmentScope.current.foregroundColor==Color.blue)}
            precondition(NativeEnvironmentScope.current.foregroundColor==Color.red)
        }
        do {try NativeEnvironmentScope.withValue(red) {throw ExpectedFailure.sample}}
        catch {}
        precondition(NativeEnvironmentScope.current.foregroundColor==nil && !NativeEnvironmentScope.isActive)
        let counts=Counts()
        let mount=NativeEnvironmentScope.withValue(red) {HostedControllerMount(Probe(counts:counts))}
        mount.update(Probe(counts:counts))
        NativeEnvironmentScope.withValue(blue) {mount.update(Probe(counts:counts))}
        mount.update(Probe(counts:counts))
        precondition(counts.made==1 && counts.coordinators==1 && counts.updated==4)
        precondition(counts.colors[0]==Color.red && counts.colors[1]==Color.red && counts.colors[2]==Color.blue && counts.colors[3]==Color.blue)
        precondition(NativeEnvironmentScope.current.foregroundColor==nil)

        let timelineCounts=Counts()
        var builderColors:[Color?]=[]
        let timeline=NativeTimelineController<EveryMinuteTimelineSchedule,Probe>()
        NativeEnvironmentScope.bind(NativeEnvironmentSnapshot(blue),to:timeline)
        timeline.configure(schedule:EveryMinuteTimelineSchedule()) { _ in
            builderColors.append(NativeEnvironmentScope.current.foregroundColor)
            return Probe(counts:timelineCounts)
        }
        timeline.render(Date())
        precondition(builderColors.count==2 && builderColors.allSatisfy{$0==Color.blue})
        precondition(timelineCounts.made==1 && timelineCounts.coordinators==1 && timelineCounts.updated==2 && timelineCounts.colors.allSatisfy{$0==Color.blue})
        timeline.removeLayers()

        let subscriptionCounts=Counts()
        let subscription=NativeSubscriptionController<QuietPublisher>()
        NativeEnvironmentScope.bind(NativeEnvironmentSnapshot(red),to:subscription)
        subscription.update(Probe(counts:subscriptionCounts))
        subscription.update(Probe(counts:subscriptionCounts))
        precondition(subscriptionCounts.made==1 && subscriptionCounts.coordinators==1 && subscriptionCounts.updated==2 && subscriptionCounts.colors.allSatisfy{$0==Color.red})
        subscription.dismantle()

        weak var weakStorage:Color.Storage?
        var snapshot:NativeEnvironmentSnapshot?
        do {
            let color=Color(.sRGB,red:0.13,green:0.27,blue:0.42,opacity:1)
            weakStorage=color.storage
            var env=EnvironmentValues();env.foregroundColor=color
            snapshot=NativeEnvironmentSnapshot(env)
        }
        precondition(weakStorage != nil && snapshot != nil)
        snapshot=nil
        precondition(weakStorage == nil)
        precondition(NativeEnvironmentScope.current.foregroundColor==nil && !NativeEnvironmentScope.isActive)
        fputs("NATIVE ENVIRONMENT SCOPE MOUNT TIMELINE SUBSCRIPTION ARC PASS\n",stderr);fflush(stderr)
    }
}
