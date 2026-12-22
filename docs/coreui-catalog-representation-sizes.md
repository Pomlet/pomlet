# Per-representation catalog sizes

Native public NSImage accepts a family containing a 32px 1x representation and
an 80px 2x representation. These retain 32-point and 40-point sizes respectively;
the global NSImage size is 32. Consequently the checked reader must preserve
independent pixel dimensions across scales, rather than rejecting the family.
All individual crop, decode, scale, bounds and ambiguity validation remains.

The owned varying-geometry control uses one real decoded 4px raster at both
scale slots: the old reader rejects it; the corrected reader returns both and
preserves their pixels. Existing family and malformed-input ASan controls pass.
A real vendor catalog has 15 size discrepancies across 9957 selected two-scale
families in a header-only inventory; that inventory is not decode/parity proof.
