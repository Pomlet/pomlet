# Tooltips across layout and resizing

NSView.toolTip uses a tracking area with NSTrackingInVisibleRect. The collector
reads the current visible rectangle instead of a snapshot taken before layout.
Explicit addToolTipRect regions retain their caller-provided fixed rectangles.

The native `tests/appkit/TooltipResizeReference.m` probe observes that a tooltip set on a
zero-sized view persists across resizing; its native tracking rectangle remains
zero and its options include private tooltip flags. The provider uses the
public NSTrackingInVisibleRect contract rather than copying those private flags.

`tests/appkit/TooltipResize.m` exercises real X11 hover after setting help on a zero-sized view,
a 100-point mount and growth to 240 points without replacing the tracking area.
It checks hover in the newly added region and confirms an explicit 100-point
legacy region does not expand. It also verifies removal, pending cancellation,
unrelated-window preservation and actual deallocation.

Run this on an isolated Xvfb display. After READY, move to the fixture title bar
and wait for HIDDEN, then move into its content. The resized and legacyoutside
phases use x202; other positive phases use x62. The pending phase enters within
400ms. Use actual PASS markers and runtime PID termination, since the shell
launcher can return before its application exits.

The Darling run passes actual visibility and lifecycle assertions.
It does not establish native timing parity: the nominal 2-second popup was
observed after about 30 seconds, and later phases took minutes. This is the
separate confirmed Mach receive timeout conversion defect. The fixture waits
for actual visibility with a bounded monotonic deadline; its external driver
also needs generous phase deadlines until that server defect is repaired.
