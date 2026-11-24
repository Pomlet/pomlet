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
NSGenericDocument.png. The private test used the already installed GNOME icon
theme 3.12 text-x-generic32 PNG, source:

`/nix/store/yjj757svq0bycbrq1aaz8zya392w6bz1-gnome-icon-theme-3.12.0/share/icons/gnome/32x32/mimetypes/text-x-generic.png`

This source path is provenance only, not production code. The binary asset is
not committed or redistributed. The installed theme omits COPYING; review the
upstream asset license and retain required attribution before distributing an
asset with the framework. No Apple system icon was downloaded or copied.

## Verification

Compile tests/appkit/WorkspaceIcons.m against the genuine macOS SDK with ARC,
AppKit, UniformTypeIdentifiers and CoreGraphics. The owned fixture uses imported
UTType objects; it does not validate the separate currently incomplete modern
UTType global constants.

The normal Darwin namespace fixture used process-private AppKit/LaunchServices
and ICNS-PNG Onyx2D candidates, with no inserted libraries or flat namespace.
No NSApplication or windows were created. Modern/legacy docx, doc and text icon
pixels exactly matched their real registered Word resource files:

| Registered type | Asset | Reps | Weighted RGBA sum |
|---|---|---:|---:|
| org.openxmlformats.wordprocessingml.document | WXBN.icns | 8 | 2461290293 |
| com.microsoft.word.openxmlformats.wordprocessingml.document | WXBN.icns | 8 | 2461290293 |
| com.microsoft.word.doc | W8BN.icns | 8 | 2607498761 |
| public.plain-text | TEXT.icns | 3 | 25735350 |

Unknown/public.png types used the actual provisioned generic PNG, visible 752,
transparent 272 pixels, weighted sum 1522000. Their logical size is 32x32. The
current prefix has no public.png document handler; this gate covers its generic
fallback, not a missing registered image application's custom icon.

The decoder prerequisite is the independent Onyx2D ICNS embedded-PNG change.
Native workspace metadata calls also returned 32x32 icons for docx/doc/text/png
and unknown types. Native IconServices' full representation count and caching
are not reproduced by this direct registered-resource path.

The actual Word/provider com.microsoft.word.openxmlformats.wordprocessingml.document
identifier was additionally verified against canonical installed frameworks, with
no private framework override. Modern and legacy UTI lookup returned the same
eight WXBN representations and pixel digest as the org identifier. The native
conditional control recognized the com UTI and returned a 32x32 icon.
