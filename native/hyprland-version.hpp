#pragma once
// Version detection must ask for a header that exists only in the newer API.
// Probing for a removed header is unsafe: the old version may still be
// installed while the build uses the new one, and __has_include would then pick
// the old branch and mix two incompatible header sets.
//
// HICS_HYPRLAND_API=057 or =056 selects the API explicitly. Tests use it to
// exercise the branch that does not match the machine's installed headers.
#if defined(HICS_HYPRLAND_API) && HICS_HYPRLAND_API == 057
#define HICS_HYPRLAND_057 1
#elif defined(HICS_HYPRLAND_API) && HICS_HYPRLAND_API == 056
/* legacy API selected on purpose */
#elif __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
#define HICS_HYPRLAND_057 1
#endif