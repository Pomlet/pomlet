# CoreText kerning attribute name

Native kCTKernAttributeName is NSKern. The old constant's value did not match the
native key used by SDK clients and bridged attributed strings. The correction
changes only that string constant. A native attribute oracle confirms explicit
kern contributes to every glyph advance, including the last; the separate text
layout fixture checks actual mixed-run placement and colored output.

The focused KernConstant fixture fails the original implementation and passes
the corrected candidate, comparing directly with the measured native NSKern key.
