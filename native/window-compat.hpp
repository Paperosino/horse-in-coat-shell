#pragma once
#include <cstdint>
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowMetadata.hpp>
#else
#include <hyprland/src/desktop/view/Window.hpp>
#endif

// Stable compositor identity, not an address that can be reused after close.
namespace hics::window {
template <typename Window> uint64_t stableID(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->metadata().stableID();
#else
    return window->m_stableID;
#endif
}
template <typename Window> bool floating(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->isFloating();
#else
    return window->m_isFloating;
#endif
}
template <typename Window> bool x11(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->backend().isX11();
#else
    return window->m_isX11;
#endif
}
template <typename Window> bool pinned(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return static_cast<bool>(window->m_state & Desktop::View::WINDOW_STATE_PINNED);
#else
    return window->m_pinned;
#endif
}
}
