# Core Spotlight named-index construction

The compatibility provider adds `initWithName:`, `initWithName:protectionClass:`, `defaultSearchableIndex`, `indexDelegate`, and `isIndexingAvailable` to the existing `CSSearchableIndex` class. It is a category library, preserving the deployed AppIntents framework and its unrelated compatibility classes.

A private associated state copies the name and protection class. The state owns a zeroing weak delegate slot using the public Objective-C runtime `objc_storeWeak` and `objc_loadWeak` APIs under manual reference counting. Lazy state creation is synchronized on the index. Associated-object ownership releases the state when the index dies; the category does not override index deallocation. The default index has process-wide singleton identity.

There is no Spotlight indexing backend. `isIndexingAvailable` returns `NO`. `indexSearchableItems:completionHandler:` queues one asynchronous completion with a non-nil `NSError` in the real `CSIndexErrorDomain` string constant, code `CSIndexErrorCodeIndexingUnsupported` (-1005). It does not inspect, journal or retain the items, and does not retain the index for this response. Nil callbacks are accepted. Deletion, batching and successful search results remain unsupported. Native fixtures never request indexing or deletion.

## Build and test

Use the Linux Darwin compiler settings in [darwin-swift-builds.md](darwin-swift-builds.md). Build the provider and fixtures with:

```nu
with-env {ORIEL_SWIFT_MODE: build-tests} { tools/build-core-spotlight-runtime }
```

The builder produces the provider plus native, SDK and owned `NamedIndex`, `IndexingUnavailable` and `SearchableItems` fixtures. Native `verify` mode runs only the genuine SDK control, without linking or loading the category provider. The category is intended for Darling's empty compatibility class, and must not be inserted into Apple's implementation on the Mac.

On Darling, use the existing flat namespace configuration. Preserve the earlier genuine Swift provider list, then append `/System/Library/Frameworks/AppIntents.framework/Versions/A/AppIntents` followed by `libOrielCoreSpotlightRuntime.dylib`. Do not put AppIntents first overall: its legacy Swift stub exports must not shadow genuine providers. AppIntents owns the actual Objective-C class; the current CoreSpotlight generated class export points to its generic stub address and cannot register this category by itself. The owned fixture includes the provider source and inserts only the canonical AppIntents class owner.

The SDK and owned fixtures pass construction, singleton identity, nested autorelease pools, delegate zeroing after release, and index teardown while a delegate survives. The owned fixture additionally checks copied private storage and weak associated-state release. Genuine Mac SDK controls pass without the category provider loaded. The indexing fixture additionally checks the typed domain constant, exact-once error completion on a different thread, captured-object release after caller-pool drainage, retained error validity after callback-pool drainage, nil handlers and index release before callback work. It uses semaphores rather than assuming GCD waits until caller return. Its genuine native control only reads the error-domain metadata and never requests indexing. These gates prove object ownership and honest unavailable-backend errors, not backend indexing.

## Word evidence

Word 16.113.1's return address `0x1002ad1be` follows `_objc_msgSend` at `0x1002ad1b9`. Static chained-fixup resolution identifies `_OBJC_CLASS_$_CSSearchableIndex`, allocated with `_objc_allocWithZone`, and selector `initWithName:`. The previous compatibility class has no such initializer, causing an Objective-C exception followed by failure during unwinding. This provider implements that missing construction boundary; it does not change libunwind.

Word subsequently reached `indexSearchableItems:completionHandler:` at call `0x1002ad2f4`, return `0x1002ad2f9`, after the named constructor succeeded. The asynchronous error boundary implements that next proven request without fabricating index success.

## Searchable attributes and items

`SearchableItems.m` adds a narrowly scoped model to the existing AppIntents-owned `CSSearchableItemAttributeSet` and `CSSearchableItem` classes. Both categories explicitly adopt `NSCopying`; they do not advertise secure coding. Associated typed state is released with each owning object, without overriding its deallocation.

The modern `initWithContentType:` accepts a genuine `UTType` and stores its identifier through the legacy constructor. The legacy constructor retains its string input; subsequent `contentType` setters copy. The nullable document `identifier` is copied and independent of an item’s `uniqueIdentifier`; constructors and setters for item IDs leave it unchanged. Attribute and item copies preserve its snapshot. Title, display name, creator and content description strings, the keyword array and thumbnail data are copied. Display name is independent of title. Creation and modification dates and file-size numbers are retained. The keyword array copy is shallow. Optional fields default to nil and can be cleared. Attribute copies have independent storage but retain the existing field values, including a mutable legacy constructor string.

An item retains its attributes. Copied identifiers live in attribute metadata: two items sharing one attribute set also share identifier changes. A nil unique identifier generates a UUID; a nil domain identifier leaves existing attribute metadata unchanged, or nil on fresh attributes. Item copies clone the attributes, separating future changes. These details follow native SDK controls, rather than assuming independent item identifier storage.

The scoped model does not implement replacement of `attributeSet`, expiration defaults, coding, querying, deletion or successful indexing. The existing asynchronous indexing-unavailable error remains unchanged.

For the modern constructor, preserve the genuine UniformTypeIdentifiers provider and its Foundation metadata/conformance dependencies before AppIntents and the category in the Darling provider list. The new Darling gates preserve the full Word749 provider list; inserting only UniformTypeIdentifiers and AppIntents fails to load the required Foundation `ReferenceType` protocol witness metadata. SDK fixtures load the candidate category; owned fixtures compile the same source and omit that inserted category. The new fixture checks real modern type construction, defaults, typed getters, mutable input copying, shallow attribute copies, shared identifiers, independent item copies, NSCopying runtime conformance and teardown after autorelease pool drainage. The owned fixture additionally observes destruction of both private associated states with zeroing weak slots.

Word 16.113.1's bounded indexer path imports `initWithContentType:` at `0x1002c12cc` and `initWithUniqueIdentifier:domainIdentifier:attributeSet:` at `0x1002c15d8`, with the eight scoped fields. Word749 failed at the former constructor after the earlier type and icon stages succeeded. This model covers that object-construction contract; fixture success alone does not establish usable Word document rendering.

Word750 subsequently reached the document `setIdentifier:` request, which is distinct from the item unique identifier. A native control confirmed nil defaults, copied mutable input, independent item IDs and preserved attribute/item copy snapshots. The focused SDK baseline reaches the missing document-identifier selector; the extended native, candidate SDK and owned fixtures pass those contracts.

Word751 next requested `setContentModificationDate:`. Its nullable date property retains the supplied object, and attribute/item copies retain the same date in independent storage, matching native SDK controls. The same bounded Word attribute receiver next requests `setDisplayName:` at `0x1002c139f`; its nullable copied string is independent of title and preserved by attribute/item copies. The baseline fixture identifies both missing modification-date and display-name selectors; the candidate preserves the existing identifier and unavailable-indexing contracts.

The bounded Word item path also calls public `setIsUpdate:` at `0x1002c1616`. Its BOOL defaults to `NO` on fresh attributes, is shared by items retaining the same attributes, and survives attribute/item copies. Constructing another item preserves the inherited flag. A copied item has independent subsequent flag changes; this model flag does not enable an indexing backend.
