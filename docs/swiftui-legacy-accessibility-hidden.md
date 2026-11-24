# Legacy accessibility hidden values

Both legacy `accessibility(hidden:)` overloads emit genuine SDK-compatible functions and use the existing accessibility attachment helper. Applying the specialized overload changes only the hidden flag and preserves the stored child, callbacks and other attachment values.

The native SDK regression copies a resized Image with an accessibility callback, changes the hidden flag through the legacy API, and mounts/updates it with padding. The owned fixture checks declared private hidden values and retained callback delivery under a narrow test access flag. It constructs the SDK-equivalent `_PaddingLayout` payload directly because the public padding convenience API is not implemented in this runtime. Both fixtures verify ownership after a factory returns and release after copied views/controllers are destroyed.

Accessibility visibility integration in the backend remains pending, as for the existing modern attachment API. This method retains the declared accessibility value without hiding the displayed child or fabricating events.
