# Animation group overload

`NSAnimationContext.runAnimationGroup:` forwards the original changes block to
`runAnimationGroup:completionHandler:` with a nil completion handler. The SDK
fixture checks one call with a nonnil context; the Darling subclass gate proves
actual forwarding to the existing two-argument method with nil completion.
The original missing-selector baseline fails; native SDK and candidate SDK/owned
controls pass. Existing immediate execution, duration and grouping limitations
remain unchanged; this overload does not implement animation timing or grouping.

`allowsImplicitAnimation` now stores a BOOL on each context. Genuine SDK controls
measure a default of NO and verify YES/NO toggling in both callback overloads;
Darling SDK and local-header controls pass the same checks. This stores the
requested state; it does not add implicit animation effects or change the
existing timing/grouping limitations.
