# NSStackView membership prerequisites

The focused prerequisite restores native initWithFrame defaults: spacing8,
gravity-area distribution-1, horizontal orientation, centerY alignment and
detachesHiddenViewsYES. Ordinary initialization retains translatesMaskYES; the
factory alone sets the stack toNO. Arranged insertion sets children toNO.

Views/arrangedSubviews enumerate gravity order, excluding ordinary subviews.
Insertion at a global arranged index selects the corresponding existing gravity;
appending uses the last occupied gravity, defaulting to leading for an empty
stack. Moving between gravity groups preserves visibility priority. Removing
arranged membership keeps the ordinary child; external removal/reparenting
updates membership through the public removal hook. Removed visibility metadata
resets to1000 when the view is arranged again.

Spacing, distribution, alignment, orientation and detachesHiddenViews setters
mark constraints/layout pending, including unchanged values. Visibility setters
follow their separate effective-priority contract; see
[Stack visibility priorities](stack-visibility-priorities.md). Orientation
remaps valid cross-axis alignments using native-observed rules. Baseline
alignments remain unchanged. No new fields or public APIs were added.

`tools/build-constraint-update-test` builds `StackMembership-sdk-test`. The same
public-SDK source passes on native AppKit and the composed Darling provider. The
old provider fails the initial spacing default assertion. It checks defaults,
settings, group order, retained array snapshots, plain-child exclusion,
removeArranged retention, external removal/reparenting and visibility metadata.

This does not add generated constraints or change the existing manual layout
algorithm. Archive initialization, custom spacing, hidden-view detachment and
stack-specific hugging/clipping-priority stubs remain outside this prerequisite.
Invalid-state validation is not expanded. No Word behavior is claimed by these
unshown component fixtures.
