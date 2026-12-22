# StoreKit review request

`SKStoreReviewController` declares and implements the public void class method `requestReview`. The SDK contract explicitly permits a request to show no UI. Darling has no App Store review presentation backend, so this method returns without presenting anything or reporting review submission. It creates no application, window or background task. Existing instance forwarding remains unchanged.

`tests/storekit-sdk/StoreReview.m` checks the actual class method and its void, two-argument Objective-C signature. Its native `POMLET_NATIVE` control only inspects runtime metadata: it never invokes Apple's review API. The Darling SDK control binds the StoreKit framework under test through `DYLD_FRAMEWORK_PATH`, without inserting compatibility libraries. It repeats requests on the main thread and a GCD worker, and verifies that AppKit's `NSApplication` class was not loaded. The owned control compiles the production implementation under a private class name and links only Foundation, avoiding duplicate StoreKit class registration. Both controls print the method implementation's image path.

Build the framework with the existing StoreKit CMake target. Both x86_64 and i386 slices retain the prior public export names, install ID and dependencies; runtime controls cover x86_64 only. This method introduces no Swift exports.

Without this method the SDK fixture fails at the `+[SKStoreReviewController requestReview]` call; with it, the SDK and owned controls return normally with no review presentation. This verifies the optional review request contract, not a working App Store service.
