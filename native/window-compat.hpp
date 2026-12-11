#pragma once
#include <cstdint>
#include <string>
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowMetadata.hpp>
#include <hyprland/src/desktop/view/window/WindowGroupMembership.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/workspace/HLWorkspace.hpp>
#else
#include <hyprland/src/desktop/view/Window.hpp>
#include <hyprland/src/desktop/Workspace.hpp>
#endif

// Stable compositor identity, not an address that can be reused after close.
namespace hics::window {
template <typename Window> float rounding(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->presentation().rounding();
#else
    return window->rounding();
#endif
}
template <typename Window> float roundingPower(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->presentation().roundingPower();
#else
    return window->roundingPower();
#endif
}
template <typename Window> int borderSize(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->presentation().borderSize();
#else
    return window->getRealBorderSize();
#endif
}
template <typename Window> decltype(auto) group(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->grouping().group();
#else
    return (window->m_group);
#endif
}
template <typename Workspace> bool specialWorkspace(const Workspace& workspace) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return workspace->type() == ::Workspace::eWorkspaceType::SPECIAL;
#else
    return workspace->m_isSpecialWorkspace;
#endif
}
template <typename Window> const std::string& appID(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->metadata().appID();
#else
    return window->m_class;
#endif
}
template <typename Window> const std::string& initialAppID(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->metadata().initialAppID();
#else
    return window->m_initialClass;
#endif
}
template <typename Window> const std::string& title(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->metadata().title();
#else
    return window->m_title;
#endif
}
template <typename Window> const std::string& initialTitle(const Window& window) {
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
    return window->metadata().initialTitle();
#else
    return window->m_initialTitle;
#endif
}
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
