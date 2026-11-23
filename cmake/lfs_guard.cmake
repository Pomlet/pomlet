# fails the configure when a Git LFS object is still its pointer file,
# instead of letting ld64 or the ICU data step fail later on a text file.

function(darling_require_lfs_objects submodule)
	set(pointer_prefix "version https://git-lfs.github.com/spec/")
	string(LENGTH "${pointer_prefix}" prefix_length)

	foreach(path IN LISTS ARGN)
		if (IS_SYMLINK "${path}" OR NOT EXISTS "${path}")
			continue()
		endif()

		# file(READ LIMIT) may append a newline, so match the prefix.
		file(READ "${path}" head LIMIT ${prefix_length})
		string(FIND "${head}" "${pointer_prefix}" prefix_at)
		if (prefix_at EQUAL 0)
			file(RELATIVE_PATH relative "${CMAKE_SOURCE_DIR}" "${path}")
			message(FATAL_ERROR "${relative} is a Git LFS pointer, not the file it stands for. "
				"Run `git lfs pull` in src/external/${submodule}.")
		endif()
	endforeach()
endfunction()

file(GLOB swift_lfs_objects "${CMAKE_SOURCE_DIR}/src/external/swift/*.dylib")
darling_require_lfs_objects(swift ${swift_lfs_objects})
darling_require_lfs_objects(icu "${CMAKE_SOURCE_DIR}/src/external/icu/icuSources/data/out/icudt78l.dat.xz")
