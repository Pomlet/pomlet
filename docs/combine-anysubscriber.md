# Subscriber type erasure

AnySubscriber preserves the SDK's frozen x86_64 storage: a box reference, three reflection/description closures, and CombineIdentifier (64 bytes, stride64, alignment8). The internal fixed-layout AnySubscriberBase, AnySubscriberBox and ClosureBasedAnySubscriber classes preserve field order and genuine virtual receive dispatch. Foundation inlines box allocation, so their metadata, offset and resilient-method exports are part of the required interface.

The Subscriber initializer retains its source, preserves its identifier and copies an already erased subscriber without another box. Subscription, input, returned demand and completion delegate directly. Description, custom mirror and playground description follow the source's respective protocols; otherwise they use the source type name and an empty source mirror. Closure construction creates a distinct identifier, default no-op subscription/completion handlers, `.none` demand and native anonymous descriptions. No automatic subscription cancellation is added.

The focused SDK and owned fixture verifies frozen layout, identifier preservation, dynamic description/reflection forwarding, values/demand/completion, default handlers, subscriber retention across copies and closure-capture release. Both fixtures pass natively and under Darling with the candidate provider.

The untouched SDK TimerDelivery fixture also passes under Darling using the genuine installed Foundation TimerPublisher: subscription, finite demand, three actual Date events, cancellation and retained subscriber release. This verifies Foundation's inlined private box allocation and virtual method dispatch in an actual workflow.

The Subject-based initializer is not provided by this change; the provider does not yet declare the Subject protocol.
