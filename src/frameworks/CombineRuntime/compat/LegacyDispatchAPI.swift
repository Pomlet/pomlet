// Compile-only module boundary: this provider uses no Swift Dispatch APIs.
// Prevent the current SDK's Dispatch overlay importing its newer Foundation/Combine cycle.
// No declarations or implementations from this module are linked or deployed.
@_exported import Dispatch // Underlying Clang module only.
