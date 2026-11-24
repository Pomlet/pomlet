# CoreText rectangular frames

Framesetters retain genuine typesetters and expose their immutable attributed
string snapshot. Frames own a populated immutable line array and stored origins,
and retain the supplied path and frame attributes. Native SDK checks show that
path and attribute getters preserve identity and expose caller mutations.

Rectangular horizontal layout consumes UTF-16 break lengths and measures actual
line ascent, descent, leading and trailing whitespace. Only complete lines fit
within the available height. Suggestion treats zero constraints as unbounded;
creation respects the actual path dimensions. Origins are relative to the path
bounding box. Drawing uses the caller's existing transform; CocoaUI already
performs its vertical flip before calling CTFrameDraw.

The native SDK ownership fixture reproduces the original NULL framesetter and
verifies populated content after releasing strings, fonts, path and setter.
The frame layout fixture checks distinct type IDs, retained identity, mutations,
complete ranges, ordered baselines, height limits, empty/suffix/newline layout,
options and actual bitmap content. Both pass on native macOS and Darling with
Word's complete provider insertion list. The multiline control draws four lines:
native 679 dark pixels, Darling 552. Font substitutions and spacing differ.

Vertical layout currently uses KTFont/Onyx typographic metrics. Native Helvetica
uses different default baseline and line spacing; that precision gap remains.
General path flow, nondefault frame progression, path width and clipping are
unsupported. The line engine's shaping and ink bounds gaps are recorded in
coretext-label-layout.md. These tests prove text primitives, not a usable Word
editor; rendering, editing, saving and reopening require the real application.
