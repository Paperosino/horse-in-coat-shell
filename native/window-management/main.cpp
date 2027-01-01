#include "../window-compat.hpp"
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WaylandBackend.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/state/MonitorState.hpp>
extern "C" {
#include <lua.h>
#include <lauxlib.h>
}
#include "keyboard-focus.hpp"
#include "focus-bridge.hpp"

namespace {
using namespace Desktop::View;
// Same pinned member-pointer technique as capture/private-access.hpp.
struct Surface {
    using Type = WP<CXDGSurfaceResource> CWaylandBackend::*;
    friend Type member(Surface);
};
template<Surface::Type Field> struct Access {
    friend Surface::Type member(Surface) { return Field; }
};
template struct Access<&CWaylandBackend::m_resource>;
CFunctionHook* hintsHook = nullptr;

SGeometryHints hints(const CWaylandBackend* backend, eBackendState state) {
    auto result = reinterpret_cast<decltype(&hints)>(hintsHook->m_original)(backend, state);
    const auto surface = (backend->*member(Surface{})).lock();
    const auto top = surface ? surface->m_toplevel.lock() : nullptr;
    if (!top) return result; // keep the compositor's cached values during teardown
    // xdg_toplevel sizes describe window geometry, excluding client shadows.
    const auto& limits = state == eBackendState::BACKEND_STATE_PENDING ? top->m_pending : top->m_current;
    constexpr auto unlimited = std::numeric_limits<double>::max();
    result.minSize = Vector2D{std::max(1., limits.minSize.x), std::max(1., limits.minSize.y)};
    result.maxSize = Vector2D{limits.maxSize.x < 5 ? unlimited : limits.maxSize.x,
                              limits.maxSize.y < 5 ? unlimited : limits.maxSize.y};
    return result;
}

int relation(lua_State* L) {
    const std::string address = luaL_checkstring(L, 1), id = luaL_checkstring(L, 2);
    for (const auto& w : Desktop::windowState()->windows()) {
        if (!validMapped(w) || std::format("{:x}", hics::window::stableID(w)) != id ||
            std::format("0x{:x}", reinterpret_cast<uintptr_t>(w.get())) != address || hics::window::overrideRedirect(w)) continue;
        const auto parent = hics::window::parent(w);
        const auto traits = w->backend().traits();
        const auto size = w->backend().geometryHints(eBackendState::BACKEND_STATE_CURRENT);
        const bool fixed = size.minSize && size.maxSize && *size.minSize == *size.maxSize && size.minSize->x > 0 && size.minSize->y > 0;
        // The X11 backend also recognizes WM_WINDOW_ROLE and EWMH dialog,
        // splash and utility types without WM_TRANSIENT_FOR. Never invent an
        // owner for these windows or confuse a float rule with a protocol role.
        const char* kind = "normal";
        if (traits.modal) kind = "modal";
        else if (parent) kind = "child";
        else if (fixed) kind = "fixed";
        else if (traits.transient || traits.suggestsFloat) kind = "utility";
        lua_pushstring(L, kind);
        if (!validMapped(parent)) return 1;
        lua_pushstring(L, std::format("0x{:x}", reinterpret_cast<uintptr_t>(parent.get())).c_str());
        lua_pushstring(L, std::format("{:x}", hics::window::stableID(parent)).c_str());
        return 3;
    }
    return 0;
}
}

APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    if (std::string(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("hics window management: compositor ABI mismatch");
    for (const auto& fn : HyprlandAPI::findFunctionsByName(handle, "geometryHints")) {
        if (fn.demangled != "Desktop::View::CWaylandBackend::geometryHints(Desktop::View::eBackendState) const") continue;
        hintsHook = HyprlandAPI::createFunctionHook(handle, fn.address, reinterpret_cast<void*>(hints));
        break;
    }
    if (!hintsHook || !hintsHook->hook()) throw std::runtime_error("hics: cannot attach xdg size adapter");
    if (!HyprlandAPI::addLuaFunction(handle, "hics_windows", "relation", relation) ||
        !HyprlandAPI::addLuaFunction(handle, "hics_windows", "stacking", +[](lua_State* L) {
            HicsKeyboardFocus::stacking = lua_toboolean(L, 1);
            return 0;
        }) ||
        !HyprlandAPI::addLuaFunction(handle, "hics_windows", "shell_ready", +[](lua_State*) {
            HicsKeyboardFocus::repairFocus(true);
            return 0;
        })) throw std::runtime_error("hics: cannot register window policy");
    HicsKeyboardFocus::install(handle);
#ifndef NO_XWAYLAND
    hics::focus::subscribe(HicsKeyboardFocus::restoreLostInput);
#endif
    return {"hics-window-management", "Window relations, focus and geometry", "hics", "1.0"};
}
APICALL EXPORT void PLUGIN_EXIT() {
    hics::focus::subscribe(nullptr);
    HicsKeyboardFocus::remove();
    if (hintsHook) hintsHook->unhook();
    hintsHook = nullptr;
}
