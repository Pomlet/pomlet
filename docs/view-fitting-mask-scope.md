# Dimension constraints across manual sizing scopes

Fitting constraint collection tracks flexible width and height separately. The
query root and nontranslating views begin local scopes. A translating descendant
passes a dimension constraint to that scope only when the corresponding flexible
size bit reaches it. Flexible margins do not substitute for flexible size.

The rule applies to the first attribute of an owned constraint. A width/height
ratio can participate through width while an independent height minimum remains
local. An external leading constraint does not enroll those dimension minima.
Retained equations keep their original coefficients and priorities; required
constraints remain active on their original owners. The solver and autoresizing
spring strengths are unchanged.

`tests/appkit/ViewFittingMaskScope.m` runs the same eight cases against native
AppKit and Darling. It covers the four size masks, a flexible margin, an
independent nontranslating layer, a coupled ratio and an external leading row.
All fitting queries preserve every frame and the authored required constraints.
The existing 270 fitting matrix records remain unchanged.

The fixture attaches an unshown window and resets all four frames to zero before
querying, without a layout pass. This isolates identical input geometry: the
legacy frame heuristic otherwise changes the leaf's height first. These are
query tests, not proof of native frame layout or autoresizing reference epochs.

The Word failure motivating this rule had a fixed zero-size manual host whose
flexible descendants owned required 320-by-240 minima. Collecting those minima
into the outer solve contradicted the host's fixed-size mask. Native fitting
keeps those minima local while querying the host itself still measures them.
This scoped collection fixes that conflict without weakening the minima.

General positional scope rules and complex affine participation are outside the
measured cases. Private affine rows currently use their first anchor attribute.
