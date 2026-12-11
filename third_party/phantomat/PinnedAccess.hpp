#pragma once
#include <hyprland/src/managers/input/InputManager.hpp>
#include "../../native/keybind-compat.hpp"
#include <hyprland/src/render/OpenGL.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/window/X11Backend.hpp>
#endif
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/decorations/CHyprBorderDecoration.hpp>
#include <hyprland/src/render/decorations/CHyprDropShadowDecoration.hpp>
#include <hyprland/src/render/decorations/CHyprInnerGlowDecoration.hpp>
#include "../../native/window-compat.hpp"
#endif
#include <hyprland/src/render/Renderer.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/Context.hpp>
#include <hyprland/src/render/WindowRenderPresentation.hpp>
#endif
#include <hyprland/src/render/pass/Pass.hpp>
#include <hyprland/src/render/decorations/CHyprGroupBarDecoration.hpp>
#include <hyprland/src/render/decorations/DecorationPositioner.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/view/Group.hpp>
#include <hyprland/src/desktop/view/Popup.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/popup/PopupBackend.hpp>
#endif
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/window/Window.hpp>
#else
#include <hyprland/src/desktop/view/Window.hpp>
#endif
#include <hyprland/src/layout/algorithm/tiled/scrolling/ScrollingAlgorithm.hpp>
#include <memory>
#include <utility>

// Pinned ABI adapters. Explicit instantiation may name private members without
// changing class definitions or access specifiers in transitive headers.
namespace HicsPinned {
namespace { // TU-local tags keep one explicit instantiation per specialization (C++23 [temp.spec.general]/5-6).
template<class Tag, auto Pointer> struct Access { friend auto member(Tag) { return Pointer; } };
#define HICS_PINNED_MEMBER(Tag, Class, Name) \
    struct Tag { friend auto member(Tag); }; \
    template struct Access<Tag, &Class::Name>;
HICS_PINNED_MEMBER(CursorSurface, CInputManager, m_cursorSurfaceInfo)
#ifndef HICS_KEYBINDS_LEGACY
// 0.57 keeps the scroll throttle timer private on the new manager class.
HICS_PINNED_MEMBER(ScrollTimer, Keybinds::CKeybindManager, m_scrollTimer)
#endif
HICS_PINNED_MEMBER(FinalShader, Render::GL::CHyprOpenGLImpl, m_finalScreenShader)
HICS_PINNED_MEMBER(ScrollingData, Layout::Tiled::CScrollingAlgorithm, m_scrollingData)
HICS_PINNED_MEMBER(ScrollingFocus, Layout::Tiled::CScrollingAlgorithm, focusTargetUpdate)
#ifndef HICS_HYPRLAND_057
HICS_PINNED_MEMBER(PopupResource, Desktop::View::CPopup, m_resource)
HICS_PINNED_MEMBER(PopupOwner, Desktop::View::CPopup, m_windowOwner)
HICS_PINNED_MEMBER(PopupParentCoords, Desktop::View::CPopup, t1ParentCoords)
#else
HICS_PINNED_MEMBER(PopupBackend, Desktop::View::CPopup, m_backend)
#endif
#ifdef HICS_HYPRLAND_057
HICS_PINNED_MEMBER(X11Surface, Desktop::View::CX11Backend, m_xwaylandSurface)
#endif
#ifdef HICS_HYPRLAND_057
HICS_PINNED_MEMBER(BorderGradient, CHyprBorderDecoration, m_gradient)
HICS_PINNED_MEMBER(ShadowGradient, CHyprDropShadowDecoration, m_gradient)
HICS_PINNED_MEMBER(GlowGradient, CHyprInnerGlowDecoration, m_gradient)
#endif
HICS_PINNED_MEMBER(FocusWindow, Desktop::CFocusState, m_focusWindow)
HICS_PINNED_MEMBER(FocusSurface, Desktop::CFocusState, m_focusSurface)
HICS_PINNED_MEMBER(PassElements, Render::CRenderPass, m_passElements)
HICS_PINNED_MEMBER(DecorationData, CDecorationPositioner, getDataFor)
HICS_PINNED_MEMBER(GroupBarBox, CHyprGroupBarDecoration, m_assignedBox)
HICS_PINNED_MEMBER(GroupVisibility, Desktop::View::CGroup, updateWindowVisibility)
HICS_PINNED_MEMBER(WindowHidden, Desktop::View::CWindow, m_hidden)
#ifndef HICS_HYPRLAND_057
HICS_PINNED_MEMBER(RenderWindow, Render::IHyprRenderer, renderWindow)
#else
struct RenderWindowWithContext {
    friend auto member(RenderWindowWithContext);
};
template struct Access<RenderWindowWithContext,
                       static_cast<void (Render::IHyprRenderer::*)(Render::CRenderContext&, PHLWINDOW, PHLMONITOR, const Render::SWindowRenderPresentation&, const Time::steady_tp&, bool,
                                                                   Render::eRenderPassMode, bool, bool)>(&Render::IHyprRenderer::renderWindow)>;
#endif
#ifndef HICS_HYPRLAND_057
HICS_PINNED_MEMBER(RenderLayer, Render::IHyprRenderer, renderLayer)
#else
// renderLayer stays protected in 0.57 and now takes the frame context.
struct RenderLayerWithContext {
    friend auto member(RenderLayerWithContext);
};
template struct Access<RenderLayerWithContext,
                       static_cast<void (Render::IHyprRenderer::*)(Render::CRenderContext&, PHLLS, PHLMONITOR, const Time::steady_tp&, bool, bool, bool)>(&Render::IHyprRenderer::renderLayer)>;

#endif
#ifndef HICS_HYPRLAND_057
HICS_PINNED_MEMBER(RenderBackground, Render::IHyprRenderer, renderBackground)
#else
struct RenderBackgroundWithContext {
    friend auto member(RenderBackgroundWithContext);
};
template struct Access<RenderBackgroundWithContext, static_cast<void (Render::IHyprRenderer::*)(Render::CRenderContext&, PHLMONITOR)>(&Render::IHyprRenderer::renderBackground)>;
#endif
#undef HICS_PINNED_MEMBER
#ifndef HICS_HYPRLAND_057
struct ShouldBlur { friend auto member(ShouldBlur); };
template struct Access<ShouldBlur, static_cast<bool (Render::IHyprRenderer::*)(PHLWINDOW)>(&Render::IHyprRenderer::shouldBlur)>;
#endif

template<class Object, class Tag> decltype(auto) field(const Object& object, Tag tag) {
    return (std::to_address(object)->*member(tag));
}
template<class Object, class Tag, class... Args> decltype(auto) call(const Object& object, Tag tag, Args&&... args) {
    return (std::to_address(object)->*member(tag))(std::forward<Args>(args)...);
}
}
} // namespace HicsPinned



