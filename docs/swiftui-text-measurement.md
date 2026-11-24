# Native Text measurement

NativeTextContent now answers representable size proposals using the configured
NSTextField's attributed value and resolved font. NSTextStorage, NSLayoutManager
and NSTextContainer measure the same glyph data used by drawing, preserving
tracking attributes. There is no fixed width or height in the measurement path.
The font must be configured before measuring.

Unspecified and infinite widths use the measured ideal width. Finite widths wrap
with zero text-container padding and bound the reported width. Finite heights
allow at least the resolved font's actual line height. Empty strings receive a
line box from that font; the both-zero proposal returns zero. Measurements round
the resulting used rectangle to pixel dimensions and preserve the mounted field
across updates.

Native SDK oracle probes covered explicit fonts, tracking, newlines, long words,
empty strings, zero/infinite and finite width/height proposals. Native SwiftUI's
empty string uses its own fallback line height even with a different explicit
font; our renderer uses the resolved font. Native ellipsis and height-truncation
policies are also not fully reproduced. This change measures existing text
rendering rather than fabricating that behavior.

The owned regression compares actual configured font metrics, checks tracking
advances and wrapped/newline height, and verifies empty-font metrics and retained
field identity. Its narrow disable-access-control flag exposes the existing
private mount's measurement closure; product interfaces are unchanged.
