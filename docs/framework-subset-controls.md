# Framework subset controls

`tests/frameworks/RemainingSubset.m` is an Apple SDK client, selected by exactly
one `TEST_CONTACTS`, `TEST_COREIMAGE`, `TEST_COREVIDEO`, `TEST_UTI`,
`TEST_NOTIFICATION` or `TEST_WEBKIT` definition. Link Foundation and the selected
framework; compile without ARC and with blocks enabled. Compile
`tests/imageio/ImageSourceSubset.m` separately against ImageIO, CoreGraphics
and Foundation. Keep assertions enabled.

These controls passed in Darling against private rebuilt providers whose paths
were verified with `DYLD_PRINT_LIBRARIES`:

- Contacts: identifier key only.
- CoreImage: KVC storage, removal, reset and input-image passthrough.
- CoreVideo: synthetic monotonic time, invalid-version/output canaries and
  retained callback captures. No callback delivery.
- UTType: supplied-parent transitivity, equality and strict subtype/supertype.
- UserNotifications: singleton and zeroing weak delegate lifetime/replacement.
- WebKit: concurrent world identity, names, release and preferences.
- ImageIO: partial-to-complete owned PNG data, index bounds, bounded aspect-fit
  thumbnail dimensions, pixels and invalid-size controls.

Original-source controls fail strict UTI comparison, weak delegate release,
WebKit world names and ImageIO index bounds. The original installed CoreVideo
provider fails timestamp-version validation. The private corrections pass.

These controls do not establish contact storage, image filtering, display-link
scheduling, the system type database, notification delivery, browser execution
or EXIF transforms. They do not establish a usable Word editor.
