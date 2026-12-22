# Operation initialization lifetime

NSOperation teardown now checks whether its internal state was initialized before
accessing execution state or removing KVO observers. NSObject teardown still runs
for every allocation. Initialized operation behavior is unchanged.

The public SDK fixture `tests/foundation-sdk/OperationInitializationLifetime.m`
exercises raw allocation/release, a missing optional selector, initialized
execution and queued execution. Native macOS and the production source compiled
under private class names pass all four cases. The old provider
fails the first two cases; initialized controls pass. Queued lifetime is checked
with a bounded destruction semaphore rather than assuming immediate cleanup.
Run it in Darling with `just operation-lifetime-test`.

The crash occurs when `-[NSInvocationOperation initWithTarget:selector:object:]`
rejects a selector the target does not implement before initializing its base
class, then releases itself. The existing nil return for an invalid selector is
retained; native macOS also returns nil.
