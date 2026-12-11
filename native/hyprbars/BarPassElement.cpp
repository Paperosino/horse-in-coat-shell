#include "BarPassElement.hpp"
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#if __has_include(<hyprland/src/render/Context.hpp>)
#include <hyprland/src/render/Context.hpp>
#define HICS_PASS_CONTEXT Render::CRenderContext& ctx
#define HICS_PASS_RENDER_DATA ctx.m_data
#else
#define HICS_PASS_CONTEXT
#define HICS_PASS_RENDER_DATA g_pHyprRenderer->m_renderData
#endif
#include "barDeco.hpp"

using namespace Render::GL;

CBarPassElement::CBarPassElement(const CBarPassElement::SBarData& data_) : data(data_) {
    ;
}

std::vector<UP<IPassElement>> CBarPassElement::draw(HICS_PASS_CONTEXT) {
#if __has_include(<hyprland/src/render/Context.hpp>)
    data.deco->renderPass(ctx, HICS_PASS_RENDER_DATA.pMonitor.lock(), data.a, data.presentation);
#else
    data.deco->renderPass(HICS_PASS_RENDER_DATA.pMonitor.lock(), data.a);
#endif
    return {};
}

bool CBarPassElement::needsLiveBlur(HICS_PASS_CONTEXT) {
    static auto PENABLEBLURGLOBAL = CConfigValue<Config::BOOL>("decoration:blur:enabled");

    CHyprColor  color = data.deco->m_bForcedBarColor.value_or(CHyprColor{static_cast<uint64_t>(g_pGlobalState->config.barColor->value())});
    color.a *= data.a;
    const bool SHOULDBLUR = g_pGlobalState->config.barBlur->value() && *PENABLEBLURGLOBAL && color.a < 1.F;

    return SHOULDBLUR;
}

std::optional<CBox> CBarPassElement::boundingBox(HICS_PASS_CONTEXT) {
    // Temporary fix: expand the bar bb a bit, otherwise occlusion gets too aggressive.
#if __has_include(<hyprland/src/render/Context.hpp>)
    return data.deco->assignedBoxGlobal(data.presentation).translate(-HICS_PASS_RENDER_DATA.pMonitor->m_position).expand(10);
#else
    return data.deco->assignedBoxGlobal().translate(-HICS_PASS_RENDER_DATA.pMonitor->m_position).expand(10);
#endif
}

bool CBarPassElement::needsPrecomputeBlur(HICS_PASS_CONTEXT) {
    return false;
}
