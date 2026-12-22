# Workspace document icons

MacWorkspace implements `iconForContentType:` using the actual UTType identifier.
The legacy `iconForFileType:` method shares the resolver and accepts registered
UTIs or filename extensions, including a leading dot. This change does not add
legacy HFS type-code lookup.

The resolver uses public LaunchServices APIs to find the registered application,
then reads its matching CFBundleDocumentTypes/CFBundleTypeIconFile resource. It
also tries the type's registered declaration icon resources and the public.data
generic document declaration. No SQL or app-specific icon name is embedded in
AppKit. Results retain their decoded image representations and expose the native
32x32 logical icon size. There is no negative cache to hide later registrations.

If these resources cannot provide an image, AppKit tries an optional bundled
`NSGenericDocument.png` resource. The installed CoreServices declaration refers
to GenericDocumentIcon.icns, but that asset is absent in this prefix. Without a
real registered icon or provisioned generic resource the method still returns
nil; the native API's unconditional default-icon guarantee is not met in that
configuration. No blank or drawn substitute is fabricated.

## Generic resource provisioning

Provision a genuine generic document PNG as an AppKit framework resource named
NSGenericDocument.png. The private test used the GNOME icon theme 3.12
`share/icons/gnome/32x32/mimetypes/text-x-generic.png` from an installed copy.

This source path is provenance only, not production code. The binary asset is
not committed or redistributed. The installed theme omits COPYING; review the
upstream asset license and retain required attribution before distributing an
asset with the framework. No Apple system icon was downloaded or copied.

## Verification

Compile tests/appkit/WorkspaceIcons.m against the genuine macOS SDK with ARC,
AppKit, UniformTypeIdentifiers and CoreGraphics. The owned fixture uses imported
UTType objects; it does not validate the separate currently incomplete modern
UTType global constants.

The normal Darwin namespace fixture runs with process-private AppKit,
LaunchServices and Onyx2D (ICNS embedded-PNG) builds, with no inserted libraries
or flat namespace. No NSApplication or windows are created. Modern and legacy
lookups for registered word-processing UTIs (the standard
org.openxmlformats.wordprocessingml.document, a vendor UTI declaring the same
document type, and a legacy .doc UTI, each with an 8-representation ICNS) and
public.plain-text (TEXT.icns, 3 representations) exactly match the pixels of
their registered resource files. The vendor UTI returns the same
representations and pixels as the standard identifier, also with unmodified
installed frameworks.

Unknown/public.png types use the actual provisioned generic PNG, visible 752,
transparent 272 pixels, weighted sum 1522000. Their logical size is 32x32. The
test prefix has no public.png document handler; this covers the generic
fallback, not a missing registered image application's custom icon.

The decoder prerequisite is the independent Onyx2D ICNS embedded-PNG change.
Native workspace metadata calls also return 32x32 icons for docx/doc/text/png
and unknown types, and recognize the vendor UTI. Native IconServices' full
representation count and caching are not reproduced by this direct
registered-resource path.
