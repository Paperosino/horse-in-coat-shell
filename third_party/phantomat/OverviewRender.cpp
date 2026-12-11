#include "../../native/render-state.hpp"
#include "OverviewRender.hpp"
#include <chrono>
#include <cmath>
#include <sstream>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/RectPassElement.hpp>
#include <hyprutils/utils/ScopeGuard.hpp>

namespace OverviewRender {

void flushPass(PHLMONITOR monitor) {
    if (!monitor || hics::render::passes().empty())
        return;

    // Sub-passes include wallpaper capture into temporary framebuffers. Their
    // per-element damage and clipping must never become the next pass's state.
    auto& state = hics::render::data();
    const auto damage = state.damage;
    const auto clip = state.clipBox;
    const auto transform = state.renderModif;
    const auto window = state.currentWindow;
    const auto uvTL = state.primarySurfaceUVTopLeft, uvBR = state.primarySurfaceUVBottomRight;
    const auto nearest = state.useNearestNeighbor;
    Hyprutils::Utils::CScopeGuard restore([&] {
        state.damage = damage; state.clipBox = clip; state.renderModif = transform;
        state.currentWindow = window; state.primarySurfaceUVTopLeft = uvTL;
        state.primarySurfaceUVBottomRight = uvBR; state.useNearestNeighbor = nearest;
    });
    #ifdef HICS_RENDER_CONTEXT
    hics::render::passes().render(hics::render::frame(), CRegion{CBox{{}, monitor->m_transformedSize}});
#else
    hics::render::passes().render(CRegion{CBox{{}, monitor->m_transformedSize}});
#endif
    hics::render::passes().clear();
}

void queueBlur(const CBox& box, int rounding, float roundingPower, float alpha, bool usePrecomputedBlur) {
    if (alpha <= 0.F)
        return;

    if (box.empty())
        return;

    CRectPassElement::SRectData data;
    data.box           = box;
    data.color         = CHyprColor{0.F, 0.F, 0.F, 0.F};
    data.round         = rounding;
    data.roundingPower = roundingPower;
    data.blur          = true;
    data.blurA         = alpha;
    data.xray          = usePrecomputedBlur;
    hics::render::passes().add(makeUnique<CRectPassElement>(data));
}

void renderBlur(PHLMONITOR monitor, const CBox& box, int rounding, float roundingPower, float alpha, bool usePrecomputedBlur) {
    if (!monitor)
        return;

    queueBlur(box, rounding, roundingPower, alpha, usePrecomputedBlur);
    flushPass(monitor);
}

}
