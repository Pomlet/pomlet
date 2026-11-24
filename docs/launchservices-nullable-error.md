# LaunchServices nullable error output

LSCopyDefaultApplicationURLForContentType checks whether the outError pointer
exists before writing an error. It does not inspect the caller's previous error
value and does not clear that value on success.

The native SDK fixture tests/launchservices/ResolverErrors.m checks six cases:
known/unknown type with NULL output, initially NULL output and a valid existing
error sentinel. Native and normal-namespace Darling results match: known success
preserves the sentinel, unknown returns application not found (-10814), and a
NULL error output is safe. The baseline ends after the first known/NULL-output
case at the following unknown/NULL-output call; the candidate passes all cases.

The patch changes only the resolver's two relevant pointer guards. It preserves
unrelated LaunchServices work and the existing resolver's registry/rank policy.
