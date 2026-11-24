# Modern locale members for the legacy Swift Foundation provider

This library adds current Word's imported `Locale.Language`, `LanguageCode`, and
`Region` APIs to the genuine Apple Swift Foundation overlay. Identifier values
own strings; ICU's public locale APIs parse language/script/region, discard
variants and keywords, maximize likely subtags, and determine writing direction.
The nonfrozen wrappers have SDK Hashable/Codable/Sendable conformances.
No parent `Locale` metadata, initializer, or `current` implementation is provided.

## Compile-only legacy interface

Current SDK Foundation already declares these nested types; importing it while
redeclaring them causes compiler ambiguity and incompatible same-mangle SIL.
`LegacyFoundationAPI.swift` is a typed compile-only header for the installed
macOS 10.15.4 Apple overlay. It emits only a `.swiftmodule`, which is never
linked or deployed. Its bodies cannot occur in the provider.

The installed binary's `Foundation.Locale` descriptor at `0x162244` has flags
`0x51` and two reflected fields: `_wrapped: NSLocale`, `_autoupdating: Bool`.
Its value witness table at `0x18b8a0` reports size 9, stride 16, flags 65543,
and 2147483647 extra inhabitants. This matches the genuine nonfrozen declaration
in `Darwin/Foundation-swiftoverlay/Locale.swift`, vendored Foundation revision
`ea1ea0bb416025a8cc5a282df03c2e8f12788e2d`. The original Apache license with
Swift runtime exception is included. The provider's undefined parent descriptor
binds to the genuine overlay; it defines no parent metadata or constructors.

Build on a Mac with `tools/build-foundation-language-runtime`. The SDK regression
is compiled against the normal SDK, checks native baseline and inserted-provider
behavior, and can run in Darling with the genuine legacy overlay. It verifies
language normalization/direction, malformed identifiers, value ownership, repeated
`Locale.current` copies and optional regions, and Unicode range search with nil
locale. The old shim's replacement parent `Locale { storage: String }` caused
invalid optional values to enter the genuine locale bridge; this implementation
preserves the original parent and its witnesses.

Only the current Word import subset is supplied. Additional SDK language APIs,
encoding compatibility beyond these value wrappers, and locale display formatting
are outside this change.

## ICU data version limit

Direct public ICU calls confirmed that installed Darling ICU 66.1 maximizes
`not` to `not`, while the Mac SDK runtime's ICU 76.1 produces `not_Latn_PE`.
The provider uses installed ICU data and does not fabricate missing CLDR
entries. Common-language and variant/keyword normalization fixtures agree;
uncommon-language maximal identifiers can differ across ICU data versions.
