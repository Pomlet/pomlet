# SwiftUI divider

`Divider` supplies genuine nonfrozen empty-type metadata and a `View` witness with
`Body == Never`. The native host mounts a separator view with intrinsic height
one point and paints a horizontal one-point line centered in its bounds.
It uses Cocotron's supported `controlShadowColor`; `separatorColor` is currently
unavailable there. Vertical orientation inside horizontal stacks and adaptive
appearance matching remain pending.

Both fixtures verify the zero-byte layout and draw through the public explicit
NSView display method into a transparent RGBA CGBitmapContext wrapped by
NSGraphicsContext. The SDK draws Apple's host; the owned fixture draws the mounted
separator. Each checks a nonzero alpha pixel from actual painting without using
NSImage capture, cache or TIFF conversion APIs.
