# Pattern rendering

Onyx2D retains the base color space of an uncolored pattern and uses its
components to tint the callback's alpha coverage. Colored patterns retain their
callback colors and apply the color's alpha. Both byte and float span readers
sample the pattern image rather than substituting a solid color.

`tests/coregraphics/PatternAlpha.m` is a genuine Apple SDK client. Its
`fidelity8` and `fidelity32` modes each check 36 combinations of colored,
RGB, gray and CMYK patterns, color alpha and callback coverage. They check
premultiplied pixel components, component counts, retained base-space lifetime,
alpha-copy ownership and final callback release. `solid`, `colored` and
`render` preserve the existing controls.

The float mode uses SourceOut blending on an empty eight-bit RGBA destination
to exercise the float span reader. It does not test a float bitmap destination.
Pattern transforms and nonzero bounds remain outside this correction. CMYK
expectations follow the existing device conversion, not ColorSync profiles.

The prior alpha-copy provider fails both fidelity modes. The corrected provider
passes all 72 combinations and the existing controls in Darling. Both Mach-O
architectures retain the same exports and dependencies. This isolated result
does not prove Word's resize or input behavior.
