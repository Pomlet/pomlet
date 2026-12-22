# Pattern-color image ownership

`NSColor_CGColor` retains its pattern-image ivar independently of the retained
CGColor. `CGPatternGetImage` returns borrowed pattern callback information;
releasing the CGColor can invoke the callback that releases the pattern's image.
The ivar must therefore own a reference before its separate deallocation release.

Without that reference, an autorelease-pool drain crashes in
`-[NSColor_CGColor dealloc]` when it releases `NSColor._pattern` after
`CGColorRelease` already freed the image.

## Lifetime regression

Compile `tests/appkit/PatternColorLifetime.m` against the macOS SDK with manual
reference counting (the default Objective-C mode), linking AppKit. For the Darling
regression also define `POMLET_OWNED`. Run the unmodified binary on native macOS;
run the owned binary with the AppKit under test selected by `DYLD_FRAMEWORK_PATH`.
Neither fixture opens a window or flushes a graphics context.

Example Linux cross-build using the provisioned SDK and linker:

```nu
clang -target x86_64-apple-macosx14.0 -isysroot $env.POMLET_DARWIN_SDK -fuse-ld=$env.POMLET_DARWIN_LINKER -Wl,-platform_version,macos,14.0,26.2 -framework AppKit -DPOMLET_OWNED tests/appkit/PatternColorLifetime.m -o OUTPUT_DIRECTORY/PatternColorLifetime-owned
```

The fixture checks caller-owned image survival after a nested color pool drains,
retained-color image access after the caller releases the image, and final pool
cleanup when the caller releases its image first. Native AppKit may copy the
image; only the owned regression checks identity and the shared-image reference
count. The deallocation counter counts the original image, excluding native
copies of its subclass.

Without the retain, Darling exits 21 on premature caller-image deallocation;
the corrected provider passes all three cases. The Linux-built native SDK
control passes all three public lifetime cases on macOS.
