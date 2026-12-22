# Animation group overload

`NSAnimationContext.runAnimationGroup:` forwards the original changes block to
`runAnimationGroup:completionHandler:` with a nil completion handler.
`tests/appkit/AnimationGroup.m` checks one call with a nonnil context; its
Darling subclass gate proves forwarding to the existing two-argument method with
nil completion. A provider without the selector fails; native and Darling pass.
Existing immediate execution, duration and grouping limitations remain; this
overload does not implement animation timing or grouping.

`allowsImplicitAnimation` stores a BOOL on each context.
`tests/appkit/ImplicitAnimation.m` measures a native default of NO and verifies
YES/NO toggling in both callback overloads; Darling SDK and local-header builds
pass the same checks. This stores the requested state; it does not add implicit
animation effects or change the existing timing/grouping limitations.
