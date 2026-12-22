# LaunchServices nullable error output

LSCopyDefaultApplicationURLForContentType checks whether the outError pointer
exists before writing an error. It does not inspect the caller's previous error
value and does not clear that value on success.

The native SDK fixture tests/launchservices/ResolverErrors.m checks six cases:
known/unknown type with NULL output, initially NULL output and a valid existing
error sentinel. Native and normal-namespace Darling results match: known success
preserves the sentinel, unknown returns application not found (-10814), and a
NULL error output is safe. The previous implementation stopped at the
unknown/NULL-output call; the corrected one passes all cases.

Only the resolver's two pointer guards change; its registry/rank policy is
unchanged.
