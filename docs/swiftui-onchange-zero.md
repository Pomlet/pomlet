# Zero-argument change actions

`onChange(of:initial:_:)` with a zero-argument callback uses the existing native two-value change controller and retains an adapter that invokes the supplied action. Initial delivery defaults to false; equality suppresses repeated values, and initial delivery occurs once when requested on the first mount.

The owned and SDK regressions check default suppression, initial delivery, callback order across updates, equality, native root identity and captured-owner cleanup. This overload emits the genuine opaque return descriptor that SDK-built clients import.
