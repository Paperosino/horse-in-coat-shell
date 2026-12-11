#pragma once
// Version detection must ask for a header that exists only in the newer API.
// Probing for a removed header is unsafe: the old version may still be
// installed while the build uses the new one, and __has_include would then pick
// the old branch and mix two incompatible header sets.
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
#define HICS_HYPRLAND_057 1
#endif
