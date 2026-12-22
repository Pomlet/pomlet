# Hosting trace lookup cost

A window resize stack sample entered `NSProcessInfo.environment` from
`nativeControllerContent`. Every recursive hosting visit copied the complete
environment dictionary to inspect `POMLET_SWIFTUI_TRACE_HOSTS`, even when tracing
was disabled.

The lookup uses `getenv`, as the other SwiftUI diagnostic paths already do.
Only a present value is converted to a Swift string. The exact `"1"` check and
per-visit lookup are preserved, so this does not freeze the debug setting at
startup or alter hosting decisions.

A public SDK benchmark that updates a padded text hosting root 1,000 times after
20 warmup updates used about 33% less CPU time than the dictionary copy. This
measures hosting updates, not resize latency or idle CPU.

The existing `ScaleDamage` SDK regression (`tests/swiftui-shared/ScaleDamage.swift`)
passes with tracing enabled and emits host trace lines; with tracing disabled none
are emitted. Provider exports are unchanged. Repeated alpha-mask clipping remains
a separate resize cost.
