# Native NSView layer visibility

An independently presented backing layer must not leave a mapped native child
window when its NSView or an ancestor is hidden. The same rule applies when a
view is detached or attached beneath an already hidden ancestor. Showing the
view restores presentation unless the backing layer was explicitly hidden
before the view hide cycle.

NSView propagates effective hidden state through its backing layers and owned
CALayerContexts on visibility, hierarchy and window-attachment changes. It saves
and restores pre-existing manual layer.hidden state. CALayerContext establishes
incoming native children as hidden before applying desired visibility, because
some backend constructors already map their windows. Hidden or empty contexts
skip rendering and swaps. New private fields are appended after existing ivars.

## SDK fixture

Build with the existing Darwin toolchain configuration (debug is the default):

```nu
^tools/build-appkit-layer-visibility-tests /tmp/pomlet-layer-visibility
```

The builder keeps the debug object and links it separately, so Linux cross
compilation does not require dsymutil. It compiles the SDK client; it does not
launch or automatically verify this interactive GUI fixture. Build mode `verify`
is rejected because native mapping and captured pixels require an external
observer.

Launch the binary with a fresh empty command file. For Darling, stage both into
the chosen prefix and launch through the existing runtime environment. Route
`PomletLayerVisibilityOracle` (class derived from the launched binary name) into
the test workspace without activation. The window declines key/main eligibility.
It orders front before creating the layered child because this backend currently
creates its platform window lazily.

On native macOS, an explicit launch looks like:

```nu
'' | save /tmp/pomlet-layer-visibility.commands
^/tmp/pomlet-layer-visibility/LayerVisibilityOracle-sdk-test /tmp/pomlet-layer-visibility.commands
```

Append one command at a time from another shell and wait for the corresponding
`VIS phase=` log plus actual presentation before taking the next sample:

```nu
"own-hide\n" | save --append /tmp/pomlet-layer-visibility.commands
```

`tests/appkit/LayerVisibilityOracle.tsv` lists all 20 phases, including initial
state and normal quit. The public SDK client checks effective view/layer hidden
state and logs failures. Every phase requests normal dirty display and invokes
NSWindow.displayIfNeeded to isolate visibility from idle event-loop scheduling.
The client deliberately remains running after property failures, and its exit
status alone is not a passing regression result.

An external observer must validate both:

- Native child map state: exactly one mapped independent child when visible;
  all remaining native children unmapped when hidden or detached.
- Actual window pixels: A content point (190,140) and B (550,140) must match the
  phase table. Account for observed decorations and native geometry when mapping
  content coordinates to captured pixels.

The ordinary green root is not layer backed. The red 300x200 child begins under
unlayered parent A; parent B begins hidden. Phases cover own/ancestor hide,
prehidden creation, reparent, detach/reattach and manual layer-hidden preservation.
A public-property match without native mapping and pixel proof is insufficient.

## Observed evidence and limits

The same final macOS 26.2 SDK client was exercised against frozen baseline and
candidate providers in the pomlet workspace. The 20-phase candidate passed all
19 red/green pixel pairs, native map-state checks and public hidden assertions,
then quit normally. Baseline failed 27 strict checks, including eight public
hidden assertions and mapped opaque children drawing red or black while hidden.
Existing exports, export flags and dependency lists matched both architectures.

Word's hidden 300px side view retained a visible backing layer and mapped opaque
X11 child at exactly the persistent black rectangle. This repair targets that
native visibility mismatch; it does not establish that all Word content or input
works. Separate timer-only fixture runs revealed stale parent dirty presentation
without explicit display processing; idle scheduling is a separate regression.
Zero-sized/clipped ancestors, opacity and EGL geometry synchronization are also
separate concerns. Direct manual layer.hidden changes made while NSView is
forcing that layer hidden cannot be distinguished from its saved earlier state.
