# Operation initialization lifetime

NSOperation teardown now checks whether its internal state was initialized before
accessing execution state or removing KVO observers. NSObject teardown still runs
for every allocation. Initialized operation behavior is unchanged.

The public SDK fixture exercises raw allocation/release, a missing optional
selector, initialized execution and queued execution. Native macOS and the exact
candidate source under private class names pass all four cases. The old provider
fails the first two cases; initialized controls pass. Queued lifetime is checked
with a bounded destruction semaphore rather than assuming immediate cleanup.

Word760 crashed in this teardown after NSInvocationOperation rejected a missing
file-presenter callback before initializing its base class. The existing nil
return for an invalid selector is retained; the native control also returned nil.
Actual Word stability remains a separate workflow check.
