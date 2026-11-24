# Office document-controller compatibility

`AppIntents/src/OfficeDocumentCompatibility.mm` supplies Office-specific
`NSDocumentController` selectors used by the current Word for Mac runtime. It
stores custom opening settings per URL and strongly retains the pending document.
Replacing the pending document retains the new value before releasing the old
value, including when the new document was owned only by the previous document.
The same-object fast path remains.

`fileOpenUserOperation` preserves the existing nontrivial two-pointer C++ return
ABI and returns its empty value. It does not initialize Office internals. The
obsolete 16.112.4 private-offset initialization chain and exact-UUID executable
instruction patch have been removed. Older versions are not supported by those
removed workarounds; the compatibility target remains the newest Word for Mac.

`tests/appkit/OfficeDocumentCategories.mm` is an independent client compiled
against Apple's SDK with explicit declarations for these Office selectors. They
are not Apple `NSDocumentController` private API parity. The `ordinary` argument
checks settings isolation, nil inputs, payload ownership after an autorelease
pool drains, pending-document retention/replacement/clearing and the encoded
nontrivial C++ return/copy/destructor boundary. `borrowed` checks that replacing a
pending owner with its borrowed child keeps the child alive until cleared.

Actual private Darling provider tests passed both modes. The old setter fails
`borrowed`; removing the obsolete initialization leaves `ordinary` behavior
unchanged. These controls do not establish complete Word opening/editing/saving
behavior. The full current Word launch remains the integration gate.
