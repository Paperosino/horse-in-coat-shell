enable_language(C)
find_package(Qt6 REQUIRED COMPONENTS Widgets DBus)
find_package(PkgConfig REQUIRED)
pkg_check_modules(REMOTE_INPUT REQUIRED IMPORTED_TARGET libeis-1.0>=1.6 wayland-client xkbcommon)
find_program(HICS_SCANNER wayland-scanner REQUIRED)
add_executable(hics-remote-input main.cpp bridge.cpp)
set_target_properties(hics-remote-input PROPERTIES AUTOMOC ON CXX_STANDARD 23)
target_link_libraries(hics-remote-input PRIVATE Qt6::Widgets Qt6::DBus PkgConfig::REMOTE_INPUT)
target_include_directories(hics-remote-input PRIVATE ${CMAKE_CURRENT_BINARY_DIR})
foreach(protocol virtual-keyboard-unstable-v1 wlr-virtual-pointer-unstable-v1)
    set(xml "${CMAKE_CURRENT_SOURCE_DIR}/${protocol}.xml")
    add_custom_command(OUTPUT ${protocol}.h ${protocol}.c
        COMMAND ${HICS_SCANNER} client-header ${xml} ${protocol}.h
        COMMAND ${HICS_SCANNER} private-code ${xml} ${protocol}.c
        DEPENDS ${xml} VERBATIM)
    target_sources(hics-remote-input PRIVATE ${protocol}.h ${protocol}.c)
endforeach()
install(TARGETS hics-remote-input RUNTIME DESTINATION bin)
