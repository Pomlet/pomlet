# Public animation transactions

The SwiftUI replacement exports the generic, throwing `withAnimation` function.
It executes the supplied body synchronously on its originating thread, preserves
its result or error, and restores the enclosing matched-geometry transaction
after nested calls. A nil animation temporarily suppresses that transaction.

Transactions are stored in the originating thread's dictionary. Generation
allocation uses a lock because callers may enter from background threads. The
existing generation check still prevents an earlier asynchronous reset from
clearing a newer controller transaction.

The shared `WithAnimation` fixture checks body execution, generic results,
throwing, nested nil scopes, background execution, and matched-geometry start,
intermediate and final frames. The unchanged SDK fixture passes against the
rebuilt Debug runtime on Darling, including restoration of the outer animation
and the asynchronous generation guard.

The provider adds only the public `withAnimation` export and removes no exports.
The offline incremental container build took 11.28 seconds with two cores and
3 GiB memory. Build and SDK evidence is under
`/tmp/pomlet-session-with-animation816`; the runtime SHA256 is
`46260a334574c03d78ae951ddc9388a97dcae3b169418e6d9c59cf9257eb210e`.

Word 16.113.4 launches with this provider. Its generated AppIntents compatibility
library remains unchanged. The fixture does not establish which provider Word
binds for an individual action, or prove that its popup buttons now work.
