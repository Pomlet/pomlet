# Swift UniformTypeIdentifiers runtime

`tools/build-uniform-type-identifiers-runtime` builds the compiler-generated
`UniformTypeIdentifiers.UTType` value type. Set `ORIEL_SWIFT_MODE=build-tests` to
build its independent owned and genuine SDK consumers; `verify` also runs the
SDK consumer on the native control. Linux Darwin compiler/SDK selection follows
`tools/lib/darwin-swift-build`.

The nonfrozen struct owns one genuine Objective-C `UTTypeReference`. Swift
supplies its metadata, value witnesses and Equatable, Hashable and
ReferenceConvertible conformances. Native SDK 26.2 and Darling SDK fixtures
both observe size/stride/alignment 8/8/8, preserve values through struct/array
copies and bridge round trips, and construct the eight-field Word attributes
layout. The Darling gate additionally proves that a temporary underlying
reference dies after the last copied value and caller autorelease pool expire.
Native registered references can be cached by the system.

Supported APIs are identifier lookup, registered filename-extension lookup,
identifier, transitive `conforms(to:)`, the Objective-C bridge, and Word's
required static item/content/data/text/plainText/image/pdf/png/jpeg/rtf/json/
commaSeparatedText/heic/heif types. No Swift ABI is fabricated in C. The small
private Objective-C bridge owns registry results and delegates construction to
Darling's existing genuine UTType class.

Lookup first uses the existing read-only LaunchServices registry. Missing
imported declarations are read from the existing CoreServices bundle. Only
HEIC/HEIF add small fallback records: their identifiers, complete supertypes
and extension/MIME tags were measured through native SDK 26.2 public APIs.
The PDF declaration already exists in CoreServices. Conformance traverses
actual declarations with cycle detection, because Darling's legacy C query
only checks immediate parents. Explicit parents of existing Objective-C
references remain effective. No registry writes occur.

The fixture verifies PNG, PDF and HEIC/HEIF conformance and extensions, plus
actual registered docx lookup. Darling returns its registered
`com.microsoft.word.openxmlformats.wordprocessingml.document`; the native
control returns `org.openxmlformats.wordprocessingml.document`. The wrapper
preserves each backend's existing registration.

Unknown extensions and extensions incompatible with the requested supertype
return nil. Native dynamic UTI generation, further static types, Codable,
preferred-tag properties and broader URL/item-provider integration are not
implemented by this layer.

Load this provider before historical UniformTypeIdentifiers Swift aliases in
the full Word provider list. It links the existing Objective-C framework and
CoreServices; it does not replace either framework. The independent owned gate
runs without inserting this dylib; the SDK gate inserts it ahead of the same
existing typed providers used by Word. Native controls never load it.

## Objective-C item constant

The existing Objective-C framework now provides `UTTypeItem` as a typed
`UTType *const` object reference. A small Objective-C++ initializer creates the
actual imported `public.item` type inside its own autorelease pool and retains
it for the image lifetime. Consumers borrow that reference; caller pools and
Swift value copies do not destroy it. Its public variable remains immutable.
No const storage is rewritten after initialization, and other constants are
unchanged.

The build-tests mode also emits `UTTypeItem-reference-sdk-test`,
`UTTypeItem-reference-owned-test` and `UTTypeItem-bridge-sdk-test`. The first
uses genuine SDK declarations; the second checks the owned typed header; the
third directly reads the Objective-C constant and bridges it through the
Swift runtime. Native controls and the isolated Darling framework both pass
identifier, conformance, borrowed lifetime and stable identity checks. The
previous canonical SDK gate failed because the constant was NULL.
