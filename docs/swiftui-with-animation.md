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
