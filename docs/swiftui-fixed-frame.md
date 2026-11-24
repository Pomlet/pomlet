# Fixed frame rendering

`_FrameLayout` retains its typed child controller and forwards proposals with the
specified width and height. Its reported size uses those fixed dimensions and
measures unspecified axes from the latest child content. Alignment positions the
child inside the frame; a child may report a larger size than its proposal.

Native Mac probes establish that negative fixed dimensions become zero and
nonfinite dimensions behave as unspecified. The native SDK and owned runtime
fixtures check proposal forwarding, both unspecified and fixed axes, overflowing
alignment, updates, resize, retained identity, pixel coverage, hit areas, and one
teardown. Native AppKit also paints overflowing descendants when
`clipsToBounds == false`, but event hit testing stays inside the ancestor bounds.

The Darling fixtures verify overflow through tightly allocated frames. AppKit's
`clipsToBounds` rendering fix preserves those pixels through unclipped parents,
including actual X11 windows. The window fixture checks clipping toggles,
movement, repainting old coverage, and resize with exact pixel rectangles.
Cached visibility follows the window output and explicit clipping ancestors;
event hit testing remains inside each view's bounds.

Flexible frames and `fixedSize` use separate layout modifiers and are not
implemented by this fixed frame wrapper.
