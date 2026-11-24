# Native SwiftUI subscriptions

SubscriptionView matches the public frozen SDK layout: content, publisher, action.
Its View.Body is Never; native hosting renders the child and owns the subscription.
View.onReceive produces the genuine SubscriptionView metadata and opaque API symbol.

A matching publisher reuses its subscription while replacing the action and updating
the same child mount. A changed publisher cancels the old subscription before receiving
the new one. Changing the child's native representation alone retains the subscription.
Teardown cancels future input and releases the action.

Main-thread inputs invoke the action immediately. Background inputs snapshot the
accepted action/input and enqueue it on the main queue. Accepted queued actions retain
that snapshot and survive host teardown, matching measured native SDK behavior.

Publisher comparison uses dynamic Equatable first. For plain non-Equatable wrappers,
matching metadata types and recursively matching struct/tuple/optional fields reuse
subscriptions; class fields compare by identity. Custom mirrors, closures, opaque empty
values and non-Equatable enums conservatively resubscribe. Reflection is bounded to 64
levels. This limited fallback does not implement SwiftUI's complete graph comparison.

Focused tests cover equivalent/changed publishers, action replacement, retained text
field identity, child representation changes, plain class-backed source identity,
teardown cancellation, background delivery and accepted queued work after teardown.
The owned implementation and native SDK lifecycle tests pass on Mac. Native SDK mode
omits NSTextField inspection because Apple's renderer does not expose that class;
the Darling SDK client retains those checks and passed in run 530.

Remaining work includes complete graph dependency tracking and broader publisher
comparison semantics. The notification provider implements Word's legacy Combine
extension namespace; the newer Foundation extension namespace remains separate work.
