# Catalog variant families

Lookup preserves explicit facet constraints and chooses a complete non-scale
family before selecting 1x or 2x. The default family retains priority. When no
default exists, one family is accepted; multiple families are ambiguous. Missing
scales and unsupported decoding never switch to another family. Failed lookups
leave existing output untouched.

The owned ASan `Catalog-test` (`tests/coreui/Catalog.cpp`, built by
`tools/build-coreui-catalog-tests`) covers unique nonzero families, default priority,
cross-scale consistency, ambiguity, facet constraints, unavailable scales and
unsupported default decoding. The old reader fails the unique-family control.

Build public runtime fixtures with tools/build-coreui-catalog-runtime-tests,
passing -DPOMLET_CATALOG_PROVIDER=/absolute/path/CoreUI after the output directory.
`MailFamily` (`tests/coreui/runtime/MailFamily.m`) takes an owned bundle path and a bounded resource-key file. Its
--family-only mode checks both native source SHA256 values and metadata, logical
18-point size, both genuine representations, copy/pool lifetime and exact native
1x wrapped/direct RGBA. Vendor catalogs and provider bytes are external fixtures,
never repository files.

The strict default mode additionally checks 2x wrapped/direct RGBA. It currently
fails: native partial alpha count is 592; wrapped Darling count is 983. Direct
2x alpha count matches 592, but RGB sum is 59642 versus native 59641, and its
render hash differs. These renderer/representation-selection gaps are separate
from family selection. Both 648/2592-byte source hashes match native exactly;
1x rendering also matches byte for byte. No complete 2x rendering parity is
claimed by this change.
