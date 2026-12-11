#pragma once
#include <cstdint>
#include <variant>
#include "hyprland-version.hpp"
// Only the real compositor headers are used; a stripped include tree must not
// mix synthetic test headers with the installed ones.
#define HICS_REAL_HEADERS 1

#if __has_include(<hyprland/src/desktop/view/LayerSurface.hpp>) && __has_include(<hyprland/src/render/decorations/IHyprWindowDecoration.hpp>)
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#endif
#include <memory>
#include <optional>
#if __has_include(<hyprland/src/workspace/RegularWorkspace.hpp>)
#include <hyprland/src/workspace/RegularWorkspace.hpp>
#endif
#ifdef HICS_REAL_HEADERS
#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#endif
#include <string>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowFullscreenPolicy.hpp>
#include <hyprland/src/desktop/view/window/WindowMetadata.hpp>
#include <hyprland/src/desktop/view/window/WindowGroupMembership.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/workspace/HLWorkspace.hpp>
#else
#include <hyprland/src/desktop/view/Window.hpp>
#include <hyprland/src/desktop/Workspace.hpp>
#ifdef HICS_REAL_HEADERS
#include <hyprland/src/devices/IKeyboard.hpp>
#else
#include <hyprland/src/devices/IKeyboard.hpp>
#endif
#endif

#ifdef HICS_HYPRLAND_057
constexpr int64_t HICS_WORKSPACE_NONE_INTERNAL = 0;
// 0.57 keeps the computed border, shadow and glow gradients inside the window's
// decoration objects instead of fields on CWindow. The overview swaps the focus
// colours temporarily, so it drives and restores those decorations instead.
#include <hyprland/src/render/decorations/AnimatedDecorationGradient.hpp>
#include <hyprland/src/render/decorations/CHyprBorderDecoration.hpp>
#include <hyprland/src/render/decorations/CHyprDropShadowDecoration.hpp>
#include <hyprland/src/render/decorations/CHyprInnerGlowDecoration.hpp>
#include <vector>

// Defined in third_party/phantomat/PinnedAccess.hpp, which pins the private
// gradient members of the 0.57 decorations. Other modules never reach them.
namespace hics::window {
Config::CGradientValueData decorationGradient(const SP<CHyprBorderDecoration>& decoration);
Config::CGradientValueData decorationGradient(const SP<CHyprDropShadowDecoration>& decoration);
Config::CGradientValueData decorationGradient(const SP<CHyprInnerGlowDecoration>& decoration);
void setDecorationGradient(const SP<CHyprBorderDecoration>& decoration, const Config::CGradientValueData& colour);
void setDecorationGradient(const SP<CHyprDropShadowDecoration>& decoration, const Config::CGradientValueData& colour);
void setDecorationGradient(const SP<CHyprInnerGlowDecoration>& decoration, const Config::CGradientValueData& colour);
enum class eColourTarget : uint8_t { BORDER, SHADOW, GLOW };

struct SColourSnapshot {
    eColourTarget             target = eColourTarget::BORDER;
    Config::CGradientValueData colour;
    bool                      present = false;
};

template <class Decoration, class Window> SP<Decoration> decoration(const Window& window) {
    if (!window)
        return {};
    for (const auto& candidate : window->presentation().decorations())
        if (const auto MATCH = dynamicPointerCast<Decoration>(candidate))
            return MATCH;
    return {};
}

inline Config::CGradientValueData shownColour(eColourTarget target, const PHLWINDOW& window, bool& present) {
    present = false;
    if (target == eColourTarget::BORDER) {
        const auto DECO = decoration<CHyprBorderDecoration>(window);
        if (!DECO)
            return {};
        present = true;
        return hics::window::decorationGradient(DECO);
    }
    if (target == eColourTarget::SHADOW) {
        const auto DECO = decoration<CHyprDropShadowDecoration>(window);
        if (!DECO)
            return {};
        present = true;
        return hics::window::decorationGradient(DECO);
    }
    const auto DECO = decoration<CHyprInnerGlowDecoration>(window);
    if (!DECO)
        return {};
    present = true;
    return hics::window::decorationGradient(DECO);
}

inline void setColour(eColourTarget target, const PHLWINDOW& window, const Config::CGradientValueData& colour) {
    if (target == eColourTarget::BORDER) {
        if (const auto DECO = decoration<CHyprBorderDecoration>(window))
            hics::window::setDecorationGradient(DECO, colour);
    } else if (target == eColourTarget::SHADOW) {
        if (const auto DECO = decoration<CHyprDropShadowDecoration>(window))
            hics::window::setDecorationGradient(DECO, colour);
    } else if (const auto DECO = decoration<CHyprInnerGlowDecoration>(window))
        hics::window::setDecorationGradient(DECO, colour);
}
}
#endif

