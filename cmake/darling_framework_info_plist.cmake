# framework_resources_with_info_plist(<out_var> <name> <version> [<install path> <source> ...])
#
# Returns the RESOURCES list of a framework with an Info.plist added when the framework ships
# none of its own. Every framework on macOS has one, and CFBundle needs it to report the
# framework's identifier, so that CFBundleGetBundleWithIdentifier finds the framework.
#
#   out_var: receives the resources, as <install path> <source> pairs
#   name: the framework's name, which is also the name of its executable
#   version: the framework version, e.g. A; the generated file is per version

set(_DARLING_FRAMEWORK_INFO_PLIST_TEMPLATE "${CMAKE_CURRENT_LIST_DIR}/framework-Info.plist.in")

# QUIRK: frameworks whose bundle identifier is not com.apple.<name>. The identifiers are not
# documented. Evidence: black-box observation (tier 2), the Binary Images sections of two public
# crash reports, which list each loaded framework with its bundle identifier:
# https://gist.github.com/jonathontoon/b5edf4277601f055b029 (Mac OS X 10.10.2) and
# https://gist.github.com/jeremy-w/6e1560a5e0181531ba35b2ed709645a7 (Mac OS X 10.12.6).
# Where both list a framework they agree. Those reports show com.apple.<name> for 74 of the
# frameworks we install, so a framework missing from this table gets that form; for one that
# neither report lists, that is inference.
# Test: FrameworkBundleIdentifiers in tests/appkit.
set(_DARLING_FRAMEWORK_BUNDLE_IDENTIFIERS
	AddressBook=com.apple.AddressBook.framework
	ATS=com.apple.ApplicationServices.ATS
	AudioToolbox=com.apple.audio.toolbox.AudioToolbox
	AudioUnit=com.apple.audio.units.AudioUnit
	AVFAudio=com.apple.audio.AVFAudio
	AVFoundation=com.apple.avfoundation
	CarbonCore=com.apple.CoreServices.CarbonCore
	CarbonSound=com.apple.audio.SoundManager
	CloudKit=com.apple.cloudkit.CloudKit
	CoreAudio=com.apple.audio.CoreAudio
	CoreLocation=com.apple.corelocation
	CoreUI=com.apple.coreui
	CoreWLAN=com.apple.framework.CoreWLAN
	DataDetectors=com.apple.datadetectors
	DataDetectorsCore=com.apple.datadetectorscore
	DirectoryService=com.apple.DirectoryService.Framework
	DiskImages=com.apple.DiskImagesFramework
	DisplayServices=com.apple.DisplayServicesFW
	FSEvents=com.apple.CoreServices.FSEvents
	Help=com.apple.help
	ImageIO=com.apple.ImageIO.framework
	ImageKit=com.apple.imageKit
	Ink=com.apple.ink.framework
	IOBluetooth=com.apple.Bluetooth
	IOKit=com.apple.framework.IOKit
	LDAP=com.apple.LDAPFramework
	MetalPerformanceShaders=com.apple.MetalPerformanceShaders.MetalPerformanceShaders
	OpenAL=com.apple.audio.OpenAL
	OpenCL=com.apple.opencl
	OpenGL=com.apple.opengl
	OpenScripting=com.apple.openscripting
	OSServices=com.apple.CoreServices.OSServices
	PhoneNumbers=com.apple.phonenumbers
	PlugInKit=com.apple.pluginkit.framework
	Print=com.apple.print.framework.Print
	PrintCore=com.apple.print.framework.PrintCore
	Quartz=com.apple.quartzframework
	QuartzFilters=com.apple.quartzfilters
	QuickLook=com.apple.QuickLookFramework
	QuickLookUI=com.apple.QuickLookUIFramework
	SafariServices=com.apple.SafariServices.framework
	Security=com.apple.security
	SecurityFoundation=com.apple.securityfoundation
	SecurityHI=com.apple.securityhi
	SecurityInterface=com.apple.securityinterface
	ServiceManagement=com.apple.xpc.ServiceManagement
	SharedFileList=com.apple.coreservices.SharedFileList
	SpeechRecognition=com.apple.speech.recognition.framework
	SpeechSynthesis=com.apple.speech.synthesis.framework
	vecLib=com.apple.Accelerate.vecLib
)

function(framework_resources_with_info_plist out_var name version)
	set(resources ${ARGN})
	list(LENGTH resources count)
	set(index 0)
	while (index LESS count)
		list(GET resources ${index} install_path)
		if (install_path STREQUAL "Info.plist")
			set(${out_var} ${resources} PARENT_SCOPE)
			return()
		endif()

		math(EXPR index "${index} + 2")
	endwhile()

	set(FRAMEWORK_PLIST_EXECUTABLE "${name}")
	set(FRAMEWORK_PLIST_IDENTIFIER "com.apple.${name}")
	foreach (entry IN LISTS _DARLING_FRAMEWORK_BUNDLE_IDENTIFIERS)
		if (entry MATCHES "^${name}=(.+)$")
			set(FRAMEWORK_PLIST_IDENTIFIER "${CMAKE_MATCH_1}")
		endif()
	endforeach()

	set(plist "${CMAKE_CURRENT_BINARY_DIR}/${name}.framework-${version}-Info.plist")
	configure_file("${_DARLING_FRAMEWORK_INFO_PLIST_TEMPLATE}" "${plist}" @ONLY)
	set(${out_var} Info.plist "${plist}" ${resources} PARENT_SCOPE)
endfunction()
