# Native-provider symbol ownership

The generated AppIntents compatibility library also exported Swift CGRect.fill
as an alias of its empty compatibility stub. Under flat-namespace lookup this
shadowed AppKit's implemented Swift-callable wrapper. Public dlsym/dladdr resolved
the Swift symbol to AppIntents while C NSRectFill resolved to AppKit. Identical
hosted markers were transparent through Swift fill but opaque through C fill and
direct CG drawing, independently of hosting-root orientation.

The tracked top-level CMake file includes AppIntentsSymbolOwnership after src has
registered its targets. When both AppIntents and real AppKit exist, the module
passes Native-provider-owned-symbols.list to the
native linker's unexported_symbols_list and registers the list as LINK_DEPENDS.
The list preserves two logging aliases already hidden in the canonical deployed
library (SwiftUI.Log.runtimeIssuesLog and os_log_type_t.fault), then also hides
the newly identified CGRect.fill alias. The cached source relink otherwise
reintroduced those two historically suppressed aliases; comparison must use the deployed
canonical export set. Relative to that baseline only CGRect.fill should disappear.
The generated source and generator remain untouched, preserving unrelated work.
The existing FAT target carries this option to both architecture links. The
local ld64 parser supports the flag; it cannot be combined with an exported
symbols list, which the current AppIntents link does not use.

The managed public fixture `tools/build-swift-rect-fill-test OUTPUT` logs the
resolved owner, paints an offset rectangle over opaque blue through Swift
CGRect.fill(using:copy), checks exact interior/border pixels, and checks half-red
sourceOver blending with opaque alpha. Native owner is AppKit; native pixels
are red255 with copy and [128,0,127,255]/sourceOver. No native GUI, desktop capture,
application text or pointer input is involved.

The canonical-baseline primitive fails with owner AppIntents. The candidate
passes the unchanged managed primitive, resolving the function to real AppKit
and producing the expected copy and sourceOver pixels. Both FAT slices differ
from the canonical export set only by removing CGRect.fill: counts 2807 to 2806
and 2782 to 2781, with no added or other changed export terminals. The four cached
objects remain unchanged and text/data sections compare byte-for-byte. The raw
cached relink differed from canonical only at 12 export-trie bytes that exposed
the two historically hidden logging aliases; the three-entry policy preserves
the canonical suppression.

Public dlsym/dladdr also verifies the historical owners in the current helper
environment: runtimeIssuesLog belongs to libPomletSwiftUIRuntime and fault to
/usr/lib/swift/libPomletOSLog.dylib. Neither is newly suppressed behavior.

The original strict hosting-root bitmap fixture remains unchanged and passes
with its separate root-flip candidate and the ownership-corrected AppIntents.
This policy does not implement arbitrary missing APIs, alter license behavior or establish Word
editing/saving. Full regeneration may later use the existing generator's
provided-by option with real AppKit, without including that untracked generator
or compatibility source in this scoped change.

## Word774 checkpoint

The independently committed ownership and root-coordinate providers launched
Word16.113.26091740 on DISPLAY=:0 in the pomlet workspace. The owned document
continues displaying its upright paragraph; no uncaught exception was observed.
The marketing popup remains visibly clipped at its tiled525x966 size. This is
a verified API/bitmap correction, with no claimed complete Word layout or
editing/save/reopen success. Owned captures and the bounded current view tree
are preserved separately from the passing public SDK fixture results.
