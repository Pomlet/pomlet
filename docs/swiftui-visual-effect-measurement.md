# Visual effect measurement

Offset and scale affect drawing geometry while preserving the primary child's layout size. Their native wrappers opt into the existing `NativeTransparentContent` contract and forward proposals unchanged through their retained `HostedControllerMount`. No additional measurement cache or ownership layer is introduced.

The owned fixture checks ideal, zero, finite and infinite proposals, changed child size with the same mounted controller, offset geometry, scaled surface geometry, explicit dismantling and weak controller release. The public SDK fixture checks four cases (plain, zero offset, unit scale and half scale), child identity across an update, and resizing from 580×672 to 400×500.

On current native SwiftUI, all four cases retain a 169×30 child layout size, then update to 169×44. Before this fix, the Darling offset and scale wrappers lost measurement and produced a 580×10 child; the SDK assertion failed. The candidate passes both owned and SDK fixtures. This does not establish complete visual or animation parity.

Run `tools/build-swiftui-runtime` with `POMLET_SWIFT_MODE` set to `build-tests` to build the owned and SDK fixtures. Native `verify` mode runs owned tests; execute the SDK binary in Darling with the production provider inserted. `VisualEffectMeasurement.swift` requires the same private test access as the other owned measurement tests; the production provider uses normal access control.

The separately observed Word modal minimum of 1064×810 is authored content policy. A native offscreen hosting oracle reports that minimum while retaining an explicitly assigned 580×672 view/window size; assigning `contentViewController` alone does not enlarge that window. This fix does not change frame or window policy.
