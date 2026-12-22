# Tooltip teardown and activation

Removing the active tooltip tracking area cancels its delayed popup, hides the
shared tooltip window and clears its weak area reference. Removing areas from
another view leaves the active tooltip alone. The same cleanup runs for removal
of all tooltip areas and view deallocation.

Window activation invalidates the tracking collection, including tooltip areas
previously omitted while the application was inactive.

`tests/appkit/TooltipDisplay.m` is an actual Darling X11 hover fixture. Run it on an isolated
Xvfb display with a titled window and explicit X focus: bare Xvfb has no window
manager to give the application focus. After each READY marker, move the
pointer out and back inside the fixture. The initial phase enters before focus,
then focuses and reenters to check activation cache rebuilding. The pending
phase must enter within 400 ms and clears the area before the 2 s popup delay.

The fixture checks actual popup visibility and text, clearing help, removal of
one region, unrelated-window preservation, cancellation before display and
actual view deallocation after draining autorelease references. Pointer motion
and focus occur only on the isolated test display.