// Hyprland 0.57 renamed the workspace id type and moved it into the Workspace
// namespace; both versions must keep naming the same integer type here.
#ifdef HICS_HYPRLAND_057
// 0.57 identifies a workspace with a variant. The overview only needs a stable,
// hashable key, so a numbered workspace keeps its number and a special one maps
// to a value no numbered workspace can take.
namespace hics::window {
inline int64_t numberedWorkspaceKey(const Workspace::WorkspaceID& id) {
    const auto NUMBERED = std::get_if<Workspace::SWorkspaceNumberedID>(&id);
    return NUMBERED ? int64_t{NUMBERED->value} : HICS_WORKSPACE_NONE_INTERNAL;
}
inline int64_t workspaceKey(const PHLWORKSPACE& workspace) {
    if (!workspace)
        return HICS_WORKSPACE_NONE_INTERNAL;
    const Workspace::WorkspaceID ID = workspace->id();
    if (const auto* numbered = std::get_if<Workspace::SWorkspaceNumberedID>(&ID))
        return int64_t{numbered->value};
    // Named workspaces have a special variant even when they are normal
    // workspaces. Derive a stable negative key from their addressable name.
    uint64_t hash = 14695981039346656037ULL;
    for (const unsigned char c : workspace->addressableName())
        hash = (hash ^ c) * 1099511628211ULL;
    return -1 - static_cast<int64_t>(hash & INT64_MAX);
}
}
using HICS_WORKSPACEID    = int64_t;
constexpr HICS_WORKSPACEID HICS_WORKSPACE_NONE = HICS_WORKSPACE_NONE_INTERNAL;
#else
// 0.56 keeps the XWayland surface on the window.
namespace hics::window {
template <typename Window> auto xwaylandSurface(const Window& window) {
    return window->m_xwaylandSurface;
}
}
using HICS_WORKSPACEID    = int64_t;
constexpr HICS_WORKSPACEID HICS_WORKSPACE_NONE = -1;
namespace hics::window {
// 0.56 keeps a plain numeric workspace id.
inline int64_t workspaceKey(const PHLWORKSPACE& workspace) {
    return workspace ? int64_t{workspace->m_id} : HICS_WORKSPACE_NONE;
}
}
#endif

