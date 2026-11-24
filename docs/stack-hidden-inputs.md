# Hidden arranged stack inputs

NSView notifies its immediate parent through a private no-op hook only when
hidden changes. NSStackView marks constraints pending only for an arranged child
when detachesHiddenViewsYES. It does not automatically mark layout pending.
Unchanged assignments, ordinary children and detachesNO leave a settled stack's
pending flags unchanged. Display/transform work and viewDidHide/viewDidUnhide
callbacks still run only for actual changes. No public API or fields are added.

The public detachedViews getter returns a snapshot of currently hidden arranged
views when detachesYES. Plain subviews do not appear. This covers the basic input
state only: native physical detach/reattach and policy-transition bookkeeping
remain deferred. In particular, native YES→NO transitions can retain detached
metadata after removing hidden children from the actual hierarchy. This derived
getter does not claim parity for those transitional states.

`tools/build-constraint-update-test` builds the shared StackHiddenState-sdk-test.
Its helper runs actual constraint and layout passes and asserts clean flags
before each mutation. Native and candidate controls cover changed arranged
children (constraintsYES/layoutNO), unchanged values and ordinary children
(NO/NO), detachesNO (NO/NO), retained snapshots and external removal. All tests
are unshown. Visibility-priority callback tests separately verify that explicit
application invalidations survive the setter's target guard.

The earlier fixture assigned NO to the pending setters to clear them. Native
setters ignore NO, so those assertions ran with unsettled flags and did not
prove that unchanged/ordinary-child assignments invalidate layout. The revised
fixture and implementation supersede that inference; the pre-fix candidate
fails the settled layout assertion.

Generator integration is separate. Native detachesYES excludes hidden members
from visible chains but preserves their intrinsic dimensions and emits two soft
NSStackView.Detached origin rows per hidden view: LEFT1==stack.LEFT1 and
TOP3==stack.TOP3, multiplier1/constant0/priority250exact. There are no hidden
width/height-zero rows. detachesNO continues including hidden members normally.
