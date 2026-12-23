# Third-party material in this repository

Submodules under `src/external` carry their own licences, as noted within each of them. Material
that is part of this repository itself and under neither the GNU GPL 3.0 nor, for Pomlet's own
components, the MIT License (README) is listed here.

## Nimbus Sans (URW++ base 35 fonts), `src/fonts/nimbus-sans`

- Copyright 2014 by (URW)++ Design & Development.
- Source: <https://github.com/ArtifexSoftware/urw-base35-fonts>, commit
  3c0ba3b5687632dfc66526544a4e811fe0ec0cd9; the four faces Regular, Bold, Italic and Bold Italic of
  Nimbus Sans, unmodified.
- Licence: GNU Affero General Public License version 3 with a special exception for embedding the
  fonts in Postscript or PDF documents (`src/fonts/nimbus-sans/COPYING` and `LICENSE`). The fonts
  are separate data files, not linked into any Darling program.
- Use: at build time `src/fonts/make-renamed-font.py` makes `HelveticaNeue.ttc` and
  `Arial Unicode.ttf` from them, renamed derivatives that are installed as
  `/System/Library/Fonts/HelveticaNeue.ttc` and `/System/Library/Fonts/Supplemental/Arial Unicode.ttf`
  in the prefix, with the licence texts and `src/fonts/HelveticaNeue-NOTICE.txt` under
  `usr/share/licenses/darling-helvetica-neue`.

## DejaVu Sans Mono, `src/fonts/dejavu-sans-mono`

- Copyright 2003 Bitstream, Inc. (Bitstream Vera); glyphs imported from Arev copyright 2006
  Tavmjong Bah; DejaVu changes are in the public domain.
- Source: DejaVu fonts 2.37, <https://github.com/dejavu-fonts/dejavu-fonts> (tag `version_2_37`);
  the four faces Book, Bold, Oblique and Bold Oblique of DejaVu Sans Mono, unmodified.
- Licence: Bitstream Vera and Arev font licences (`src/fonts/dejavu-sans-mono/LICENSE`), which allow
  redistribution with the licence text and require modified versions to be renamed. The fonts are
  separate data files, not linked into any Darling program.
- Use: installed unmodified as `/System/Library/Fonts/DejaVuSansMono*.ttf` in the prefix, with the
  licence text under `usr/share/licenses/darling-dejavu-sans-mono`.

## Adwaita icon theme, `src/Finder/Finder.iconset` and `src/DiskImageMounter/DiskImageMounter.iconset`

- Copyright the GNOME Project, <https://www.gnome.org>.
- Source: adwaita-icon-theme 51.0, <https://gitlab.gnome.org/GNOME/adwaita-icon-theme>; the icons
  `places/folder` (Finder) and `devices/drive-removable-media` (DiskImageMounter), rendered with
  `rsvg-convert` at each size of the iconset.
- Licence: GNU LGPL version 3, or Creative Commons Attribution-Share Alike 3.0 United States
  (`src/Finder/COPYING.Adwaita`, `src/DiskImageMounter/COPYING.Adwaita`).
- Use: the build makes each application's `.icns` from its iconset, installed in the application
  bundle in the prefix; DiskImageMounter's images are also installed on the host in the hicolor icon
  theme as `org.darlinghq.Darling.DiskImageMounter.png`.

## Adwaita icon theme, `src/external/cocotron/AppKit/SystemImages`

- Copyright the GNOME Project, <https://www.gnome.org>.
- Source: adwaita-icon-theme, <https://gitlab.gnome.org/GNOME/adwaita-icon-theme>. The PNG files are
  icons of it rendered with `rsvg-convert` (the versions are listed in `COPYING.Adwaita`).
- Licence: GNU LGPL version 3, or Creative Commons Attribution-Share Alike 3.0 United States
  (`COPYING.Adwaita`).
- Use: AppKit uses the PNG files as the standard system images (folder, computer, trash, generic
  document icons and so on). They are installed in the AppKit framework resources together with
  `COPYING.Adwaita`.

## ASTC reference vectors, `src/libtexturecodec/tests/vectors` and `vectors-random`

