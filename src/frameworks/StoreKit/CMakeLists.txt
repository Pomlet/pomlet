project(StoreKit)

remove_sdk_framework(StoreKit)

set(DYLIB_COMPAT_VERSION "1.0.0")
set(DYLIB_CURRENT_VERSION "379.0.0")

set(FRAMEWORK_VERSION "A")

generate_sdk_framework(StoreKit
    VERSION ${FRAMEWORK_VERSION}
    HEADER "include/StoreKit"
)

add_framework(StoreKit
    IOSSUPPORT_ALIAS
    FAT
    CURRENT_VERSION
    VERSION ${FRAMEWORK_VERSION}

    SOURCES
        src/StoreKit.m
        src/SKServiceProxy.m
        src/SKPaymentQueueClient.m
        src/SKProductSubscriptionPeriodInternal.m
        src/SKProductSubscriptionPeriod.m
        src/SKProduct.m
        src/SKProductInternal.m
        src/SKXPCConnection.m
        src/SKStoreReviewController.m
        src/SKProductsRequest.m
        src/SKProductsResponse.m
        src/SKProductsRequestInternal.m
        src/SKProductsResponseInternal.m
        src/SKPayment.m
        src/SKMutablePayment.m
        src/SKPaymentInternal.m
        src/SKDownloadInternal.m
        src/SKDownload.m
        src/SKDownloadChangeset.m
        src/SKPaymentTransaction.m
        src/SKPaymentTransactionInternal.m
        src/SKPaymentQueue.m
        src/SKPaymentQueueInternal.m
        src/SKRequest.m
        src/SKRequestInternal.m
        src/SKProductDiscountInternal.m
        src/SKProductDiscount.m
        src/SKReceiptRefreshRequest.m
        src/SKHandleInvalidReceiptRequest.m
        src/SKServiceClient.m
        src/SKPaymentDiscountInternal.m
        src/SKPaymentDiscount.m

    DEPENDENCIES
        system
        objc
        Foundation
)

# Since macOS 12 the Swift StoreKit API (Product, Transaction, AppStore) is part of StoreKit.framework, so
# apps import it "from StoreKit". StoreKit re-exports the Swift module built from src/StoreKitRuntime.swift.
if (SWIFT_TOOLCHAIN_FOUND)
    set(DARLING_SWIFT_STDLIB_MODULES "${CMAKE_SOURCE_DIR}/src/external/swift/stdlib-modules")
    set(DARLING_SWIFT_RUNTIME_DIR "${CMAKE_SOURCE_DIR}/src/external/swift")
    add_darling_swift_library(StoreKit
        SOURCES src/StoreKitRuntime.swift
        MODULES Foundation Dispatch CoreFoundation ObjectiveC Darwin
        WEAK_MODULES Combine
        FLAGS -Xcc -fmodule-map-file=${CMAKE_SOURCE_DIR}/src/external/swift/overlays/shims/overlay-shims.modulemap
        LIBRARIES Foundation)
    reexport(StoreKit swiftStoreKit ${CMAKE_CURRENT_BINARY_DIR}/libswiftStoreKit.dylib ARCH x86_64)
endif()
