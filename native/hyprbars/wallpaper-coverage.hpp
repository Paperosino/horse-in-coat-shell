#pragma once
#ifdef HICS_HYPRLAND_057
#include "../ipc-event.hpp"
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/render/Texture.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>

namespace hics::wallpaper {
inline bool covered(const PHLMONITOR& monitor) {
    const auto& fs = Fullscreen::controller();
    if (!monitor->m_activeWorkspace || !fs->hasFullscreen(monitor))
        return false;
    const auto w = fs->getFullscreenWindow(monitor);
    if (!validMapped(w) || w->isHidden() || !w->wlSurface() || w->wlSurface()->m_alphaModifier != 1.F)
        return false;

    constexpr auto current = Desktop::View::IGeometric::GEOMETRIC_CURRENT;
    if (window::floatingPosition(w) != monitor->m_position || w->size(current) != monitor->m_size)
        return false;
    const auto surface = w->getSolitaryResource();
    if (!surface || surface != w->wlSurface()->resource() || !surface->m_current.texture)
        return false;
    const auto scene = w->presentation().renderPresentation();
    if (scene.workspaceOffsetAnimating || scene.workspaceOffset != Vector2D{} || scene.alpha != 1.F ||
        scene.fadeAlpha != 1.F || !w->presentation().opaque(scene))
        return false;
    const auto& state = surface->m_current;
    if (state.texture->m_opaque)
        return true;
    // Extents alone also cover surfaces with a transparent hole in the middle.
    const pixman_box32_t box{0, 0, int(state.size.x), int(state.size.y)};
    return box.x2 > 0 && box.y2 > 0 && pixman_region32_contains_rectangle(state.opaque.pixman(), &box) == PIXMAN_REGION_IN;
}

inline void listen() {
    static std::unordered_map<std::string, bool> last;
    static auto removed = Event::bus()->m_events.monitor.destroyMon.listen([](PHLMONITOR m) { last.erase(m->m_name); });
    static auto mapped = Event::bus()->m_events.layer.opened.listen([](PHLLS layer) {
        if (layer->m_namespace == "hyprstack-background") last.clear();
    });
    static auto check = Event::bus()->m_events.render.preChecks.listen([](PHLMONITOR m) {
        const bool value = covered(m);
        const auto [it, inserted] = last.try_emplace(m->m_name, value);
        if (!inserted && it->second == value) return;
        it->second = value;
        ipc::post("hics_wallpaper", (value ? "1," : "0,") + m->m_name);
    });
}
}
#endif
