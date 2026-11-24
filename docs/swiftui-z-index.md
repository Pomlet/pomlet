# SwiftUI z index trait

`ZIndexTraitKey` provides a genuine empty trait-key descriptor with `Value ==
Double` and default zero. `zIndex(_:)` retains the requested value in
`_TraitWritingModifier<ZIndexTraitKey>` and preserves its typed child.

The current native host unwraps trait modifiers without applying sibling
compositing order. Z-index layering remains pending; the stored values do not
change draw order yet.

Owned and SDK fixtures check copied values including negative, fractional,
infinite and NaN inputs, and retained child closure cleanup after mounting.