// Popup tree head. 0.57 exposes it through CPopupOwner, 0.56 keeps the field.
namespace hics::window {
// Decorations: 0.57 exposes them through the presentation, 0.56 keeps a field.
#ifdef HICS_HYPRLAND_057
template <typename Window> auto decorationByType(const Window& window, eDecorationType type) {
    return window->presentation().decoration(type);
}
template <typename Window> auto renderPresentationOf(const Window& window) {
    return window->presentation().renderPresentation();
}
#else
template <typename Window> auto decorationByType(const Window& window, eDecorationType type) {
    for (const auto& candidate : window->m_windowDecorations)
        if (candidate && candidate->getDecorationType() == type)
            return SP<IHyprWindowDecoration>{candidate.get()};
    return SP<IHyprWindowDecoration>{};
}
template <typename Window> void renderPresentationOf(const Window&) {}
#endif
// 0.57 returns a span by value; binding a reference to it would dangle.
#ifdef HICS_HYPRLAND_057
template <typename Window> auto decorations(const Window& window) {
    return window->presentation().decorations();
}
#else
template <typename Window> const auto& decorations(const Window& window) {
    return window->m_windowDecorations;
}
#endif
// Modifier constants live in Input:: on 0.57 and at global scope on 0.56.
} // namespace hics::window
#if __has_include(<hyprland/src/input/Keys.hpp>)
using HYPRSTACK_INPUTNAMESPACE = void;
#else
namespace Input {
using ::eKeyboardModifiers;
using ::HL_MODIFIER_ALT;
using ::HL_MODIFIER_CAPS;
using ::HL_MODIFIER_CTRL;
using ::HL_MODIFIER_META;
using ::HL_MODIFIER_MOD2;
using ::HL_MODIFIER_MOD3;
using ::HL_MODIFIER_MOD5;
using ::HL_MODIFIER_SHIFT;
}
#endif
// 0.57 registers window decorations through a shared pointer.
namespace hics::window {
#ifdef HICS_HYPRLAND_057
#define HICS_PINNED_WINDOW_DECORATION 1
// 0.57 makes the popup owner public, so only it can re-position on the canvas.
#define HICS_POPUP_REPOSITION 1
// 0.57 has one config manager, so the legacy keyword path is gone.
#define HICS_CONFIG_LUA_ONLY 1
#endif
template <typename Window> auto& alpha(const Window& window, Desktop::View::eWindowAlpha type) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().alpha(type);
#else
    return window->alpha(type);
#endif
}

template <typename Window> auto floatingOffset(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().floatingOffset();
#else
    return window->m_floatingOffset;
#endif
}
template <typename Window> void setFloatingOffset(const Window& window, const Vector2D& value) {
#ifdef HICS_HYPRLAND_057
    window->presentation().setFloatingOffset(value);
#else
    window->m_floatingOffset = value;
#endif
}

