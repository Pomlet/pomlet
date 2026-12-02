# Catalog-backed NSImage representation sizes

The bundle consumer sets global image size from the lowest available scale slot
and preserves each representation's own point size. It accepts legitimate
families whose point sizes differ; no pixels or sizes are fabricated/resampled.
File precedence, typed errors and actual 1x fallback behavior are unchanged.

FolderConsumer accepts an owned bundle path and bounded resource-key file. The
old consumer returnsnil. The corrected consumer matches native global 32,
per-representation32/40 points and 32/80 pixels. Both 4096/25600-byte source hashes
match native;1x renderedRGBA also matches exactly. A copied image survives its
original autorelease pool. Build with tools/build-coreui-catalog-runtime-tests,
passing -DPOMLET_CATALOG_PROVIDER=/absolute/path/CoreUI after the output directory.
Vendor catalogs/resource keys remain external fixtures.

Native selected 80px at context scale 2 and rendered it into 64×64. Shared NSImage
representation selection remains a separate feature; this change does not claim
complete 2x drawing parity or implement the public CGImage getter.
