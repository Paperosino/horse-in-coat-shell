// Isolated-test fault injection only; never part of an installed plugin.
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
extern "C" {
#include <lua.h>
}
APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    HyprlandAPI::addLuaFunction(handle, "hics_input_test", "focused_layer", [](lua_State* L) -> int {
        const auto surface = g_pSeatManager->m_state.keyboardFocus.lock();
        const auto view = surface ? Desktop::View::CWLSurface::fromResource(surface) : nullptr;
        const auto layer = view ? Desktop::View::CLayerSurface::fromView(view->view()) : nullptr;
        lua_pushstring(L, layer ? layer->m_namespace.c_str() : "");
        return 1;
    });
    HyprlandAPI::addLuaFunction(handle, "hics_input_test", "drop_seat", [](lua_State*) -> int {
        g_pSeatManager->setKeyboardFocus(nullptr);
        return 0;
    });
    HyprlandAPI::addLuaFunction(handle, "hics_input_test", "drop_resource", [](lua_State*) -> int {
        g_pSeatManager->m_state.keyboardFocusResource.reset();
        return 0;
    });
    HyprlandAPI::addLuaFunction(handle, "hics_input_test", "background", [](lua_State* L) -> int {
        const auto monitor = Desktop::focusState()->monitor();
        for (const auto& group : monitor->m_layerSurfaceLayers)
            for (const auto& weak : group) {
                const auto layer = weak.lock();
                if (!layer || layer->m_namespace != "hyprstack-background" || !layer->wlSurface()) continue;
                Desktop::focusState()->rawSurfaceFocus(layer->wlSurface()->resource());
                lua_pushboolean(L, true);
                return 1;
            }
        return 0;
    });
    static WP<CWLSeatResource> previous;
    HyprlandAPI::addLuaFunction(handle, "hics_input_test", "remember", [](lua_State*) -> int {
        previous = g_pSeatManager->m_state.keyboardFocusResource;
        return 0;
    });
    HyprlandAPI::addLuaFunction(handle, "hics_input_test", "stale", [](lua_State*) -> int {
        g_pSeatManager->m_state.keyboardFocusResource = previous;
        return 0;
    });
    return {"hics-input-test", "Private test focus fault", "hics", "1"};
}
APICALL EXPORT void PLUGIN_EXIT() {}
