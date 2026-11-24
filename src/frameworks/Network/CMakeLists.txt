project(Network)

remove_sdk_framework(Network)

set(DYLIB_COMPAT_VERSION "1.0.0")
set(DYLIB_CURRENT_VERSION "1.0.0")

set(FRAMEWORK_VERSION "A")

generate_sdk_framework(Network
    VERSION ${FRAMEWORK_VERSION}
    HEADER "include/Network"
)

add_framework(Network
    FAT
    CURRENT_VERSION
    VERSION ${FRAMEWORK_VERSION}

    SOURCES
        src/Network.m
        src/NWAWDLibnetcoreMPTCPStatsReport.m
        src/NWSystemPathMonitor.m
        src/NWPBCloseConnection.m
        src/NWAWDLBEndpointsFetchReport.m
        src/NWTCPConnection.m
        src/NWAWDLibnetcoreTCPECNInterfaceStatsReport.m
        src/NWAWDNWAPIUsage.m
        src/NWAddressEndpoint.m
        src/NWPBEndpoint.m
        src/NWAWDLibnetcoreTCPKernelStats.m
        src/NWAWDNWConnectionReport.m
        src/NWHostEndpoint.m
        src/NWMonitor.m
        src/NWAWDMPTCPConnectionReport.m
        src/NWAWDLibnetcoreConnectionStatisticsReport.m
        src/NWAWDLibnetcoreStatsReport.m
        src/NWConnection.m
        src/NWAWDNWActivity.m
        src/NWAWDLibnetcoreNetworkdStatsReport.m
        src/NWPBBrowseDescriptor.m
        src/NWRemotePacketProxy.m
        src/NWPBServiceBrowse.m
        src/NWPBAgent.m
        src/NWPBAgentClass.m
        src/ManagedNetworkSettings.m
        src/NWAWDLibnetcoreTCPStatsReport.m
        src/NWAWDLibnetcoreCellularFallbackReport.m
        src/NWAWDNWDeviceReport.m
        src/NWAWDLBConnectionReport.m
        src/NWAdvertiseDescriptor.m
        src/NWEndpoint.m
        src/NWAWDLibnetcoreTCPTFOStatsReport.m
        src/NWPBParameters.m
        src/NWAWDNWActivityEpilogue.m
        src/NWPBUpdateBrowse.m
        src/NWNetworkAgentRegistration.m
        src/NWPHContext.m
        src/NWPHHandler.m
        src/NWPrivilegedHelper.m
        src/NWUDPSession.m
        src/NWRemoteConnectionWriteRequest.m
        src/NWRemoteConnectionDirector.m
        src/NWNetworkDescription.m
        src/NWUDPListener.m
        src/NWParameters.m
        src/NWGenericNetworkAgent.m
        src/NWPBAddressEndpoint.m
        src/NWBonjourServiceEndpoint.m
        src/NWPath.m
        src/NWPathFlow.m
        src/NWRemoteConnectionWrapper.m
        src/NWRemoteBrowserWrapper.m
        src/NWRemoteConnectionActor.m
        src/NWAWDLibnetcoreMbufStatsReport.m
        src/NWPBHostEndpoint.m
        src/NWAWDMPTCPSubflowSwitchingReport.m
        src/NWAWDNWL2Report.m
        src/NWPBCommandMessage.m
        src/NWStreamConnection.m
        src/NWPBOpenConnection.m
        src/NWProtocolTransform.m
        src/NWInterface.m
        src/NWPBStartBrowse.m
        src/NWAWDLibnetcoreConnectionDataUsageSnapshot.m
        src/NWBrowser.m
        src/NWAWDMPTCPConnectionInterfaceReport.m
        src/NWBonjourBrowseDescriptor.m
        src/NWPBPath.m
        src/NWAWDLibnetcoreRNFActivityNotification.m
        src/NWMessage.m
        src/NWOutboundMessage.m
        src/NWInboundMessage.m
        src/NWMessageConnection.m
        src/NWL2Report.m
        src/NWDeviceReport.m
        src/NWActivityStatistics.m
        src/NWActivityEpilogueStatistics.m
        src/NWActivityEmptyTrigger.m
        src/NWPBStopBrowse.m
        src/NWConnectionStatistics.m
        src/NWPBInterface.m
        src/NWPBSendData.m
        src/NWAWDLibnetcoreTCPConnectionReport.m
        src/NWAWDNWActivityEmptyTrigger.m
        src/NWPBServiceEndpoint.m
        src/NWDatagramConnection.m
        src/NWBrowseDescriptor.m
        src/NWAWDLBClientConnectionReport.m
        src/NWPBUpdatePath.m
        src/NWResolver.m
        src/NWTCPListener.m
        src/NWPathEvaluator.m
        src/NWAWDLibnetcoreTCPECNStatsReport.m

    DEPENDENCIES
        system
        objc
        Foundation
)