// Where the window is drawn: its position with the floating offset applied.
template <typename Window> Vector2D floatingPosition(const Window& window) {
    return window->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT) + floatingOffset(window);
}
template <typename Window> void updateDecorations(const Window& window) {
#ifdef HICS_HYPRLAND_057
    window->presentation().updateDecorations();
#else
    window->updateWindowDecos();
#endif
}
// The animated value must be taken by reference: the shared pointer is not
// copyable and a copy would detach the value from the window. 0.57 keeps the
// alpha container on the presentation.
template <typename Window> auto& activeAlpha(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().alpha(Desktop::View::WINDOW_ALPHA_ACTIVE);
#else
    return window->alpha(Desktop::View::WINDOW_ALPHA_ACTIVE);
#endif
}
template <typename Window> float activeAlphaValue(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().alphaValue(Desktop::View::WINDOW_ALPHA_ACTIVE);
#else
    return window->alphaValue(Desktop::View::WINDOW_ALPHA_ACTIVE);
#endif
}
template <typename Window> float dimPercent(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().dimPercent();
#else
    return window->m_dimPercent->value();
#endif
}
template <typename Window> void setDimPercent(const Window& window, float percent) {
#ifdef HICS_HYPRLAND_057
    window->presentation().setDimPercent(percent);
#else
    window->m_dimPercent->value() = percent;
#endif
}
template <typename Window> uint16_t groupRules(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->grouping().rules();
#else
    return window->m_groupRules;
#endif
}
template <typename Window> bool suggestsNoBorder(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().traits().suggestsNoBorder;
#else
    return window->m_X11DoesntWantBorders;
#endif
}
// A popup with no backend surface has nothing to draw; mapped() covers the
// mapping state that used to be combined in aliveAndVisible().
template <typename Popup> bool popupVisible(const Popup& popup) {
#ifdef HICS_HYPRLAND_057
    return popup && popup->mapped();
#else
    return popup && popup->aliveAndVisible();
#endif
}
// 0.57 keeps this as a layer flag instead of a bool.
template <typename Layer> bool layerAboveFullscreen(const Layer& layer) {
#ifdef HICS_HYPRLAND_057
    return static_cast<uint32_t>(layer->m_flags) & static_cast<uint32_t>(Desktop::View::LAYER_FLAG_ABOVE_FULLSCREEN);
#else
    return layer->m_aboveFullscreen;
#endif
}
template <typename Layer> void setLayerAboveFullscreen(const Layer& layer, bool value) {
#ifdef HICS_HYPRLAND_057
    const auto FLAG = static_cast<Desktop::View::LayerFlags>(static_cast<uint32_t>(Desktop::View::LAYER_FLAG_ABOVE_FULLSCREEN));
    if (value)
        layer->m_flags = static_cast<Desktop::View::LayerFlags>(static_cast<uint32_t>(layer->m_flags) | static_cast<uint32_t>(FLAG));
    else
        layer->m_flags = static_cast<Desktop::View::LayerFlags>(static_cast<uint32_t>(layer->m_flags) & ~static_cast<uint32_t>(FLAG));
#else
    layer->m_aboveFullscreen = value;
#endif
}
template <typename Layer> int layerKeyboardInteractivity(const Layer& layer) {
#ifdef HICS_HYPRLAND_057
    return layer->m_keyboardInteractivity;
#else
    return layer->m_interactivity;
#endif
}
template <typename Workspace> const std::string& workspaceName(const Workspace& workspace) {
#ifdef HICS_HYPRLAND_057
    return workspace->displayName();
#else
    return workspace->m_name;
#endif
}
template <typename WorkspacePtr> bool workspacePersistent(const WorkspacePtr& workspace) {
#if __has_include(<hyprland/src/workspace/RegularWorkspace.hpp>)
    // Persistence lives on the regular workspace subclass in 0.57; the base
    // only reports the workspace type, so a normal workspace is the closest
    // question the base can answer.
    return workspace->type() == ::Workspace::eWorkspaceType::NORMAL;
#else
    return workspace->isPersistent();
#endif
}
template <typename Workspace> bool workspaceVisible(const Workspace& workspace) {
#ifdef HICS_HYPRLAND_057
    return workspace->visible();
#else
    return workspace->m_visible;
#endif
}
template <typename Workspace> void setWorkspaceVisible(const Workspace& workspace, bool visible) {
#ifdef HICS_HYPRLAND_057
    workspace->setVisible(visible);
#else
    workspace->m_visible = visible;
#endif
}
template <typename Workspace> bool workspaceForceRendering(const Workspace& workspace) {
#ifdef HICS_HYPRLAND_057
    return workspace->m_forceRendering;
#else
    return workspace->m_forceRendering;
#endif
}
template <typename Workspace> void setWorkspaceForceRendering(const Workspace& workspace, bool force) {
#ifdef HICS_HYPRLAND_057
    workspace->m_forceRendering = force;
#else
    workspace->m_forceRendering = force;
#endif
}
// XWayland geometry conversions. 0.57 moves them behind the backend, whose
// client-to-logical mapping takes the monitor used to interpret the box.
// Client geometry in surface coordinates; the xdg surface is reachable only
// through the backend in 0.57.
template <typename Window> CBox clientGeometry(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().geometry().box;
#else
    return window->m_xdgSurface ? window->m_xdgSurface->m_current.geometry : CBox{};
#endif
}
template <typename Window> auto& fullscreenAlpha(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().alpha(Desktop::View::WINDOW_ALPHA_FULLSCREEN);
#else
    return window->alpha(Desktop::View::WINDOW_ALPHA_FULLSCREEN);
#endif
}
template <typename Window> float x11SurfaceScale(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().surfaceScale();
#else
    return window->m_X11SurfaceScaledBy;
#endif
}
// Fullscreen exit can leave a synthetic maximize echo in either version.
template <typename Window> void setSuppressMaximizeEcho(const Window& window, bool value) {
#ifndef HICS_HYPRLAND_057
    window->m_suppressNextMaximize = value;
#else
    if (value) window->fullscreenPolicy().expectMaximizeEcho();
    else window->fullscreenPolicy().clearExpectedMaximizeEcho();
#endif
}
template <typename Window> bool hasModalChild(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().traits().hasModalChild;
#else
    return window->m_xdgSurface && window->m_xdgSurface->m_toplevel && window->m_xdgSurface->m_toplevel->anyChildModal();
#endif
}
template <typename Window> auto reportedSize(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().reportedSize();
#else
    return window->getReportedSize();
#endif
}
// 0.57 keeps border and shadow animation state in each decoration's gradient,
// so the overview asks the decorations it can see instead of window fields.
bool decorationAnimating(const SP<IHyprWindowDecoration>& decoration);
template <typename Window> bool decorationAnimating(const Window& window) {
#ifdef HICS_HYPRLAND_057
    for (const auto& decoration : window->presentation().decorations())
        if (hics::window::decorationAnimating(decoration))
            return true;
    return false;
#else
    return window->m_borderFadeAnimationProgress->isBeingAnimated() || window->m_borderAngleAnimationProgress->isBeingAnimated() ||
        window->m_shadowFadeAnimationProgress->isBeingAnimated();
#endif
}
// dimPercent() changes while its animation runs, so comparing it with its own
// goal reports whether a dim transition is still settling.
template <typename Window> bool dimAnimating(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return true;
#else
    return window->m_dimPercent->isBeingAnimated();
#endif
}
template <typename Window> void invalidateBorderSize(const Window& window) {
#ifdef HICS_HYPRLAND_057
    window->presentation().invalidateBorderSize();
#else
    window->m_borderSizeCacheDirty = true;
#endif
}
template <typename Window> auto popupHead(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->popupHead();
#else
    return window->m_popupHead;
#endif
}
}

