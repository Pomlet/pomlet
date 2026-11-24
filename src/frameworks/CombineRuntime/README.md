# Combine compatibility provider

This independent provider implements the SDK-shaped Publisher/Subscriber,
Subscription/Cancellable and identity protocols, and Subscribers.Demand and
Completion. Its Swift module is named Combine; Swift generates genuine protocol
descriptors, metadata, conformances and ownership operations.

Build on a Mac with the macOS SDK:

```sh
tools/build-combine-runtime /tmp/oriel-compat/libOrielCombineObservable.dylib
```

The builder also emits Combine.swiftmodule. SDK clients compile against Apple's
SDK separately; run the generated CombineCore-combine-sdk-test in Darling with
this provider in the existing compatibility library insertion set. Building
alone does not install or change Darling.

## Verification

The focused tests cover generic publisher/subscriber calls, inherited protocol
witnesses, subscription requests/cancellation, object identity and lifetime,
Demand's frozen eight-byte representation and arithmetic, and Codable roundtrips.
A Mac-only diagnostic compares protocol signature counts and requirement kinds
with the native framework. Child process tests compare native SDK/provider Demand
underflow and overflow behavior, including intentional underflow preconditions.

The public interfaces and native behavior were verified against macOS SDK 26.2,
Swift 6.2.4, targeting x86_64 macOS 14. Source implementations are local; no Apple
framework implementation is vendored.

Darling SDK probe 510 passed generic protocol dispatch, inherited witnesses,
requests, cancellation, identities and ownership. The separate Demand/Completion
Codable assertions passed in Darling probe 517 after loading the compiler-generated
NSObject equality provider before generated stubs. Without that provider, Swift
object equality incorrectly rejects valid numbers during exact integer conversion.
Native Mac Codable tests also pass.

## Limits

Published and ObservableObject retain the preceding compatibility implementation
and storage layouts. Published.Publisher does not yet conform to Publisher, its
projected getter does not provide a live value stream, and ObservableObjectPublisher
receive/send do not deliver events. This commit does not claim a complete Combine
framework. Native SwiftUI subscription lifecycles remain separate work.

Loading this provider alongside Apple's real Combine on a Mac reports the existing
duplicate ObservableObjectPublisher Objective-C class name. The tests avoid using
that class as an event source; its name and storage were preserved for the existing
Word compatibility ABI.

## Notification publishers

The provider implements NotificationCenter.Publisher in the legacy Combine
extension namespace imported by Word. Its constructor, metadata, publisher(for:),
Equatable conformance and typed Publisher witness are genuine Swift exports.
The newer Foundation extension namespace used by SDK 26.2 is not implemented;
the current SDK regression exercises public Subscriber witnesses through a unique
compatibility SPI, while the typed legacy client imports Word's direct API symbols.

Notification delivery uses the real Foundation observer API, finite/unlimited
demand, name/center/object filtering and cancellation. Demand is reserved when a
post arrives. Callbacks run synchronously on the posting thread and serialize
across threads, with same-thread recursion. Already accepted callbacks survive
cancellation; later posts are ignored. No condition is held during user callbacks
or Foundation observer removal. Subscriber/filter deinitializers run after unlocking.

Two compile-only modules describe the installed Foundation Notification/String
bridges and expose underlying C Dispatch. They are never linked or deployed.
Notification's installed layout was verified as size/stride 48 with strong mutable
name, object and userInfo fields. String bridge declarations are essential to the
Clang notification-name enum's correct ownership operations. The builder keeps
these headers in a separate directory from deployed libraries. Core client tests
use a separate module interface containing only the unchanged Core/Observable
APIs, avoiding the current SDK Foundation-to-Combine import cycle while linking
the full provider library. Legacy notification clients use the complete module
and matching compile-only Foundation interface.

Verification: actual SDK/native behavior probes, owned legacy API and actual SDK
generic Subscriber SPI tests pass on Mac. Darling runs 522/523 passed filtering,
demand, recursion, lifetime, concurrent serialization and accepted delivery after
cancellation; existing Core SDK regression 524 also passed. The unique pending-
delivery SPI lets cancellation tests observe reservation before canceling instead
of assuming thread scheduling from a sleep.
