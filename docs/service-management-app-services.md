# SMAppService compatibility boundary

Word for Mac 16.113.4 imports `SMAppService` from its mso99 framework. Without
this class the loader aborts before creating a window. The existing C
ServiceManagement API does not supply the Objective-C class.

The class now represents main-application, login-item, agent and daemon service
identities. Login items are matched by bundle identifier; plist names are
restricted to basenames. The main application identity is stable. A helper
present in the application bundle reports NotRegistered; an absent helper
reports NotFound. Presence never implies Enabled or user approval.

There is no registration backend. Registration returns an NSError for the
unavailable service or missing helper. Unregistration reports JobNotFound, and
its asynchronous form invokes its completion once. No jobs, registration files,
autostart state or host settings are created. Opening System Settings remains
unsupported. These methods do not implement Apple's full service lifecycle.

The framework CMake target includes the implementation and Foundation dependency.
`tools/build-service-management-runtime` can also produce an additive provider,
leaving the existing C framework intact. It defaults to Debug/build-only;
`ORIEL_SWIFT_MODE=build-tests` additionally compiles the SDK consumer.

`tests/servicemanagement-sdk/SMAppService.m` uses genuine Apple SDK declarations
but asserts this Darling-specific unsupported-backend behavior. **Do not run it
against native ServiceManagement**, where registration can have real effects.
The builder rejects native verify mode. The actual SDK-built client aborts on
the old provider's missing SMAppServiceErrorDomain and passes with the candidate,
including status, error codes, null outputs and single asynchronous completion.
