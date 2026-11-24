# Accent colors and catalog conversion

`NSColor.controlAccentColor` resolves through the existing selected-control palette. This preserves the backend's current blue control tint; adaptive platform appearance and alternate accent selection are not added here.

Catalog colors delegate alpha replacement to their retained resolved color. Color-space conversion returns the converted color without mutating catalog storage or dropping ownership of its original color.

The native and Darling `ControlAccentColor.m` regression verifies finite resolved components, alpha zero/half/full, preserved RGB, unchanged catalog identity and original alpha, and repeated conversions across autorelease-pool drains. Progress rendering uses this semantic color API for its default tint and translucent track.
