# Opaque little-endian bitmap writes

Onyx's BGRX8888 surface writer now supports none-skip-first alpha with the existing little-endian byte orders. It writes blue, green and red channels, and stores a deterministic255 in the unused byte. The existing image reader treats this format as opaque. Generic float-span conversion reaches the new byte writer; previously it called a null writer.

`tests/coregraphics-sdk/OpaqueBitmap.swift` uses source colors created in the bitmap's own color space. This isolates channel-order testing from color conversion: the original GenericRGB convenience colors produced native DeviceRGB bytes [0,38,255], [0,249,0] and [255,51,4], so those original source colors could not justify exact raw channel assertions. Assertions remain strict after matching source/context spaces.

The genuine SDK fixture passes natively and on Darling: raw B/G/R channel mapping, source-over half-alpha red against opaque black, alpha255 after image conversion, and snapshot pixels surviving source redraw. The previous provider crashes in the null surface writer; the CALayer matrix marker/GDB identifies noneSkipFirst+little32 info8198, whereas three premultiplied-first cases complete. No existing glyph, viewport, reflection, gradient or shadow object is replaced.
