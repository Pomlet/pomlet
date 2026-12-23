# Copyright (C) 2026 Lubos Dolezel
#
# Fonts of the prefix that stand in for macOS fonts Darling cannot ship. The
# first two are made from URW++ Nimbus Sans (AGPLv3 with a font exception; see
# nimbus-sans/ and HelveticaNeue-NOTICE.txt) by renaming them with
# make-renamed-font.py at build time, which needs the fontTools Python package;
# without it they are not built.
#
# - /System/Library/Fonts/HelveticaNeue.ttc, the "Helvetica Neue" family.
#   Applications look the family up through CoreText and then open the
#   returned file themselves, expecting the faces in it to carry the family
#   name.
# - /System/Library/Fonts/Supplemental/Arial Unicode.ttf, "Arial Unicode MS",
#   with the link /Library/Fonts/Arial Unicode.ttf to it that macOS 10.15 and
#   later keep where the font was before. Applications that bundle a font
#   renderer open the file by that path. Nimbus Sans has Arial's metrics but
#   not its Unicode coverage.
#
# - /System/Library/Fonts/DejaVuSansMono*.ttf, DejaVu Sans Mono 2.37 unmodified
#   (Bitstream Vera terms, DejaVu changes public domain; see
#   dejavu-sans-mono/LICENSE). Menlo is derived from it, and CoreText answers
#   Menlo and Monaco with it, so the monospace stand-in comes with the prefix.

install(FILES
	dejavu-sans-mono/DejaVuSansMono.ttf
	dejavu-sans-mono/DejaVuSansMono-Bold.ttf
	dejavu-sans-mono/DejaVuSansMono-Oblique.ttf
	dejavu-sans-mono/DejaVuSansMono-BoldOblique.ttf
	DESTINATION libexec/darling/System/Library/Fonts)
install(FILES dejavu-sans-mono/LICENSE
	DESTINATION libexec/darling/usr/share/licenses/darling-dejavu-sans-mono)

find_package(Python3 QUIET COMPONENTS Interpreter)
set(RENAMED_FONTS_CAN_BUILD FALSE)
if (Python3_Interpreter_FOUND)
	execute_process(COMMAND ${Python3_EXECUTABLE} -c "import fontTools.ttLib"
		RESULT_VARIABLE fonttools_result OUTPUT_QUIET ERROR_QUIET)
	if (fonttools_result EQUAL 0)
		set(RENAMED_FONTS_CAN_BUILD TRUE)
	endif()
endif()

if (RENAMED_FONTS_CAN_BUILD)
	set(sources_dir ${CMAKE_CURRENT_SOURCE_DIR}/nimbus-sans)

	# renamed_font(<target> <output> <family> <date> <source> <style> <postscript> ...)
	function(renamed_font target output family date)
		set(faces ${ARGN})
		set(sources)
		set(arguments)
		while (faces)
			list(POP_FRONT faces source style postscript)
			list(APPEND sources ${sources_dir}/${source})
			list(APPEND arguments ${sources_dir}/${source} ${style} ${postscript})
		endwhile()
		add_custom_command(
			OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/${output}
			COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/make-renamed-font.py
				${CMAKE_CURRENT_BINARY_DIR}/${output} ${family} ${date} ${arguments}
			DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/make-renamed-font.py ${sources}
			COMMENT "Building ${output} from Nimbus Sans"
			VERBATIM)
		add_custom_target(${target} ALL DEPENDS ${CMAKE_CURRENT_BINARY_DIR}/${output})
	endfunction()

	renamed_font(HelveticaNeue HelveticaNeue.ttc "Helvetica Neue" 2026-11-21
		NimbusSans-Regular.ttf Regular HelveticaNeue
		NimbusSans-Bold.ttf Bold HelveticaNeue-Bold
		NimbusSans-Italic.ttf Italic HelveticaNeue-Italic
		NimbusSans-BoldItalic.ttf "Bold Italic" HelveticaNeue-BoldItalic)
	install(FILES ${CMAKE_CURRENT_BINARY_DIR}/HelveticaNeue.ttc
		DESTINATION libexec/darling/System/Library/Fonts)

	renamed_font(ArialUnicode "Arial Unicode.ttf" "Arial Unicode MS" 2026-12-16
		NimbusSans-Regular.ttf Regular ArialUnicodeMS)
	install(FILES "${CMAKE_CURRENT_BINARY_DIR}/Arial Unicode.ttf"
		DESTINATION libexec/darling/System/Library/Fonts/Supplemental)
	InstallSymlink("../../System/Library/Fonts/Supplemental/Arial Unicode.ttf"
		"${CMAKE_INSTALL_PREFIX}/libexec/darling/Library/Fonts/Arial Unicode.ttf")

	install(FILES
		HelveticaNeue-NOTICE.txt
		nimbus-sans/COPYING
		nimbus-sans/LICENSE
		DESTINATION libexec/darling/usr/share/licenses/darling-helvetica-neue)
else()
	message(STATUS "Python 3 with fontTools not found: HelveticaNeue.ttc and Arial Unicode.ttf will not be built")
endif()