- What: test data that is output of the astcenc 5.7.1 release binary
  (<https://github.com/ARM-software/astc-encoder>, licence Apache-2.0), run unmodified as a black box
  on synthetic inputs made by the scripts in `src/libtexturecodec/tools` (no third-party content): the
  `.astc` and `.rgba` files of `vectors` are its compression and decompression, and `vectors-random`
  holds our own random blocks with the hash of its decompression. Its source code was not read and
  none of its code or binary is in this repository. The URL of the release zip and the sha256 of the
  zip and of the binary are in `src/libtexturecodec/PROVENANCE.md`.
- Licence: no copyright holder or year is claimed for the files. Whether Apache-2.0 section 4
  requires the licence text of the tool to be shipped with output of this kind is an open question
  for the maintainers (`src/libtexturecodec/maintainer-question.md`, item 13); the licence text is not
  copied here.
- Use: test inputs of the ASTC decoder and of `tests/src/imageio_astc_source.c`; not linked into or
  installed with any Darling program.

## swift-crypto and what it vendors, `src/external/swift-crypto`

`CryptoKit.framework` is compiled from a checkout of apple/swift-crypto (the submodule) by the overlay in
darling-swift (`overlays/CryptoKit`). The submodule holds the pristine upstream files; the build changes a copy of
the Swift files as `overlays/CryptoKit/DARLING-CHANGES.md` lists. The licence texts are `LICENSE.txt` and `NOTICE.txt`
at the top level of the submodule; the table of components and their evidence is `overlays/CryptoKit/NOTICE.md` in
darling-swift.

- swift-crypto 5.1.2, commit `3280a5f72874d2f73bf25551bbb64f524c76d834`, <https://github.com/apple/swift-crypto>.
  Licence: Apache-2.0. Copyright: the SwiftCrypto Project (`NOTICE.txt`).
- BoringSSL as vendored by swift-crypto (`Sources/CCryptoBoringSSL`), commit
  `0226f30467f540a3f62ef48d453f93927da199b6`. Licence: Apache-2.0; the OpenSSL-derived files carry the OpenSSL
  Project Authors' Apache-2.0 header. It includes assembly generated from Perl scripts that carry the same
  header. Two files say they adapt public-domain SUPERCOP code.
- fiat-crypto as used by BoringSSL (`third_party/fiat`). Licence: Apache-2.0, per BoringSSL's
  `third_party/fiat/LICENSE` at the commit above.
- XKCP (`Sources/CXKCP`). Licence: CC0-1.0 for 13 of its 17 sources. `FIPS202-opt64/brg_endian.h` is Copyright
  (c) 1998-2008 Brian Gladman, Worcester, UK, under a BSD-style licence whose clause 2 requires binary
  distributions to include its notice; the full text is quoted in `overlays/CryptoKit/NOTICE.md`.
- Use: linked into the built `CryptoKit.framework`. Whether the licence texts and `NOTICE.txt` are installed with
  the framework, as the Helvetica Neue entry above does, is an open question for the maintainers.

## swift-foundation, `src/external/swift-foundation`

`libswiftFoundation.dylib` compiles files of apple/swift-foundation (the submodule) in place, as darling-swift's
`overlays/swift-foundation-sources.cmake` lists, among them `FoundationEssentials/SortComparator.swift`. The files
it has to change are copies in darling-swift's `overlays/Foundation`, listed in its `DARLING-CHANGES.md`. Each file
keeps its upstream header.

- swift-foundation, tag `swift-6.3.3-RELEASE`, commit `d72ae913dc24638420d319df8d6805b8b7f55592`,
  <https://github.com/apple/swift-foundation>. Licence: Apache-2.0 with Runtime Library Exception (`LICENSE.md` in
  the submodule). Copyright: Apple Inc. and the Swift project authors.
- Use: linked into the built `libswiftFoundation.dylib`.

## Rust crates, `src/private-frameworks/CoreUI/AssetCatalog/vendor`

- zerocopy and zerocopy-derive 0.8.66 (BSD-2-Clause OR Apache-2.0 OR MIT), with the build-time
  proc-macro dependencies proc-macro2, quote and syn (MIT OR Apache-2.0) and unicode-ident
  ((MIT OR Apache-2.0) AND Unicode-3.0), as published on crates.io and vendored by `cargo vendor`.
- ferrosys-lzfse 0.10.0 (BSD-3-Clause, derived from Apple's lzfse reference decoder) and its
  dependency thiserror 2.0.21 with thiserror-impl (MIT OR Apache-2.0); syn 3 is a second
  build-time copy for thiserror-impl.
- Licence texts are in each crate's directory. Only zerocopy, ferrosys-lzfse and thiserror are
  linked into CoreUI.

## Astro, Starlight and Pagefind, the website's build (`website/site`)

- Astro 7.5.3, Starlight 0.43.4, Pagefind 1.6.0 and Expressive Code 0.44.4, with the npm packages
  `website/site/package-lock.json` pins; none is vendored.
- Licence: MIT License. The built site carries Starlight's styles and scripts, Expressive Code's and
  Pagefind's search interface and index; every other dependency runs only during the build.

## matter.js, `website/site/vendor/matter-js`

- Copyright (c) Liam Brummitt and contributors.
- Source: matter-js 0.20.0 from npm, <https://github.com/liabru/matter-js>; `build/matter.min.js`,
  unmodified.
- Licence: MIT License (`website/site/vendor/matter-js/LICENSE`).
- Use: the home page loads it as `matter.min.js` for the snowball and snowman physics.

## Octicons, `website/site/vendor/octicons`

- Copyright (c) 2026 GitHub Inc.
- Source: <https://github.com/primer/octicons> at 29e4a4b83fd280f6bb05ac903e5ea36aa80001b7 (19.44.0);
  `icons/copy-16.svg`, `icons/check-16.svg` and `icons/book-16.svg`, unmodified.
- Licence: MIT License (`website/site/vendor/octicons/LICENSE`).
- Use: the home page inlines them as the install bar's copy and install-guide icons.

## "The Chase" by 1000 Handz, the website's trailer score

- Copyright (c) 1000 Handz (1000Handz.com), who asks to be credited as "1000Handz.com".
- Source: <https://freemusicarchive.org/music/1000-handz/cc-by-free-to-use-synthwave-instrumentals/the-chase-4/>
  (Free Music Archive); an edit of 27.7 s, cut at one bar line from its drop to its final bars, with fades, mixed
  into `media/trailer-full.webm` and `media/trailer-full.mp4` of the built site.
- Licence: Creative Commons Attribution 4.0, <https://creativecommons.org/licenses/by/4.0/>.
- Use: the trailer's sound when a visitor turns it on; the site footer carries the credit.
