# Accessibility action builders

`accessibilityActions` evaluates its nonescaping builder once and retains the built action representation. The binary API matches SDK compiled callers; owned source callers currently use an explicit return because this provider has no ViewBuilder.

Hosting displays only the original content. TupleView, Group, AnyView, Optional, conditional content and ForEach action containers are flattened. Button<Text> and named actions stored on AccessibilityAttachmentModifier become named NSAccessibilityCustomAction objects whose registered handlers invoke retained callbacks. Other action views remain retained but have no native action mapping yet. Existing child actions are preserved, and update, replacement and dismantling restore prior actions and release callbacks.

The AppKit backend implements copied names/handlers, weak targets, selectors and custom-action storage. Native probes show custom-action arrays are retained, including mutable array identity, despite the SDK copy annotation.

Native SDK and owned fixtures verify constructor timing, genuine metadata/copies, original-child hosting, ForEach of named Button actions mapping, registered handler invocation and ARC/teardown. The backend regression covers handler replacement, target zeroing, mutable arrays and clearing. Explicit child sizeThatFits is forwarded, including changing measured height from 17 to 29 while preserving child identity and action registration. Linux assistive technology delivery is not implemented. Native offscreen hosting does not expose SwiftUI actions through the NSView array, so owned registration is not claimed as full native AX tree parity.
