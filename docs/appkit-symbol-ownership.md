# Native-provider symbol ownership

The generated AppIntents compatibility library also exported Swift CGRect.fill
as an alias of its empty compatibility stub. Under flat-namespace lookup this
shadowed AppKit's implemented Swift-callable wrapper. Public dlsym/dladdr resolved
the Swift symbol to AppIntents while C NSRectFill resolved to AppKit. Identical
hosted markers were transparent through Swift fill but opaque through C fill and
direct CG drawing, independently of hosting-root orientation.

The top-level CMake file includes `cmake/AppIntentsSymbolOwnership.cmake` after
src has registered its targets. When both AppIntents and real AppKit exist, the
module passes `cmake/Native-provider-owned-symbols.list` to the native linker's
unexported_symbols_list and registers the list as LINK_DEPENDS. The list hides
the CGRect.fill alias and the os_log_type_t.fault logging alias, which a source
relink would otherwise reexport. SwiftUI.Log.runtimeIssuesLog stays exported
because two-level-namespace clients bind it in the SwiftUI stand-in. The
generated source and generator are untouched. The existing FAT target carries
this option to both architecture links. The local ld64 parser supports the flag;
it cannot be combined with an exported symbols list, which the current
AppIntents link does not use.

The managed public fixture `tests/appkit/SwiftRectFill.swift`, built with
`tools/build-swift-rect-fill-test OUTPUT`, logs the resolved owner, paints an
offset rectangle over opaque blue through Swift CGRect.fill(using:copy), checks
exact interior/border pixels, and checks half-red sourceOver blending with
opaque alpha. Native owner is AppKit; native pixels are red255 with copy and
[128,0,127,255]/sourceOver. No native GUI, desktop capture, application text or
pointer input is involved.

With the alias exported, the fixture fails with owner AppIntents. With it
hidden, the function resolves to real AppKit and produces the expected copy
and sourceOver pixels. Hiding CGRect.fill removes exactly one export terminal
from each FAT slice.

The strict hosting-root bitmap fixture also passes with the root-flip fix and
the ownership-corrected AppIntents. This policy does not implement arbitrary
missing APIs or alter license behavior. Full regeneration may later use the
existing generator's provided-by option with real AppKit.
