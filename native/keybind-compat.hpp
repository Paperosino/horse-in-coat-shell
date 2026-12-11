#pragma once
#include <cstdint>
#include <functional>
#include <optional>
#include <string>
#include <string_view>
#include <vector>
#include "window-compat.hpp"
#ifdef HICS_HYPRLAND_057
#include <format>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/keybinds/Manager.hpp>
#include <hyprland/src/keybinds/Resolver.hpp>
#else
#include <hyprland/src/managers/KeybindManager.hpp>
#define HICS_KEYBINDS_LEGACY 1
#endif

// Hyprland 0.57 replaced the flat CKeybindManager with Keybinds::CKeybindManager,
// a separate registry, a resolver and the Config::Actions layer, and dropped the
// dispatcher table and the "current keybind" field. Consumers only need the
// active submap, a parsed modifier mask, the mouse binds of a submap and the
// group lock, so this header keeps that surface stable for both ABI versions.
namespace hics::keybinds {
struct BindView {
    std::string key;
    std::string handler;
    std::string argument;
    std::string submap;
    uint32_t    modmask    = 0;
    bool        ignoreMods = false;
    bool        mouse      = false;
    bool        usable     = false;
};

#ifdef HICS_KEYBINDS_LEGACY
inline auto manager() {
    return g_pKeybindManager.get();
}
inline uint32_t modMask(const std::string& modifiers) {
    return manager() ? manager()->stringToModMask(modifiers) : 0;
}
inline std::string currentSubmap() {
    return manager() ? manager()->getCurrentSubmap().name : std::string{};
}
inline bool hasSubmap(std::string_view name) {
    if (!manager())
        return false;
    return std::ranges::any_of(manager()->m_keybinds, [name](const auto& bind) { return bind && bind->submap.name == name; });
}
inline bool dispatcherExists(std::string_view name) {
    return manager() && manager()->m_dispatchers.contains(std::string{name});
}
inline std::vector<BindView> binds(std::string_view submap) {
    std::vector<BindView> result;
    if (!manager())
        return result;
    for (const auto& bind : manager()->m_keybinds) {
        if (!bind || bind->submap.name != submap)
            continue;
        BindView view;
        view.key        = bind->key;
        view.handler    = bind->handler;
        view.argument   = bind->arg;
        view.submap     = bind->submap.name;
        view.modmask    = static_cast<uint32_t>(bind->modmask);
        view.ignoreMods = bind->ignoreMods;
        view.mouse      = bind->mouse;
        view.usable     = bind->enabled && !bind->shadowed;
        result.push_back(std::move(view));
    }
    return result;
}
inline std::string currentKeybindHandler() {
    return manager() && manager()->m_currentKeybind ? manager()->m_currentKeybind->handler : std::string{};
}
inline std::string currentKeybindKey() {
    return manager() && manager()->m_currentKeybind ? manager()->m_currentKeybind->key : std::string{};
}
inline bool groupsLocked() {
    return manager() && manager()->m_groupsLocked;
}
inline bool setSubmap(const std::string& name) {
    if (!manager())
        return false;
    const auto DISPATCHER = manager()->m_dispatchers.find("submap");
    return DISPATCHER != manager()->m_dispatchers.end() && DISPATCHER->second(name).success;
}
inline bool invokeDispatcher(const std::string& name, const std::string& argument) {
    if (!manager())
        return false;
    const auto DISPATCHER = manager()->m_dispatchers.find(name);
    if (DISPATCHER == manager()->m_dispatchers.end())
        return false;
    return DISPATCHER->second(argument).success;
}
inline bool signalWindow(const std::string& address, int signal) {
    return invokeDispatcher("signalwindow", address + "," + std::to_string(signal));
}
#ifndef HICS_PINNED_SCROLL_TIMER
// The throttle timer is private; without the pin the scroll never reads as
// throttled, which is the safe direction.
inline uint64_t scrollAgeMillis() {
    return UINT64_MAX;
}
#endif
inline std::optional<BindView> findMouseBind(const std::string& key, uint32_t mods, std::string_view submap) {
    for (const auto& bind : binds(submap))
        if (bind.usable && bind.key == key && (bind.modmask == mods || bind.ignoreMods))
            return bind;
    return std::nullopt;
}
#else
// 0.57 has no "keybind currently invoking" field. A callback that needs it
// installs its own metadata through this slot for the duration of the call.
inline thread_local std::optional<BindView> invoking;
inline auto* manager() {
    return Keybinds::mgr().get();
}
inline uint32_t modMask(const std::string& modifiers) {
    return manager() ? static_cast<uint32_t>(Keybinds::modMaskFromString(modifiers)) : 0u;
}
inline std::string currentSubmap() {
    const auto* MGR = manager();
    return MGR ? std::string{MGR->currentSubmap()} : std::string{};
}
inline bool hasSubmap(std::string_view name) {
    const auto* MGR = manager();
    return MGR && MGR->registry().hasSubmap(name);
}
// 0.57 exposes actions as typed functions, not a name-keyed dispatcher table,
// so only the dispatchers this module forwards to can be resolved by name.
inline bool dispatcherExists(std::string_view name) {
    return name == "submap" || name == "mouse" || name == "global";
}
inline std::vector<BindView> binds(std::string_view submap) {
    std::vector<BindView> result;
    const auto*           MGR = manager();
    if (!MGR)
        return result;
    for (const auto& bind : MGR->registry().binds()) {
        if (!bind || bind->metadata().submap != submap)
            continue;
        const auto& META = bind->metadata();
        const auto& KEYS = bind->keyNames();
        result.push_back({KEYS.empty() ? std::string{} : std::string{KEYS.front()}, META.handler, META.argument, META.submap,
                          static_cast<uint32_t>(bind->modifierMask()), bind->hasFlag(Keybinds::BIND_FLAG_IGNORE_MODS),
                          bind->hasFlag(Keybinds::BIND_FLAG_MOUSE), bind->enabled()});
    }
    return result;
}
inline std::string currentKeybindHandler() {
    if (invoking)
        return invoking->handler;
    // Native 0.57 Lua callbacks are run inside the action invocation scope.
    return Config::Actions::state()->m_bindInvocationDepth > 0 ? "__lua" : std::string{};
}
inline std::string currentKeybindKey() {
    if (invoking)
        return invoking->key;
    const auto& state = *Config::Actions::state();
    if (state.m_bindInvocationDepth > 0 && state.m_lastMouseCode != 0)
        return "mouse:" + std::to_string(state.m_lastMouseCode);
    return {};
}
#ifndef HICS_PINNED_SCROLL_TIMER
inline uint64_t scrollAgeMillis() {
    return UINT64_MAX;
}
#endif
inline bool groupsLocked() {
    return Desktop::windowState()->groupsLocked();
}
inline std::optional<BindView> findMouseBind(const std::string& key, uint32_t mods, std::string_view submap) {
    for (const auto& bind : binds(submap))
        if (bind.usable && bind.key == key && (bind.modmask == mods || bind.ignoreMods))
            return bind;
    return std::nullopt;
}
inline bool setSubmap(const std::string& name) {
    return Config::Actions::setSubmap(name).has_value();
}
inline bool invokeDispatcher(const std::string& name, const std::string& argument) {
    if (name == "submap")
        return Config::Actions::setSubmap(argument).has_value();
    if (name == "mouse")
        return Config::Actions::mouse(argument).has_value();
    if (name == "global")
        return Config::Actions::global(argument).has_value();
    return false;
}
inline bool signalWindow(const std::string& address, int signal) {
    for (const auto& window : Desktop::windowState()->windows())
        if (window && std::format("0x{:x}", reinterpret_cast<uintptr_t>(window.get())) == address)
            return Config::Actions::signalWindow(signal, window).has_value();
    return false;
}
#endif
}