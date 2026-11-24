# Accessibility focus bindings

The Bool `accessibilityFocused` overload retains `AccessibilityFocusState<Bool>.Binding` in the existing nonfrozen accessibility attachment modifier. Its compiler-generated opaque descriptor matches the imported Word API; copied views preserve the displayed child and binding ownership.

The owned regression directly inspects the declared private modifier binding and verifies read/write forwarding, child copies/mounting and captured-owner cleanup. Both SDK and owned fixtures use a narrow `-disable-access-control` flag to populate the SDK-frozen nested Binding's declared `_binding` field with ordinary closure-backed `Binding` storage; no memory reinterpretation is used. The native SDK fixture otherwise exercises the public focus API and verifies unregistered focus-state setter behavior, layout, mounting and lifetime.

Backend accessibility focus graph registration and system event delivery remain pending. Mounting does not fabricate focus changes.