reexport(Network libnetwork ${CMAKE_BINARY_DIR}/src/external/libnetwork/libnetwork.dylib)

option(ORIEL_ENABLE_SWIFT_NETWORK_RUNTIME "Build and reexport the Swift Network monitor layer" OFF)
if(ORIEL_ENABLE_SWIFT_NETWORK_RUNTIME)
    if(NOT BUILD_TARGET_64BIT)
        message(FATAL_ERROR "The Swift Network monitor layer requires the 64-bit Darling target")
    endif()

    set(ORIEL_SWIFTC "$ENV{ORIEL_SWIFTC}" CACHE FILEPATH "Darwin-capable Swift compiler")
    set(ORIEL_DARWIN_SDK "$ENV{ORIEL_DARWIN_SDK}" CACHE PATH "Darwin SDK for Swift compilation")
    set(ORIEL_SWIFT_RESOURCE_DIR "$ENV{ORIEL_SWIFT_RESOURCE_DIR}" CACHE PATH "Darwin Swift runtime resources")
    set(ORIEL_DARWIN_LINKER "$ENV{ORIEL_DARWIN_LINKER}" CACHE FILEPATH "Mach-O linker for Swift compilation")
    set(ORIEL_SWIFT_MODULE_CACHE "$ENV{ORIEL_SWIFT_MODULE_CACHE}" CACHE PATH "Darwin Swift module cache")
    set(network_swift_output "${CMAKE_CURRENT_BINARY_DIR}/libOrielNetwork.dylib")
    add_custom_command(
        OUTPUT "${network_swift_output}"
        COMMAND "${CMAKE_COMMAND}" -E env
            "ORIEL_SWIFTC=${ORIEL_SWIFTC}"
            "ORIEL_DARWIN_SDK=${ORIEL_DARWIN_SDK}"
            "ORIEL_SWIFT_RESOURCE_DIR=${ORIEL_SWIFT_RESOURCE_DIR}"
            "ORIEL_DARWIN_LINKER=${ORIEL_DARWIN_LINKER}"
            "ORIEL_SWIFT_MODULE_CACHE=${ORIEL_SWIFT_MODULE_CACHE}"
            "${CMAKE_SOURCE_DIR}/tools/darwin-swiftc"
            -module-name Network -emit-library -enable-library-evolution -whole-module-optimization
            -Xlinker -install_name -Xlinker @loader_path/libOrielNetwork.dylib
            "${CMAKE_CURRENT_SOURCE_DIR}/src/NetworkRuntime.swift" -o "${network_swift_output}"
        DEPENDS
            "${CMAKE_CURRENT_SOURCE_DIR}/src/NetworkRuntime.swift"
            "${CMAKE_SOURCE_DIR}/tools/darwin-swiftc"
            "${CMAKE_SOURCE_DIR}/tools/lib/darwin-swift-build"
        VERBATIM
    )
    add_custom_target(NetworkSwiftRuntime DEPENDS "${network_swift_output}")
    reexport(Network NetworkSwiftRuntime "${network_swift_output}" ARCH "${APPLE_ARCH_64BIT}")
    install(FILES "${network_swift_output}"
        DESTINATION libexec/darling/System/Library/Frameworks/Network.framework/Versions/${FRAMEWORK_VERSION})
endif()
