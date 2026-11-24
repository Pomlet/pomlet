# Accessibility interaction attachment constructors

The exact SDK View.accessibilityRespondsToUserInteraction(Bool) API returns an
initialized ModifiedContent<Self, AccessibilityAttachmentModifier>. Its default
argument is true. The specialized ModifiedContent overload updates the existing
attachment without nesting another modifier. The optional requested flag is
retained with the other attachment fields; copying and updating it preserves
labels, values, identifiers, traits and callback ownership.

Word 16.113.1 calls this constructor in its comparison-table row at mso99
0x101e5c4, passing false and an indirect result buffer. The previous compatibility
alias returned without writing that buffer. A later tuple copy retained garbage
as the modifier's hint Text array, causing the observed swift_retain crash.

The native SDK oracle confirms both signatures, coalescing and default argument.
Its nonfrozen modifier has 16-byte native storage; the owned modifier's resilient
metadata and typed constructors provide its own layout. No retain suppression
or field-size workaround is used.

The owned fixture checks initialized storage, false/true replacement, preserved
fields, copies, callback ARC and actual hosted text identity. The SDK fixture
recreates the two-child VStack shape used by Word, copies it, mounts two native
text fields, updates them and checks both callback generations are released.
Native platform accessibility effects remain pending, as for the existing
attachment APIs; these gates prove construction, ownership and mounted content.
