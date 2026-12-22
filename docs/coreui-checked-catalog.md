# Checked catalog reader

CoreUI owns the private `pomlet_asset_catalog` object library, a C++ facade over the Rust crate in `AssetCatalog/` (written from these specs, the public xcbuild format headers and observed catalog statistics). It validates an owned immutable byte snapshot and never calls libbom, libcar, legacy Reader::Load or Rendition::Load/Decode; libbom only writes the test fixtures. Bundle lookup, file fingerprints, CGImage creation, template/inset metadata and native drawing remain later layers.

`CheckedCatalog::Open` returns an owned reader or a typed error. It validates BOM header/index/variable spans and counts, CAR storage 17 and KEYFORMAT, facet attributes, tuple widths and rendition TLV extents. Trees must have a leaf root or one interior root whose children exactly match the ordered forward leaf chain. Cycles, invalid backward links, wrong counts and unsorted/duplicate keys are rejected. Facet names are length-delimited bytes, not NUL-terminated strings.

`representationNamed(name, scaleHundredths, out, error)` selects exactly default 1x/2x. `representationsNamed` is strict: an unsupported selected variant fails the whole request. Neither operation modifies caller output on failure. A color lookup on an image family, or a raster lookup on a color, returns Unsupported. Nondefault traits are not selected. Outputs own their pixels and remain valid after catalog teardown.

Internal atlas links use checked compact attribute tuples, with an optional final zero pair, and bounded visited-key resolution. Only observed linked GA8/BGRA8 lossless atlases are supported. MLEC flags 0/2 have native byte controls; other bits are unsupported. No template or alpha semantics are inferred from those flags. The dmp2 decoder validates stream and crop sizes; LZFSE streams are decoded by the safe-Rust `ferrosys-lzfse` crate and must yield exactly the expected length and end exactly at their end block. Unknown methods return Unsupported.

The reader uses one local decoded-atlas cache: 16 MiB and 64 entries, cleared on budget pressure. Caller access is serialized; there is no global cache or shared mutable NSImage.

## Evidence and limits

A real 23,529,080-byte vendor catalog has 86,144 indices, 12,655 facets and 23,959 renditions. Its 49/68 leaves fit the 262,144-index/65,536-entry caps. The full catalog opens, and three observed 1x resources resolve. Both positive crops match all 1808 saved public native bytes; the transparent crop is valid. The transparent resource has no default 2x and returns NotFound. Method2 2x variants are covered by `coreui-method2-predictors.md`. These results do not claim complete catalog/image support.

Generated GA/BGRA 1x/2x controls verify logical size, exact bottom-origin pixels, repeated lookup and ownership after teardown. Malformed controls cover offsets/counts, variables/KEYFORMAT, tree cycles/order/backlinks, tuple widths, TLV bounds, compact attributes, crop overflow, unsupported predictor and link cycles. Both generated and full-catalog gates pass under Linux ASan/leak checking. CoreUI builds for x86_64 only, because Rust ships no i686-apple-darwin standard library; `rust-unexported.txt` keeps the crate's symbols out of CoreUI's exports. That link-only control is separate from runtime image rendering.

Run `tools/build-coreui-catalog-tests OUTPUT_DIRECTORY` for generated controls. Six optional arguments enable vendor controls: full catalog, three facet-key files, then the 1296-byte ARGB and 512-byte GA native crop files. No vendor catalog, key files or pixels are committed. Absent inputs explicitly report vendor coverage not supplied.