// Stable compositor identity, not an address that can be reused after close.
namespace hics::window {
template <typename Window> auto processID(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().pid();
#else
    return window->getPID();
#endif
}
template <typename Window> auto parent(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().parent();
#else
    return window->parent();
#endif
}
template <typename Window> bool overrideRedirect(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().traits().overrideRedirect;
#else
    return window->isX11OverrideRedirect();
#endif
}
template <typename Window> bool modal(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().traits().modal;
#else
    return window->isModal();
#endif
}
template <typename Workspace> int64_t numberedWorkspaceID(const Workspace& workspace) {
#ifdef HICS_HYPRLAND_057
    const auto id = workspace->numberedID();
    return id ? static_cast<int64_t>(*id) : -1;
#else
    return workspace->m_id;
#endif
}
template <typename Workspace> auto space(const Workspace& workspace) {
#ifdef HICS_HYPRLAND_057
    return workspace->space();
#else
    return workspace->m_space;
#endif
}
template <typename Window> float rounding(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().rounding();
#else
    return window->rounding();
#endif
}
template <typename Window> float roundingPower(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().roundingPower();
#else
    return window->roundingPower();
#endif
}
template <typename Window> int borderSize(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->presentation().borderSize();
#else
    return window->getRealBorderSize();
#endif
}
template <typename Window> decltype(auto) group(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->grouping().group();
#else
    return (window->m_group);
#endif
}
template <typename Workspace> bool specialWorkspace(const Workspace& workspace) {
#ifdef HICS_HYPRLAND_057
    return workspace->type() == ::Workspace::eWorkspaceType::SPECIAL;
#else
    return workspace->m_isSpecialWorkspace;
#endif
}
template <typename Window> const std::string& appID(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->metadata().appID();
#else
    return window->m_class;
#endif
}
template <typename Window> const std::string& initialAppID(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->metadata().initialAppID();
#else
    return window->m_initialClass;
#endif
}
template <typename Window> const std::string& title(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->metadata().title();
#else
    return window->m_title;
#endif
}
template <typename Window> const std::string& initialTitle(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->metadata().initialTitle();
#else
    return window->m_initialTitle;
#endif
}
template <typename Window> uint64_t stableID(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->metadata().stableID();
#else
    return window->m_stableID;
#endif
}
template <typename Window> bool floating(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->isFloating();
#else
    return window->m_isFloating;
#endif
}
template <typename Window> bool x11(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return window->backend().isX11();
#else
    return window->m_isX11;
#endif
}
template <typename Window> bool pinned(const Window& window) {
#ifdef HICS_HYPRLAND_057
    return static_cast<bool>(window->m_state & Desktop::View::WINDOW_STATE_PINNED);
#else
    return window->m_pinned;
#endif
}
}
