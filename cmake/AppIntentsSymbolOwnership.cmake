# Preserve native-provider ownership under flat-namespace lookup.
if(TARGET AppIntents AND TARGET AppKit)
    set(_native_provider_owned_symbols "${CMAKE_CURRENT_LIST_DIR}/Native-provider-owned-symbols.list")
    target_link_options(AppIntents PRIVATE
        "LINKER:-unexported_symbols_list,${_native_provider_owned_symbols}")
    set_property(TARGET AppIntents APPEND PROPERTY LINK_DEPENDS
        "${_native_provider_owned_symbols}")
    unset(_native_provider_owned_symbols)
endif()
