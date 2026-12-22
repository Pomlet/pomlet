# Checked CoreUI image facade

`PomletAssetCatalog` is a private Objective-C++ facade over `CheckedCatalog`. It owns an immutable file snapshot and serializes exact 100/200 scale lookups. Errors distinguish missing names, unsupported variants, malformed input, bounds, decode failures and file changes. It uses the committed checked BOM reader and bundled LZFSE decoder; unsupported formats produce an error.

The file cap is 64 MiB. Opening compares pathname and open-file-descriptor device/inode/size plus nanosecond mtime/ctime before and after the bounded read; byte count must equal the verified size. Ordinary replacement or mutation invalidates the snapshot. This does not promise an atomic snapshot against adversarial writes restoring metadata. The checked reader bounds its atlas cache to 16 MiB per catalog.

A representation owns its CGImage and point size; the image getter is borrowed. CGImages own copied CFData-backed crop bytes and survive catalog teardown. URL, fingerprint and C++ reader are owned by a typed private PIMPL, supporting both the fragile i386 and x86_64 Objective-C ABIs. No Apple private class layout is reproduced.

Decoded BGRA bytes are converted to RGBA. Native source info 1/default byte order is used for RGB premultiplied alpha. Gray pairs use NoneSkipLast only when every stored alpha byte is 255; other pairs retain premultiplied alpha. Public native controls prove original transparent GA/info 1 and positive opaque GA/info 5, template=false, with identical direct and NSImage-wrapped rendering. Default/32Big colored controls pass native and Darling. Named gray gamma2.2 and opaque gray-pair support are required CoreGraphics/Onyx prerequisites.

Build ownership is the declared CoreUI target: existing codec/catalog FAT OBJECTS, the facade `.mm`, and genuine Foundation/CoreGraphics/libc++ dependencies. The facade alone has hidden C++ visibility; its two Objective-C classes and NSString error-domain storage are exported explicitly. All 384 x86_64 and 237 i386 prior CoreUI exports retain their names and flags; only the classes/domain are added. Both architectures compile/link; runtime fixtures execute x86_64.

## Verification

`tools/build-coreui-catalog-runtime-tests OUTPUT` configures/builds the runtime CMake project. A Darwin compiler/SDK and linker can be provided with normal CMake arguments. `-DPOMLET_CATALOG_PROVIDER=PATH` enables the owned `CatalogFacade` executable (`tests/coreui/runtime/CatalogFacade.m`); `ColoredImage` (`tests/coreui/runtime/ColoredImage.c`) is a public SDK control.

A full 23,529,080-byte vendor application catalog passes exact-scale/logical-size, concurrent crops, file replacement, malformed input and retained-CGImage/pool teardown gates. Catalog/vendor fixture files are external inputs and are not committed. The existing standalone codec/reader tests continue to own malformed-byte and native crop parity coverage.
