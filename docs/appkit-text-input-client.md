# Client-backed text input

`NSTextInputContext.initWithClient:`, `client`, and `handleEvent:` use a weak client and the existing keyboard-binding interpreter. Modern insertion supplies `{NSNotFound, 0}`. A handled result requires an insertion or command callback. Key-down and key-up handling, backspace normalization, and the command `noop:` callback follow the measured native controls. Non-key events return `NO` in this slice.

Compatible modern and legacy text-client views receive a stable associated context; ordinary views continue to return `nil`. The context does not retain its client. `NSResponder.interpretKeyEvents:` shares the interpreter while retaining its existing legacy filtering and callbacks.

## Verification

The unchanged public SDK fixture passed on the restricted native Mac account and the private Darling candidate. It checks two independent clients, exact insertion/command callbacks, weak ownership after autorelease pools drain, ordinary views, stable modern/legacy view contexts, and legacy insertion. The Darling variant additionally checks dead-client safety and historical responder filtering. The canonical baseline fails with the missing `initWithClient:` selector. No application initialization, activation, window ordering, or event posting is needed.

Build with `tools/build-text-input-client-tests OUTPUT_DIRECTORY`. `TextInputClient-sdk-test` is the common native control; `TextInputClient-darling-test` adds the existing responder-path controls.

The cached baseline relink is byte-identical to AppKit `37e710d0987ad5fcfecf8ad39e5282033ce5d98562176069ea2e290e51c424ad`. Private candidate `2a9410d2aee60e00f125c72ebcbdc92f04d9640dcab7362f561be8306a0c3bc2` changes only `NSTextInput`, `NSResponder`, and `NSView` among 334 resolved objects; 331 remain unchanged.

All old export names and flags remain. The x64 context gains one weak-slot ivar export, offset 8, and grows from 8 to 16 bytes. Existing NSResponder and all 58 NSView ivar offsets and instance sizes are unchanged. The legacy i386 slice has no corresponding class metadata, so its unchanged exports do not establish class-size parity. Both slices add only the expected `objc_loadWeakRetained` import; dependencies remain unchanged.

## Limits

This is direct client interpretation and a per-view bridge, not an input-method service or activation lifecycle implementation. The restricted native activation control could not establish current-context behavior because its auxiliary XPC connection was interrupted. The existing clientless `currentInputContext` fallback is preserved, with no first-responder recovery.

In Word 16.113.1, document events reached the genuine context of
`TIDTextInputDriverView`. A bounded observer confirmed that
`insertText:replacementRange:` forwarded to a C++ driver and returned normally.
No visible text change was established; editing, saving and reopening remain
unproved.
