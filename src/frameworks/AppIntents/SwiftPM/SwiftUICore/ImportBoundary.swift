// Build-only import boundary for AppKit SDK 26.2.
// Its Swift overlay imports SwiftUICore without referencing any declarations.
// Keep genuine SDK SwiftUICore implementations out of the replacement SwiftUI
// compiler context. This target supplies no runtime API or implementation.
