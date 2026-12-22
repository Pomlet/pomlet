# Fonts in Darling's virtual directories

Native Fontconfig needs expanded Linux paths. The standard Darwin font-directory
scan now reuses the existing application-font helper, which expands virtual
paths before registration. This applies to /System/Library/Fonts, /Library/Fonts
and the user's Library/Fonts; it does not change fallback or force a font family.

Previously a font installed under /Library/Fonts was never registered because
that virtual path went unexpanded, so a by-name lookup silently fell back to
DejaVu Sans. An application without an ATSApplicationFontsPath declaration has
no other way to supply the font.

## Verification

`tools/build-coretext-font-lookup-test` compiles the public SDK fixture
`tests/coretext/FontLookup.m`. Native
verification takes an output directory followed by an owned regular Calibri.ttf
path. The native control registers the file for this process using the public
CTFontManagerRegisterFontsForURL API, without installing it on the Mac.
No font binary is included in the repository.

For Darling, provision the owned asset into /Library/Fonts and run a fresh process:
`FontLookup-sdk-test <owned-Calibri-path> Calibri require-match`.
The fixture creates one font directly from its data provider and another by name,
then compares all 18 glyph IDs for the owned known test text and both glyph counts.
The fixture intentionally does not register its file in this mode, so it tests
the standard-directory scan rather than hiding it behind another API.

Native process registration passes. The previous Darling provider produces
6444 glyphs and the correct mapping for the direct font, but its named font has
6253 glyphs (the DejaVu Sans fallback) and a different mapping. The fix produces
6444 and the correct mapping in both paths. Each run uses a fresh process because
Fontconfig is cached. Both Mach-O slices preserve all export names and flags.

The font file must be owned and supplied separately. This fix does not implement
CTFontManagerRegisterGraphicsFont, repair its stub, or claim all font-registration
APIs are complete.
