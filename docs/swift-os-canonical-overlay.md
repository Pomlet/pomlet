# Canonical Swift os overlay staging

`SwiftOSRuntime` builds the genuine module `os` supplemental library on Linux.
`tools/stage-swift-os-overlay` composes that provider with an audited generated
`libswiftos` stub into a new staging directory. It never installs into a running
Darling prefix and refuses to replace an existing output directory.

Build with `POMLET_ENABLE_SWIFT_OS_RUNTIME=ON` and the shared Darwin compiler inputs.
Then stage three libraries using a Mach-O linker and the existing lipo tool:

```nu
tools/stage-swift-os-overlay --provider debbuild/src/external/swift/libPomletOSLog.dylib --legacy /path/to/audited/libswiftos.dylib --output /tmp/os-overlay --linker /path/to/ld64.lld --lipo debbuild/src/external/cctools-port/cctools/misc/lipo
```

The tool derives exports from the genuine provider and removes only overlapping
legacy export-trie terminals. It compares every remaining export's flags and
address bytes before and after removal. The legacy input must be an audited
generated stub; this operation is not intended for Apple's genuine overlay.

Install names are rewritten within their existing allocated command payloads.
All fat slices are validated first; a longer name is rejected. Load-command sizes,
segment offsets, Swift metadata and value witnesses are not changed. These edits
are for Darling's generated stubs; they make no claim about preserving a valid
Apple code signature.

The canonical x86_64 facade reexports the genuine provider and renamed legacy
library. It uses classic dyld information (`-no_fixup_chains`), which the current
Darling loader accepts for the empty facade. A legacy i386 slice is preserved in
the canonical fat image with its existing supported exports; the new Swift os
provider is x86_64 only. Unsupported legacy APIs remain legacy stubs.

The resulting directory contains `libswiftos.dylib`, `libPomletOSLog.dylib`, and
`libswiftosLegacy.dylib`. Deploy all three together under `/usr/lib/swift` in a
stopped, backed-up prefix. Avoid an older same-named provider in
`DYLD_LIBRARY_PATH`: basename overrides can shadow the adjacent dependency.
Remove the supplemental provider from explicit insertion once canonical loading
is verified. Other generated overlays can also contain aliases for these names;
those aliases need the same audited overlap exclusion before flat binding is safe.

Regenerate AppIntents aliases with the existing `generate-stubs.py --provided-by`
arguments for the genuine os and SwiftUI providers, retaining the existing binary,
library-list and output arguments. This prevents their implemented exports from
being recreated as void aliases; it preserves unsupported exports.

## Evidence

A Linux-built SDK client importing `os` checked the one-byte OSLogType layout and
`OSLogType.fault.rawValue == 0x11`, including a copied value. It passed in Darling
with no inserted libraries and no forced flat namespace. Loader output confirmed
the staged canonical facade, genuine provider and renamed legacy dependency.
The staged fat image preserves i386 while x86_64 loads the genuine getter.

The current audited legacy copy retained 2719 identical export terminals per
slice. Staging also succeeded against the earlier unfiltered backup, removing
only the provider overlap. This verifies the getter and loader mechanism; Word's
runtime logging object and broader application behavior have separate checks.
