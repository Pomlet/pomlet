# CoreText glyph advances

CTFontGetAdvancesForGlyphs returns the sum of supplied advances and supports a
NULL output buffer. The implementation uses bounded stack chunks when the output
is omitted and returns zero for an empty input. No unrelated font APIs changed.

The native SDK FontAdvances fixture passes native and Darling checks for sums,
optional output, 260 glyphs crossing chunk boundaries, and zero count. The
original Darling implementation terminates at the flushed NULL-output marker;
the candidate containing only this font fix passes using a private framework
override. No native font pixel-metric equality or vertical-font support is claimed.
