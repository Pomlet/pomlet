#!/usr/bin/env python3
# Copyright (C) 2026 Lubos Dolezel
#
# Builds a font of the Darling prefix that stands in for a macOS font Darling
# cannot ship, from faces of URW++ Nimbus Sans (see nimbus-sans/).
#
# The outlines, metrics and tables are the source font's. Only the 'name'
# table is rewritten: family, style, full and PostScript names become the
# macOS ones, the original copyright notice is kept, and the description,
# licence and vendor entries say that the font is a renamed derivative made
# on DATE.
#
# Usage: make-renamed-font.py <output> <family> <date> (<source> <style> <postscript>)...
# One face makes a TrueType font, several make a collection with the faces in
# the given order. A face's full name is the family followed by its style,
# except for "Regular".
# Requires the fontTools package.

import sys

from fontTools.ttLib import TTFont, TTCollection

USAGE = "usage: make-renamed-font.py <output> <family> <date> (<source> <style> <postscript>)...\n"

DESCRIPTION = (
    "Renamed derivative of Nimbus Sans, URW++ base 35 fonts "
    "(https://github.com/ArtifexSoftware/urw-base35-fonts). Modified on %s "
    "by the Darling project: the family, style, full and PostScript names were "
    "changed so that the font can stand in for the macOS family of this name; "
    "the glyph outlines and metrics are unchanged. This is not a font of the "
    "original URW++ foundry or of Apple, and the original authors do not "
    "support it."
)
LICENSE_DESCRIPTION = (
    "GNU Affero General Public License version 3 with the font exception "
    "that permits embedding the font in a Postscript or PDF document."
)
LICENSE_URL = "https://www.gnu.org/licenses/agpl-3.0.html"
VENDOR_URL = "https://github.com/ArtifexSoftware/urw-base35-fonts"

# name ID -> replacement; IDs not listed keep the source's value (0 is the
# copyright notice of the original authors).
def names_for(family, date, style, postscript, original):
    full = family if style == "Regular" else "%s %s" % (family, style)
    unique = "Darling:%s:%s" % (postscript, original[3])
    return {
        1: family,
        2: style,
        3: unique,
        4: full,
        6: postscript,
        10: DESCRIPTION % date,
        11: VENDOR_URL,
        13: LICENSE_DESCRIPTION,
        14: LICENSE_URL,
    }


def rename(font, family, date, style, postscript):
    table = font["name"]
    original = {}
    for record in table.names:
        if record.platformID == 3 and record.langID == 0x409:
            original[record.nameID] = record.toUnicode()
    if 0 not in original or 3 not in original:
        raise SystemExit("source font lacks the copyright or unique name")

    replacements = names_for(family, date, style, postscript, original)
    # Drop the entries that are replaced or that no longer apply (typographic
    # family and style, compatible full name), keep everything else.
    table.names = [r for r in table.names
                   if r.nameID not in replacements and r.nameID not in (16, 17, 18, 21, 22, 25)]
    for name_id, value in replacements.items():
        # Windows Unicode English, and the Macintosh Roman platform that
        # CoreText-style readers use for the family and PostScript names.
        table.setName(value, name_id, 3, 1, 0x409)
        if all(ord(c) < 128 for c in value):
            table.setName(value, name_id, 1, 0, 0)


def main(argv):
    faces = argv[4:]
    if len(argv) < 7 or len(faces) % 3:
        sys.stderr.write(USAGE)
        return 2
    output, family, date = argv[1:4]

    fonts = []
    for i in range(0, len(faces), 3):
        path, style, postscript = faces[i:i + 3]
        # recalcTimestamp=False keeps the head table, and so the output, reproducible.
        font = TTFont(path, recalcTimestamp=False)
        rename(font, family, date, style, postscript)
        fonts.append(font)

    if len(fonts) == 1:
        fonts[0].save(output)
    else:
        collection = TTCollection()
        collection.fonts = fonts
        collection.save(output)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
