# Padding

The three SDK-compatible padding overloads create the existing `_PaddingLayout` through ordinary `ModifiedContent`: explicit EdgeInsets, selected edges with optional length, and scalar length on all edges. Omitted or nil lengths preserve nil insets, as the SDK does; constructors do not choose a layout spacing. Each genuine function and opaque descriptor is exported.

Both fixtures reflect the actual modifier and inspect the public frozen `_PaddingLayout` fields: selected edge bits and all stored inset values, including nil/default and explicit-insets cases. Owned and native SDK fixtures check captured child action ownership, copied view mounting, root reuse and cleanup. They exercise public padding methods directly.

`_PaddingLayout` now mounts a typed retained wrapper using the existing frame controller. Selected edges subtract their insets from child proposals, flooring finite results at zero while preserving unspecified and infinite axes. Measurement adds the selected insets to the measured child, flooring negative results at zero. Nil insets use the native default of 16 points per selected edge. Explicit negative lengths expand the child proposal and can allow unclipped overflow.

Placement centers the reported padding envelope in its allocation, then places the child at its leading/top inset. The wrapper preserves child/controller/coordinator identity across content and inset updates, captures the environment, refits on resize and dismantles the mount once. Existing fixed and flexible frame policies retain their behavior.

`PaddingGeometry.swift` checks 96 native SDK oracle results for fixed/flexible children: default and explicit lengths, selective and empty edge sets, asymmetric and negative insets, unspecified/zero/finite/infinite proposals. It also checks exact child proposals, asymmetric and negative placement, 600 actual red child pixels, resize, environment updates, retained identity and capture cleanup. The unchanged previous provider fails the default measurement case (20×30 instead of 52×62). The native pixel oracle uses an offscreen NSViewRepresentable child; no user windows are focused.

Directional placement currently follows the provider's existing left-to-right environment. This change does not add layout-direction or safe-area APIs.