#ifdef HICS_HYPRLAND_057
namespace hics::window {
// The X11 backend keeps its surface private, so the pin above reaches it.
inline SP<CXWaylandSurface> xwaylandSurface(const PHLWINDOW& window) {
    if (!window)
        return {};
    return HicsPinned::field(static_cast<Desktop::View::CX11Backend*>(std::addressof(window->backend())), HicsPinned::X11Surface{}).lock();
}
inline Vector2D xwaylandPositionToReal(const PHLWINDOW& window, const Vector2D& pos) {
    return window->backend().clientToLogical(CBox{pos, {0, 0}}, window->m_monitor.lock()).pos();
}
inline Vector2D xwaylandSizeToReal(const PHLWINDOW& window, const Vector2D& size) {
    return window->backend().clientToLogical(CBox{{0, 0}, size}, window->m_monitor.lock()).size();
}
}
#endif

#if defined(HICS_HYPRLAND_057) && __has_include(<hyprland/src/render/decorations/CHyprBorderDecoration.hpp>)
namespace hics::window {
inline Config::CGradientValueData decorationGradient(const SP<CHyprBorderDecoration>& decoration) {
    return HicsPinned::field(decoration, HicsPinned::BorderGradient{}).renderState().current;
}
inline Config::CGradientValueData decorationGradient(const SP<CHyprDropShadowDecoration>& decoration) {
    return HicsPinned::field(decoration, HicsPinned::ShadowGradient{}).renderState().current;
}
inline Config::CGradientValueData decorationGradient(const SP<CHyprInnerGlowDecoration>& decoration) {
    return HicsPinned::field(decoration, HicsPinned::GlowGradient{}).renderState().current;
}
inline void setDecorationGradient(const SP<CHyprBorderDecoration>& decoration, const Config::CGradientValueData& colour) {
    HicsPinned::field(decoration, HicsPinned::BorderGradient{}).setTarget(colour, false);
}
inline void setDecorationGradient(const SP<CHyprDropShadowDecoration>& decoration, const Config::CGradientValueData& colour) {
    HicsPinned::field(decoration, HicsPinned::ShadowGradient{}).setTarget(colour, false);
}
inline void setDecorationGradient(const SP<CHyprInnerGlowDecoration>& decoration, const Config::CGradientValueData& colour) {
    HicsPinned::field(decoration, HicsPinned::GlowGradient{}).setTarget(colour, false);
}
inline bool decorationAnimating(const SP<IHyprWindowDecoration>& decoration) {
    if (const auto BORDER = dynamicPointerCast<CHyprBorderDecoration>(decoration))
        return HicsPinned::field(BORDER, HicsPinned::BorderGradient{}).renderState().transitioning;
    if (const auto SHADOW = dynamicPointerCast<CHyprDropShadowDecoration>(decoration))
        return HicsPinned::field(SHADOW, HicsPinned::ShadowGradient{}).renderState().transitioning;
    if (const auto GLOW = dynamicPointerCast<CHyprInnerGlowDecoration>(decoration))
        return HicsPinned::field(GLOW, HicsPinned::GlowGradient{}).renderState().transitioning;
    return false;
}
}
#endif

// Popup repositioning for the canvas. 0.57 hides the xdg-popup resource behind
// a PopupBackend and makes the T1 owner public; 0.56 keeps both as fields.
namespace hics::popup {
inline bool reposition(Desktop::View::CPopup* popup, const CBox& available) {
    if (!popup)
        return false;
#ifdef HICS_HYPRLAND_057
    const auto OWNER = popup->windowOwner();
    if (!OWNER)
        return false;
    const auto BACKEND = HicsPinned::field(popup, HicsPinned::PopupBackend{});
    if (!BACKEND || !BACKEND->valid())
        return false;
    BACKEND->applyPositioning(available, OWNER->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT));
    return true;
#else
    if (!HicsPinned::field(popup, HicsPinned::PopupResource{}) || HicsPinned::field(popup, HicsPinned::PopupOwner{}).expired())
        return false;
    HicsPinned::field(popup, HicsPinned::PopupResource{})->applyPositioning(available, HicsPinned::call(popup, HicsPinned::PopupParentCoords{}));
    return true;
#endif
}
}
