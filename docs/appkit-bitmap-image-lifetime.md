# Retained bitmap images

A CGImage returned from a bitmap representation must keep its pixels valid when retained beyond the bitmap owner and autorelease pool. Manually allocated bitmap planes were previously wrapped by a non-owning data provider, so destroying the representation freed storage still referenced by a retained image.

The image creation branch copies those bytes into NSData and uses a CFData-owned provider. Existing CGImage-backed representations and all format metadata remain unchanged. No class layout or public header changes are made.

The public SDK fixture `tests/appkit/BitmapImageLifetime.m` retains NSBitmapImageRep.CGImage, releases its bitmap owner and pool, exercises allocator reuse, then checks all 32 rendered RGBA bytes exactly. It also verifies eventual owner destruction. Native and the corrected provider pass with zero byte differences; the non-owning provider fails with 26 differences. Both architectures preserve exported names/flags, imports and dependencies. The drawing-handler regression (`tests/appkit/ImageHandlerLifetime.m`) also passes all 16 masked pixel checks when run with application and main-run-loop bootstrap.
