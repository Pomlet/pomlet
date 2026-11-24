# Fonts in Darling's virtual directories

Native Fontconfig needs expanded Linux paths. The standard Darwin font-directory
scan now reuses the existing application-font helper, which expands virtual
paths before registration. This applies to /System/Library/Fonts, /Library/Fonts
and the user's Library/Fonts; it does not change fallback or force a font family.

The owned Word paragraph supplied Calibri glyph IDs while its selected graphics
font had 6253 glyphs, matching the runtime's DejaVu Sans fallback. The bundled
regular Calibri asset has 6444 glyphs and exactly the captured character mapping.
Word has no ATSApplicationFontsPath declaration. Merely installing an owned font
under /Library/Fonts could not work while that virtual path went unexpanded.

## Verification

`tools/build-coretext-font-lookup-test` compiles a public SDK fixture. Native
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

Native process registration passes. The unchanged Darling baseline produces
6444 glyphs and the correct mapping for the direct font, but its named font has
6253 glyphs and a different mapping. The candidate produces 6444 and the correct
mapping in both paths. Each gate uses a fresh process because Fontconfig is cached.
Only O2Font_freetype.m.o changes; both Mach-O slices preserve all export names
and flags (1325 x86_64, 805 i386).

The font file must be owned and supplied separately. This fix does not implement
CTFontManagerRegisterGraphicsFont, repair its stub, or claim all font-registration
APIs are complete. It does not by itself prove final Word paragraph presentation;
that remains the subsequent actual-application gate.
