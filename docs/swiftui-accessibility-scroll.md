# Accessibility scroll actions

`View.accessibilityScrollAction` and the specialized accessibility attachment overload retain the supplied `(Edge) -> Void` callback in the existing nonfrozen modifier. Replacing an action preserves other attachment values, and copied views preserve the child and callback ownership.

The owned regression uses a narrow `-disable-access-control` compiler flag to invoke the declared private callback and inspect the existing hidden value. It checks exact delivered edges, attachment preservation, child mounting and release; reflection checks that the callback field exists. The SDK regression uses only public APIs and checks exact return types, mounting and callback lifetime against the native SDK and Darling. Mounting does not generate accessibility events.

Native accessibility scroll event delivery remains pending; the registered callback is retained but not dispatched by the backend yet.
