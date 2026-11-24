# Click gesture event delivery

NSView owns its attached recognizers. Duplicate addition is ignored; moving a
recognizer detaches it from its previous view. Recognizer view, target and
delegate references are zeroing weak references.

NSWindow delivers primary, secondary and other mouse events to enabled click
recognizers on the hit view and its ancestors, once per recognizer. Click
recognition uses the event click count, button mask, release hit testing and a
10-point movement tolerance. The default primary mouse delay suppresses accepted
tracking events; disabling that property allows underlying view delivery.
Delegates can reject an event before tracking or reject recognition.

The native and Darling ClickRegression fixture checks default values, counts
one/two, ended action state, duplicate attachment, disabled delivery, drag
cancellation, moving/removing recognizers and weak target/delegate teardown.

Touch input, full recognizer arbitration and replay of failed delayed events
remain unsupported. Only discrete click recognition is implemented here.
