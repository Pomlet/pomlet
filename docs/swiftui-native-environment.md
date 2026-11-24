# Native representable environment scopes

NativeEnvironmentScope keeps the current environment on the main actor and restores nested scopes with defer, including throwing bodies. Each mounted controller retains a NativeEnvironmentSnapshot. Parent updates refresh it while an explicit scope is active; independent updates reuse the retained snapshot instead of replacing it with the default ambient environment.

HostedControllerMount keeps its coordinator stable and creates a fresh typed representable Context for updates. NativeSingleContentController and NativeLayersController restore their bound environments around child updates. Timeline's render method restores the environment before evaluating its content builder, so independent render callbacks inherit the same environment as their mounted descendants. This change does not alter EnvironmentValues storage or its font box.

NativeEnvironment.swift verifies nested/throwing restoration, fresh environments on reused mounts, coordinator identity, independent Timeline builders and subscription-controller updates, and captured Color storage ownership. The isolated HEAD-owned native probe passes. The grid measurement helper can use the same retained coordinator and snapshot when evaluating the latest content.

This is internal renderer plumbing. Foreground style resolution and other environment-producing modifiers are separate changes; no new visual effect is claimed here.
