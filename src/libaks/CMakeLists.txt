project(libaks)

include_directories(${CMAKE_CURRENT_SOURCE_DIR}/include)

add_darling_static_library(aks SOURCES libaks.c)

# The device keybag calls are Rust (client/); other slices keep the stubs in libaks.c.
darling_link_cargo_staticlib(aks client pomlet_aks DEPENDS ../native/keystore/protocol)
