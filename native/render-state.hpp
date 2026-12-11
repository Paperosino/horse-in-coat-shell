#pragma once
#include "hyprland-version.hpp"
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/Context.hpp>
#endif
#include <hyprland/src/render/Renderer.hpp>
// 0.57 moved the per-frame render data and pass list out of IHyprRenderer into
// the CRenderContext that drawTex receives. Modules read them through this
// header so a single place decides where the frame state lives.
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/Context.hpp>
#include "render-dispatch/dispatch.hpp"
#define HICS_RENDER_CONTEXT 1
#endif
#include <cstdio>
#include <cstdlib>

namespace hics::render {
#ifdef HICS_RENDER_CONTEXT
inline Render::CRenderContext& frame() {
    const auto CTX = context();
    if (!CTX) {
        // Never silently fall back to freed or unrelated render state.
        std::fputs("hics: render state requested outside a draw callback\n", stderr);
        std::abort();
    }
    return *CTX;
}
// Preferred form: the caller already holds the frame context (hooks receive it).
inline Render::SRenderData& data(Render::CRenderContext& ctx) {
    return ctx.m_data;
}
inline Render::CRenderPass& passes(Render::CRenderContext& ctx) {
    return ctx.m_pass;
}
inline bool& blockSurfaceFeedback(Render::CRenderContext& ctx) {
    return ctx.m_blockSurfaceFeedback;
}
// Fallback for code that runs inside the texture-draw callback only.
inline Render::SRenderData& data() {
    return frame().m_data;
}
inline Render::CRenderPass& passes() {
    return frame().m_pass;
}
inline bool& blockSurfaceFeedback() {
    return frame().m_blockSurfaceFeedback;
}
#else
inline Render::SRenderData& data() {
    return g_pHyprRenderer->m_renderData;
}
inline Render::CRenderPass& passes() {
    return g_pHyprRenderer->m_renderPass;
}
inline bool& blockSurfaceFeedback() {
    return g_pHyprRenderer->m_bBlockSurfaceFeedback;
}
#endif
}

// Pass-element overrides: 0.57 hands each callback the frame's render context.
#ifdef HICS_RENDER_CONTEXT
#define HICS_PASS_CONTEXT_DECL
#define HICS_PASS_CONTEXT_ARG Render::CRenderContext& ctx
#define HICS_PASS_CONTEXT_USE
#else
#define HICS_PASS_CONTEXT_DECL
#define HICS_PASS_CONTEXT_ARG
#define HICS_PASS_CONTEXT_USE
#endif
