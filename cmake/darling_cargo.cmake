# 
# cargo_staticlib(<name> <crate dir> <library> [TARGET <rust triple>] [DEPENDS <path crate dir>...])
#
# Builds the crate's staticlib lib<library>.a with Cargo, offline, as the IMPORTED library <name>.
# Without TARGET it builds for the host. Cargo runs from the crate directory, so the crate's
# .cargo/config.toml, e.g. vendored sources, applies.
function(cargo_staticlib name crate library)
	cmake_parse_arguments(CRATE "" "TARGET" "DEPENDS" ${ARGN})
	find_program(CARGO cargo REQUIRED)

	get_filename_component(crate ${crate} ABSOLUTE)
	set(dir ${CMAKE_CURRENT_BINARY_DIR}/cargo-${library})
	set(environment --unset=RUSTFLAGS CARGO_HOME=${dir}/home CARGO_TARGET_DIR=${dir})
	if (CRATE_TARGET)
		set(target_args --target ${CRATE_TARGET})
		set(archive ${dir}/${CRATE_TARGET}/release/lib${library}.a)
		if (CRATE_TARGET MATCHES "apple-darwin$" AND CMAKE_OSX_DEPLOYMENT_TARGET)
			list(APPEND environment MACOSX_DEPLOYMENT_TARGET=${CMAKE_OSX_DEPLOYMENT_TARGET})
		endif ()
	else ()
		set(archive ${dir}/release/lib${library}.a)
	endif ()

	set(inputs ${crate}/Cargo.lock)
	foreach (source_crate ${crate} ${CRATE_DEPENDS})
		get_filename_component(source_crate ${source_crate} ABSOLUTE)
		file(GLOB_RECURSE sources CONFIGURE_DEPENDS ${source_crate}/src/*.rs)
		list(APPEND inputs ${source_crate}/Cargo.toml ${sources})
	endforeach ()

	add_custom_command(OUTPUT ${archive}
		COMMAND ${CMAKE_COMMAND} -E env ${environment}
			${CARGO} build --quiet --release --locked --offline ${target_args}
			--manifest-path ${crate}/Cargo.toml
		DEPENDS ${inputs}
		WORKING_DIRECTORY ${crate}
		JOB_SERVER_AWARE TRUE
		COMMENT "Building the Rust library ${library}"
		VERBATIM)
	add_custom_target(${name}_build DEPENDS ${archive})

	add_library(${name} STATIC IMPORTED GLOBAL)
	set_target_properties(${name} PROPERTIES IMPORTED_LOCATION ${archive})
	add_dependencies(${name} ${name}_build)
endfunction()

# darling_link_cargo_staticlib(<target> <crate dir> <library> [DEPENDS <path crate dir>...])
#
# Links the crate's staticlib, built for x86_64-apple-darwin, into <target>.
# Rust ships a prebuilt std only for x86_64-apple-darwin, so only that slice gets the library;
# without it this does nothing, and <target> has to provide a fallback for the other slices.
function(darling_link_cargo_staticlib target crate library)
	if (NOT TARGET_x86_64)
		return()
	endif ()

	cargo_staticlib(cargo_${library} ${crate} ${library} TARGET x86_64-apple-darwin ${ARGN})
	target_link_libraries(${target} PRIVATE cargo_${library})
endfunction()
