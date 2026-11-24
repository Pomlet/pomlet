# Synthetic online Network monitor

The user explicitly requested an always-online compatibility stub. This provider
therefore reports `NWPath.Status.satisfied` from initialization and delivers one
online update on the queue passed to `NWPathMonitor.start(queue:)`. It does not
sample routes, interfaces, DNS, Internet reachability or connection availability.
Applications must not treat this synthetic status as observed connectivity.

Swift emits genuine NWPath, Status, NWPathMonitor and Iterator metadata, class
allocation/initialization, value witnesses and AsyncSequence conformances. The
provider supplies the Swift layer while the existing Network framework retains its
C and Objective-C backend. The historical C aliases for Swift metadata, class
initializers, async entry points and enum descriptors are removed. Metadata and
the allocator are not patched. NWPath is nonfrozen, so its owned
layout can differ from native private backing fields. Iterator retains an owned
state reference and preserves the observed eight-byte ABI.

Handlers are retained under a lock and invoked outside it. Start is idempotent;
cancellation is terminal, suppresses queued callbacks, clears the handler and
finishes iterators. Iteration can deliver the initial synthetic path without
explicit start. Task cancellation removes its stream; monitor cancellation also
suppresses a buffered initial path under the requested terminal cancellation policy;
native iteration can still return an already buffered path after cancellation.
The stored callback queue remains accessible
after cancellation, matching the native reference. A callback already executing
when cancellation begins can finish normally.

Native references verify enum/iterator layout, queue delivery, initial async
iteration, repeated cancellation and eventual cleanup. Native initial status is
unsatisfied/notAvailable; the synthetic provider deliberately overrides that
behavior under the requested policy. Owned and SDK Darling tests additionally
assert online status before start, cancellation before queued work or iteration,
async task cancellation and ARC. Compiling an owned replacement on a Mac can
produce a duplicate Objective-C runtime-name warning because the native framework
is also loaded; the Darling target has only the owned monitor implementation.

## Framework integration

Enable `ORIEL_ENABLE_SWIFT_NETWORK_RUNTIME` when configuring CMake. The target uses
`tools/darwin-swiftc` and the provisioned `ORIEL_SWIFTC`, `ORIEL_DARWIN_SDK`,
`ORIEL_SWIFT_RESOURCE_DIR` and `ORIEL_DARWIN_LINKER` inputs. An optional
`ORIEL_SWIFT_MODULE_CACHE` keeps generated module data outside the source tree.
The shared compiler wrapper supports Linux builds; it does not download inputs.

`NetworkSwiftRuntime` builds `libOrielNetwork.dylib` and installs it beside the
Network framework binary. Its install name is `@loader_path/libOrielNetwork.dylib`.
Only the x86_64 framework slice reexports the Swift provider; the existing i386 C
backend remains intact. Both slices preserve the existing libnetwork reexport.

The installed framework resolves SDK Swift imports through its reexport. Network
provider insertion is unnecessary. Remove any earlier standalone Network provider
from `DYLD_INSERT_LIBRARIES` and the active `DYLD_LIBRARY_PATH` search directory:
filename overrides can otherwise select it before the adjacent provider. Keep
that old artifact outside the active search path if a rollback copy is needed.

## Verified Linux reexport gate

`tests/network-sdk/Reexport.swift` checks class allocation, genuine enum and iterator
metadata, the initial synthetic path, async iteration and cancellation. Linux
Swift6.2.4 compiled this SDK client and the provider using the macOS26.2 SDK. The
client passed under Darling with no inserted libraries and no forced flat
namespace; dyld loaded the provider adjacent to the isolated Network framework.

Mach-O inspection confirmed the x86_64 reexport load command and its absence from
the i386 slice. Neither slice directly exports the retired fake Swift symbols.
The Mac-produced broader SDK callback/queue/cancellation/ARC fixture also passed
through the isolated framework using the existing compatibility environment.
The Linux-produced broader fixture remains blocked by a separate TaskPriority
metadata binding issue in that environment; the clean Linux fixture avoids those
historical inserted providers. These gates establish the Swift layer and loader
integration, not actual reachability or complete Word behavior.
