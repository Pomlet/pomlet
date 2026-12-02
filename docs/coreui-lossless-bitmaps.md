# Lossless catalog bitmap decoder

CoreUI owns the private `pomlet_asset_codec` object library (FAT objects consumed through the existing framework OBJECTS interface). It uses bundled LZFSE and returns owned top-first BGRA8/GA8 bytes. It does not load catalogs, construct images, or impersonate private Apple classes.

`DecodeLosslessDmp2` accepts a bounded CELM body: wrapper version 1, format 2/4, one dmp2 method 3/version 1/encoding 10 stream, matching dimensions. Input and output are capped at 1 MiB. Bundled decoder state must report end-of-stream, complete source consumption and exactly the expected output length. Failure leaves the caller's output unchanged. `CropBottomOrigin` validates containment before copying rows; neither operation borrows source storage.

Unknown methods, formats and chunk wrappers are rejected. Palette/predictor transforms, color profiles, catalog selection and template metadata remain outside this library. The native gray source uses GenericGrayGamma2_2; the existing runtime does not yet support that named profile. Exact byte parity alone does not establish rendered color parity.

## Tests

Run `tools/build-coreui-lossless-tests OUTPUT_DIRECTORY` for generated BGRA/GA cases, raw/LZVN/LZFSE streams, every input truncation, modified headers, trailing/concatenated stream rejection, dimensions/overflow, bottom-origin crop and ownership. ASan and leak checking are enabled. The result explicitly reports native coverage as `not-supplied`.

Four optional file arguments enable the saved native comparison: ARGB atlas block, its 1296-byte native crop, GA atlas block, its 512-byte native crop. Vendor catalog blocks and pixels are not committed. The controlled native crops matched all 1808 bytes: bottom-origin rectangles, unchanged row order, BGRA-to-RGBA channel normalization only for comparison.

The unchanged repository libcar decoder was independently compiled against those two complete blocks; both returned no data with `unknown compression algorithm b`. The new checked decoder passed the same inputs. These are library controls, not proof of visible Word ribbon icons.
