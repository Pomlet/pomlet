# CoreText label layout slice

Apply independently scoped Cocotron patches in this order:

1. font-advances.patch fixes the uninitialized public CTFontGetAdvancesForGlyphs
   accumulator and optional NULL output using bounded 128-entry stack chunks.
2. kern-constant.patch corrects kCTKernAttributeName to native NSKern.
3. text-layout.patch adds registered, distinct CFRuntime typesetter/line/run types
   with finalizers, immutable attributed-string snapshots, owned font/attribute
   runs and stable glyph/advance/position/global UTF-16 index buffers. Hidden
   helpers provide the separately developed framesetter/frame integration API.

Native SDK TextLayout.m checks Create/Get ownership, runtime type IDs, glyph-copy
canaries, line metrics/global ranges, snapshots, newline and word/cluster breaks,
surrogate-safe break boundaries, and actual bitmap content. TextAttributes.m
checks two attribute runs, immutable font/kern/color snapshots, bridged NSFont,
run concatenation and actual colored pixels. Explicit kern applies to every glyph
including the last, matching the native oracle. Native CTLineDraw advances the
text x position by line width; CTRunDraw preserves it. Both contracts are tested.
FontAdvances.m checks returned sums, NULL output, chunk boundaries and zero count.

Native and isolated Darling gates passed. The baseline fails the layout fixture
at its missing CTTypesetterCreateLine export; its font fixture emits the checked
NULL-output stage marker then terminates. The independent font-only candidate
passes. The final engine passes all three fixtures with the complete, unchanged
Word provider insertion list copied from run-before.sh. DYLD_FRAMEWORK_PATH is
required to select this framework; DYLD_LIBRARY_PATH alone did not select it.
DYLD_PRINT_LIBRARIES confirms the private candidate path in each full gate.
No central framework, source or running Word process was changed.

Scope: basic horizontal Latin label layout using existing KTFont/Onyx glyph
mapping and metrics, explicit kern/baseline/color attributes, newline breaks,
genuine positions and drawing. No claim of complete shaping: ligatures, bidi,
combining clusters, scalar/fallback-font shaping, tabs, vertical text, arbitrary
text/font matrices, truncation/justification, and glyph ink bounds remain pending.
UTF-16 surrogate pairs are not split by breaks or explicit line boundaries; the
existing glyph mapper does not implement supplementary scalar/fallback shaping.
Nonempty typesetter options return NULL because forced embedding is unsupported.
Private line offsets are retained as tab-layout context; ordinary label width is
not reduced by offset, as demonstrated by the native oracle.

The existing FreeType font backend mutates shared face size/glyph state during
metric/draw calls. This slice owns stable measured arrays afterward but does not
claim to repair that backend's preexisting concurrent-face access limitation.
Rectangular multiline frames and native paragraph spacing are a separate slice.
