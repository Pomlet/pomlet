# SwiftUI scroll documents start at the visual top

NativeScrollController now retains a private flipped NativeScrollDocumentView
around its mounted child. The wrapper supplies SwiftUI's top-oriented document
coordinates; it does not change LayerContainer or the child view's coordinate
system. The wrapper and child are fitted to the existing measured document size.
Same-content updates retain the wrapper, child controller/coordinator and scroll
offset. Content removal/dismantle continues through the original mounted child.

A native SDK offscreen pixel oracle rendered a layered VStack of three 300px
stripes in an 80px viewport. Native SwiftUI's flipped DocumentView initially shows
the first/red stripe. The prior unflipped LayerContainer document initially showed
the last/blue stripe at the same zero scroll offset.

The owned candidate now shows red initially. Scrolling to top-oriented y820 shows
blue, and a same-content update retains document identity and offset 820. Existing
ScrollView axes/root-update/coordinator-cleanup checks passed unchanged. This is
pixel evidence rather than an inference from frame coordinates.

No global AppKit flipping behavior or viewport/document measurement policy changes.
Actual Word deployment/capture remains a separate gate owned by the parent workflow.
