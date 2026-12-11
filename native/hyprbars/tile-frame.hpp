// Square shared tile edges, concentric accent arcs at the desktop frame.
#pragma once
#include "../../native/render-state.hpp"
#include "../window-compat.hpp"
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/plugins/HookSystem.hpp>
#include <hyprland/src/render/ElementRenderer.hpp>
#include <hyprland/src/render/Renderer.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/Context.hpp>
#define HICS_BORDER_CONTEXT Render::CRenderContext& ctx,
#define HICS_BORDER_ARGUMENT ctx,
#define HICS_BORDER_DATA ctx.m_data
#else
#define HICS_BORDER_CONTEXT
#define HICS_BORDER_ARGUMENT
#define HICS_BORDER_DATA hics::render::data()
#endif
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/workspace/HLWorkspace.hpp>
#else
#include <hyprland/src/desktop/Workspace.hpp>
#endif
#include <hyprland/src/layout/space/Space.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <nlohmann/json.hpp>
#include <map>
#include <array>

bool hyprstackOverviewRendering(PHLMONITOR monitor);
namespace HyprstackTileFrame {
static std::map<std::string, double> radii;
static CFunctionHook* borderHook = nullptr;
using BorderDraw = void (*)(void*, HICS_BORDER_CONTEXT WP<CBorderPassElement>, const CRegion&);

static void drawBorder(void* renderer, HICS_BORDER_CONTEXT WP<CBorderPassElement> element, const CRegion& damage) {
    const auto original = reinterpret_cast<BorderDraw>(borderHook->m_original);
    const auto window = element ? element->m_data.window.lock() : nullptr;
    const auto monitor = HICS_BORDER_DATA.pMonitor.lock();
    if (!window || !monitor || !Desktop::View::validMapped(window) || hics::window::floating(window) || hics::window::pinned(window) ||
        !window->m_workspace || !hics::window::space(window->m_workspace) || hics::window::specialWorkspace(window->m_workspace) ||
        !radii.contains(monitor->m_name) || radii.at(monitor->m_name) <= 0 || hyprstackOverviewRendering(monitor) ||
        Fullscreen::controller()->getFullscreenModes(window).internal != Fullscreen::FSMODE_NONE) {
        original(renderer, HICS_BORDER_ARGUMENT element, damage); return;
    }
    const auto area = hics::window::space(window->m_workspace)->workArea();
    const double border = hics::window::borderSize(window);
    const CBox outer{window->positionAnimation()->goal()-Vector2D{border,border},
        window->sizeAnimation()->goal()+Vector2D{2*border,2*border}};
    const bool left = std::abs(outer.x-area.x) <= 1, right = std::abs(outer.x+outer.w-area.x-area.w) <= 1;
    const bool top = std::abs(outer.y-area.y) <= 1, bottom = std::abs(outer.y+outer.h-area.y-area.h) <= 1;
    const std::array<bool,4> corners{left&&top, right&&top, left&&bottom, right&&bottom};
    if (std::ranges::none_of(corners, [](bool value) { return value; })) {
        auto data=element->m_data;
        data.round=data.outerRound=0;
        const auto part=makeShared<CBorderPassElement>(data);
        original(renderer, HICS_BORDER_ARGUMENT part, damage); return;
    }
    auto& render = HICS_BORDER_DATA;
    const auto savedDamage = render.damage.copy();
    auto bounds = element->m_data.box.copy().expand(std::round(border*monitor->m_scale));
    render.renderModif.applyToBox(bounds);
    const auto midpoint = bounds.middle().round();
    const std::array<CBox,4> quarters{{
        {bounds.x,bounds.y,midpoint.x-bounds.x,midpoint.y-bounds.y},
        {midpoint.x,bounds.y,bounds.x+bounds.w-midpoint.x,midpoint.y-bounds.y},
        {bounds.x,midpoint.y,midpoint.x-bounds.x,bounds.y+bounds.h-midpoint.y},
        {midpoint.x,midpoint.y,bounds.x+bounds.w-midpoint.x,bounds.y+bounds.h-midpoint.y}}};
    const int radius = std::round(radii.at(monitor->m_name)*monitor->m_scale);
    const int thickness = std::round(border*monitor->m_scale);
    for (size_t i=0; i<quarters.size(); ++i) {
        render.damage = savedDamage.copy().intersect(quarters[i]);
        if (render.damage.empty()) continue;
        auto data = element->m_data;
        data.round = corners[i] ? std::max(1,radius-thickness) : 0;
        data.outerRound = corners[i] ? radius : 0;
        data.roundingPower = 2.F;
        const auto part = makeShared<CBorderPassElement>(data);
        original(renderer, HICS_BORDER_ARGUMENT part, damage);
    }
    render.damage = savedDamage;
}
#undef HICS_BORDER_CONTEXT
#undef HICS_BORDER_ARGUMENT
#undef HICS_BORDER_DATA

static int luaFrame(lua_State* L) {
    const std::string monitor = luaL_checkstring(L,1);
    if (monitor == "status") {
        const auto value = nlohmann::json(radii).dump();
        lua_pushlstring(L,value.data(),value.size()); return 1;
    }
    if (monitor == "settle") {
        // A gap toggle changes both the tile mask and the shared edge geometry.
        // Commit those together instead of animating square corners past the
        // already rounded desktop frame.
        for (const auto& output : State::monitorState()->monitors())
            g_layoutManager->recalculateMonitor(output);
        for (const auto& window : Desktop::windowState()->windows()) {
            if (!Desktop::View::validMapped(window) || hics::window::floating(window) || window->isHidden()) continue;
            window->positionAnimation()->warp();
            window->sizeAnimation()->warp();
            window->sendWindowSize(true);
        }
        for (const auto& output : State::monitorState()->monitors())
            g_pHyprRenderer->damageMonitor(output);
        lua_pushboolean(L,true); return 1;
    }
    radii[monitor] = std::clamp(luaL_checknumber(L,2),0.0,100.0);
    for (const auto& output : State::monitorState()->monitors())
        if (output->m_name == monitor) g_pHyprRenderer->damageMonitor(output);
    lua_pushboolean(L,true); return 1;
}
static void remove(HANDLE handle) {
    if (borderHook) HyprlandAPI::removeFunctionHook(handle,borderHook);
    borderHook = nullptr; radii.clear();
}
static void install(HANDLE handle) {
    const auto matches = HyprlandAPI::findFunctionsByName(handle,"draw");
    const auto found = std::ranges::find_if(matches, [](const auto& function) {
        return function.demangled.starts_with("Render::GL::CGLElementRenderer::draw(") &&
            function.demangled.contains("CBorderPassElement");
    });
    if (found == matches.end()) throw std::runtime_error("[hyprstack] Missing pinned border renderer");
    borderHook = HyprlandAPI::createFunctionHook(handle,found->address,reinterpret_cast<void*>(&drawBorder));
    if (!borderHook || !borderHook->hook()) { remove(handle); throw std::runtime_error("[hyprstack] Cannot hook tile frame"); }
    HyprlandAPI::addLuaFunction(handle,"hyprbars","tile_frame",luaFrame);
}
}
