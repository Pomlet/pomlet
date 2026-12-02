# Hosting trace lookup cost

An actual Word resize stack sample entered `NSProcessInfo.environment` from
`nativeControllerContent`. Every recursive hosting visit copied the complete
environment dictionary to inspect `POMLET_SWIFTUI_TRACE_HOSTS`, even when tracing
was disabled.

The lookup now uses `getenv`, as the other SwiftUI diagnostic paths already do.
Only a present value is converted to a Swift string. The exact `"1"` check and
per-visit lookup are preserved, so this does not freeze the debug setting at
startup or alter hosting decisions.

The unchanged public SDK benchmark updates a padded text hosting root 1,000
times after 20 warmup updates. Against the previous runtime it used 1.298964 CPU
seconds; against the candidate it used 0.865590, approximately 33% less. Wall
times were 2.6501 and 1.6941 seconds while Word was also running under the shared
one-core runtime quota. These are hosting benchmark results, not Word resize
latency or idle-CPU measurements.

Both benchmark runs exited successfully and emitted no host trace lines. The
existing `ScaleDamage` SDK regression also passed with tracing enabled, emitting
36 host trace lines. Provider exports are unchanged. The offline incremental
Debug build recompiled `Hosting.swift` with the existing SwiftPM cache.

Evidence and benchmark source: `/tmp/pomlet-session-host-trace820`. Runtime SHA256:
`3cd4d60d0e3845c67eedab7b8536a9e1ca0937f66eafeac26f8bd2d0932cee48`.
Repeated alpha-mask clipping remains a separate measured resize cost; this
change does not establish a fix for Word's blank frames.
