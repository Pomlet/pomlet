// SwiftUI compatibility runtime: key press sets and image scale.
import AppKit

public extension View {
    // Pomlet does not yet route key events to these handlers; the view shows unchanged.
    nonisolated func onKeyPress(keys: Set<KeyEquivalent>, phases: KeyPress.Phases = [.down, .repeat],
                                action: @escaping (KeyPress) -> KeyPress.Result) -> some View { self }

    nonisolated func imageScale(_ scale: Image.Scale) -> some View { self }
}
