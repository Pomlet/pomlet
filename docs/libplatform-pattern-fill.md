# Pattern fills

The generic pattern4, pattern8 and pattern16 implementations seed the destination
with one pattern and replicate the initialized prefix in successively doubled
copies using the existing `_platform_memmove`. The final copy may be shorter.
Subtraction-based remaining lengths avoid pointer-end arithmetic, and zero length
returns before accessing either pointer. This does not promise overlapping source
and destination behavior or add a pattern snapshot.

Ordinary `_platform_memset` continues to create its four identical bytes and call
pattern4. No public interface, symbol or dependency changes are required.

## Controls

`tools/build-pattern-fill-tests <output-directory>` produces:

- `PatternFill-instrumented-test`, which compiles the real generic pattern and
  ordinary memset sources with an instrumented scalar memmove recipient. The
  declaration-only test header supplies their private function declarations.
- `PatternFill-sdk-test`, which calls public SDK pattern APIs and ordinary memset.
  It can run as a native libc oracle or against the selected Darling provider.

Both tests check disjoint nonuniform patterns, source/destination offsets 0–15,
lengths 0–65, odd and large lengths through 4 MiB, canaries, unchanged source
bytes, and source/destination guard pages. Ordinary memset checks truncation of
positive and negative integer values to one byte and its return pointer.

The instrumented test additionally checks NULL and unreadable source pointers
with zero length, and exact logarithmic memmove dispatch counts. Native pattern4
was observed to read its pattern even at zero length; the public SDK control uses
a valid readable pattern for zero length. No native parity claim covers invalid
zero-length source pointers.

The baseline passed byte correctness but failed the dispatch count: a 4 MiB
pattern4 fill made 1,048,576 memmove calls. The candidate requires 21 calls for
pattern4 and ordinary memset, 20 for pattern8 and 19 for pattern16. These counts
measure dispatch complexity, not wall-clock speed or overall Word performance.

The native public oracle and both canonical/private Darling public controls
passed with no application setup, windows or input. Darling executed the x86_64
slice; both production Intel slices compile and retain exports, imports and
library dependencies. An i386 runtime control has not been executed.

## Provider provenance

The canonical libplatform baseline was reproduced byte for byte from cached
objects using its existing historical build-directory LC_RPATH. This RPATH is
retained for the focused provider comparison. Only the generic pattern object
changes in the candidate. The captured Word stack motivates the fill acceleration
but does not establish that this change alone fixes rendering or interaction.
