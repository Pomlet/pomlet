# 
# darling_link_cargo_staticlib(<target> <crate dir> <library> [DEPENDS <path crate dir>...])
#
# Builds the crate's staticlib lib<library>.a with Cargo, offline, and links it into <target>.
# Rust ships a prebuilt std only for x86_64-apple-darwin, so only that slice gets the library;
# without it this does nothing, and <target> has to provide a fallback for the other slices.
function(darling_link_cargo_staticlib target crate library)
	if (NOT TARGET_x86_64)
		return()
	endif ()

	cmake_parse_arguments(CRATE "" "" "DEPENDS" ${ARGN})
	find_program(CARGO cargo REQUIRED)

	get_filename_component(crate ${crate} ABSOLUTE)
	set(dir ${CMAKE_CURRENT_BINARY_DIR}/cargo-${library})
	set(archive ${dir}/x86_64-apple-darwin/release/lib${library}.a)

	set(inputs ${crate}/Cargo.lock)
	foreach (source_crate ${crate} ${CRATE_DEPENDS})
		get_filename_component(source_crate ${source_crate} ABSOLUTE)
		file(GLOB_RECURSE sources CONFIGURE_DEPENDS ${source_crate}/src/*.rs)
		list(APPEND inputs ${source_crate}/Cargo.toml ${sources})
	endforeach ()

	add_custom_command(OUTPUT ${archive}
		COMMAND ${CMAKE_COMMAND} -E env CARGO_HOME=${dir}/home CARGO_TARGET_DIR=${dir}
			${CARGO} build --quiet --release --locked --offline --target x86_64-apple-darwin
			--manifest-path ${crate}/Cargo.toml
		DEPENDS ${inputs}
		JOB_SERVER_AWARE TRUE
		COMMENT "Building the Rust library ${library}")
	add_custom_target(${library} DEPENDS ${archive})

	add_dependencies(${target} ${library})
	target_link_libraries(${target} PRIVATE ${archive})
endfunction()
