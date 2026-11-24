# StoreKit Product catalog failure

The unified StoreKit Swift source implements genuine nonfrozen Product metadata with immutable owned catalog records, ProductType values, core property getters, structural backing equality/Hashable, Identifiable, Sendable and debug descriptions. The same module now also owns Transaction, VerificationResult, AppStore, Storefront and AppTransaction; see [StoreKit owned core](storekit-owned-core.md). Transaction records use typed fields rather than historical frozen padding. The build compiles it into `libswiftStoreKit.dylib`, which StoreKit.framework re-exports (x86_64 only), so apps bind the Swift API "from StoreKit" without fallback aliases. Purchases, subscription status and catalog lookups throw `StoreKitError.unsupported`; the subscription, offer, period and purchase-option types exist so their metadata and getters bind. Intro-offer eligibility answers `false` (GUESS).

Product.products(for:) has the exact generic Collection<String>, async throws signature, including compiler-generated async function metadata. This runtime has no StoreKit catalog service, so lookup throws StoreKitError.unsupported. It does not fabricate products, an empty successful inventory, purchases or external requests. StoreKitError has the SDK's typed cases and retained error payloads. Storefront.current is absent, AppStore.sync and AppTransaction.shared throw unsupported, and transaction sequences finish without events because there is no transaction source. This is not a service-confirmed purchase or entitlement result.

Owned tests exercise typed product copies/backing equality, error payload copy/throw/catch/ARC and actual async unsupported lookup with a retained custom collection. Added Core/Records tests cover frozen verification cases and ownership, unsupported async operations, empty sequences and typed private transaction records. Private record construction is enabled only for Product/Records fixtures. SDK fixtures require genuine unsupported failure/catch and collection capture release in the Darling branch; native reference execution uses the branch without backend requests. Availability checks are disabled only for SDK fixtures referencing the case introduced in macOS15.4 while targeting macOS14.

`tools/build-storekit-product-runtime` preserves its default library and Product fixture names. `ORIEL_SWIFT_MODE=build` compiles the provider only; `build-tests` also compiles owned Product/Core/Records and Darling SDK Product/Core fixtures without executing them. `verify` requires macOS, runs owned provider fixtures and compiles/runs separate SDK reference fixtures without `ORIEL_DARLING`. The Darling SDK binaries are compiled in verify mode for later compatibility testing and are never executed against native StoreKit.

Linux crosscompiled owned and SDK Product/Core/Records gates pass in Darling, including detached generic async failure/catch and capture ARC. Generated compatibility aliases initially shadowed genuine libswift_Concurrency metadata and task creation APIs; verified export-trie intersection cleanup restores the genuine exports while preserving unrelated symbols. Completion assertions were unchanged.

## Transaction metadata during Word startup

Word 16.113.4 constructs `Optional<StoreKit.Transaction>` metadata while building
its UI. A stale installed framework still mapped Transaction's metadata accessor
to an empty C function; its null result crashed the Swift metadata runtime. Those
C aliases are gone: StoreKit.framework re-exports the real Swift module.

The SDK client `TransactionMetadata.swift` forces generic optional metadata for
both Transaction and AppTransaction without creating purchases or signed records.
It fails against the stale installed provider and passes with the Debug Swift
provider. Existing SDK Product and Core controls also pass. The builder includes
this control and gives the dylib a relocatable `@rpath` install name.

With that provider loaded, Word 16.113.4 reaches a document window displaying
“Hello from Darling” using the final per-file Debug SwiftUI build. This closes the
captured null-metadata crash, not the remaining toolbar, activation, input or
complete rendering gaps.
