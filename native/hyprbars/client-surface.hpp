// Hyprland 0.56 leaves xdg window-geometry cropping disabled. Respect a
// client's shadow margins and scale the complete image during geometry tweens.
#pragma once
#include "../../native/render-state.hpp"
#include "../window-compat.hpp"

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/plugins/HookSystem.hpp>
#include <hyprland/src/render/ElementRenderer.hpp>
#include <hyprland/src/render/Renderer.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/Context.hpp>
#include <hyprland/src/desktop/view/window/WindowBackend.hpp>
#include <hyprland/src/desktop/view/surfaceTree/PopupOwner.hpp>
#endif
#include <hyprland/src/render/pass/SurfacePassElement.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/window/Window.hpp>
#else
#include <hyprland/src/desktop/view/Window.hpp>
#endif
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/desktop/view/Popup.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/xwayland/XSurface.hpp>
#include <hyprland/src/xwayland/XWayland.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/supplementary/DragController.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include "globals.hpp"
#include "titlebar-actions.hpp"
#include <algorithm>
#include <array>
#include <memory>
#include <stdexcept>
#include <unordered_map>

static CFunctionHook* clientSurfaceUVHook = nullptr;
static CFunctionHook* clientSurfacePassHook = nullptr;
static CFunctionHook* clientSurfaceInputHook = nullptr;
static CFunctionHook* clientPointerMotionHook = nullptr;
static CFunctionHook* clientStateHook = nullptr;
static CFunctionHook* clientTextureBoxHook = nullptr;
static CFunctionHook* clientMinSizeHook = nullptr;
static CFunctionHook* clientMaxSizeHook = nullptr;
#ifndef NO_XWAYLAND
static CFunctionHook* clientX11MoveHook = nullptr;
static PHLWINDOWREF clientX11Drag;

// Hyprland 0.56.2 advertises _NET_WM_MOVERESIZE but its XWM ignores it.
// Honour the client's actual move/resize grips, never guess a titlebar region.
// EWMH 4.3: https://specifications.freedesktop.org/wm/latest/ar01s04.html
using X11MessageFunction = void (*)(CXWM*, xcb_client_message_event_t*);
static void clientX11Message(CXWM* wm, xcb_client_message_event_t* event) {
    const auto atom = HYPRATOMS.find("_NET_WM_MOVERESIZE");
    if (atom == HYPRATOMS.end() || event->type != atom->second)
        return reinterpret_cast<X11MessageFunction>(clientX11MoveHook->m_original)(wm, event);
    if (event->format != 32 || !g_pGlobalState || g_pSessionLockManager->isSessionLocked() || g_pInputManager->isConstrained()) return;
    const auto drag = g_layoutManager->dragController().get();
    const auto direction = event->data.data32[2];
    if (direction == 11) {
        const auto own = clientX11Drag.lock();
#ifdef HICS_HYPRLAND_057
        if (own && hics::window::x11(own) && own->backend().clientID().id == event->window &&
#else
        if (own && own->m_xwaylandSurface && own->m_xwaylandSurface->m_xID == event->window &&
#endif
            drag->target() && drag->target()->window() == own) {
            g_layoutManager->endDragTarget();
            clientX11Drag.reset();
        }
        return;
    }
    // Reject late requests after button release, unsupported keyboard requests,
    // and attempts to move another window or override an existing grab.
    if (direction > 8 || drag->target() || !g_pInputManager->hasHeldButtons()) return;
    const auto window = Desktop::focusState()->window();
    if (!window || !Desktop::View::validMapped(window) || window->isHidden() || !hics::window::x11(window) ||
#ifdef HICS_HYPRLAND_057
        window->backend().traits().overrideRedirect || window->backend().clientID().id != event->window ||
#else
        !window->m_xwaylandSurface || window->m_xwaylandSurface->m_overrideRedirect ||
        window->m_xwaylandSurface->m_xID != event->window ||
#endif
        (!hics::window::floating(window) && !g_pGlobalState->config.enabled->value()) ||
        Fullscreen::controller()->getFullscreenModes(window).internal == Fullscreen::FSMODE_FULLSCREEN) return;
    const auto underPointer = Desktop::viewState()->hitTest().windowAt(g_pInputManager->getMouseCoordsInternal(),
        Desktop::View::ALLOW_FLOATING | Desktop::View::INPUT_EXTENTS | Desktop::View::RESERVED_EXTENTS);
    if (underPointer != window) return;
    static constexpr std::array<Layout::eRectCorner, 8> edges = {
        Layout::CORNER_TOPLEFT, Layout::CORNER_TOP, Layout::CORNER_TOPRIGHT, Layout::CORNER_RIGHT,
        Layout::CORNER_BOTTOMRIGHT, Layout::CORNER_BOTTOM, Layout::CORNER_BOTTOMLEFT, Layout::CORNER_LEFT};
    clientX11Drag = window;
    g_layoutManager->beginDragTarget(window->layoutTarget(), direction == 8 ? MBIND_MOVE : MBIND_RESIZE,
        direction == 8 ? std::nullopt : std::optional{edges[direction]}, true);
}
#endif

// xdg_toplevel size limits already use window-geometry coordinates. Adding
// geometry.pos() (the client's shadow offset) makes fixed-size Qt windows
// grow on every configure/commit round trip in Hyprland 0.56.2.
static Vector2D clientMinSize(CXDGToplevelResource* toplevel) {
    return toplevel->m_current.minSize;
}

static Vector2D clientMaxSize(CXDGToplevelResource* toplevel) {
    return toplevel->m_current.maxSize;
}

static CBox clientGeometry(PHLWINDOW window, SP<CWLSurfaceResource> surface) {
#ifdef HICS_HYPRLAND_057
    const auto geometry = window->backend().geometry().box;
#else
    const auto geometry = window->m_xdgSurface->m_current.geometry;
#endif
    // xdg_surface.set_window_geometry is optional. Its default is the whole
    // surface; an unset rectangle must not disable fitting a delayed buffer.
    return geometry.w > 0 && geometry.h > 0 ? geometry : CBox{{}, surface->m_current.size};
}

using PointerMotionFunction = void (*)(CSeatManager*, uint32_t, const Vector2D&);
static void clientPointerMotion(CSeatManager* seat, uint32_t time, const Vector2D& local) {
    const auto original = reinterpret_cast<PointerMotionFunction>(clientPointerMotionHook->m_original);
    // Reconstructing from the physical cursor loses the canvas camera/zoom.
    // Keep the surface coordinates supplied by its direct-input forwarding.
    if (g_canvasOwnsPointer)
        return original(seat, time, local);
    const auto surface = seat->m_state.pointerFocus.lock();
    const auto wlSurface = Desktop::View::CWLSurface::fromResource(surface);
    const auto window = wlSurface ? Desktop::View::CWindow::fromView(wlSurface->view()) : nullptr;
    if (!window || !Desktop::View::validMapped(window) || hics::window::x11(window) ||
#ifndef HICS_HYPRLAND_057
        !window->m_xdgSurface ||
#endif
        surface != window->resource() || !g_pGlobalState || g_pInputManager->isConstrained())
        return original(seat, time, local);
    const auto geometry = clientGeometry(window, surface);
    const auto target = window->size(Desktop::View::IGeometric::GEOMETRIC_GOAL);
    const bool fitted = !hics::window::floating(window) && !g_pGlobalState->config.enabled->value() &&
        target.x > 0 && target.y > 0 && geometry.size() != target;
    if (geometry.w <= 0 || geometry.h <= 0 || geometry.x < 0 || geometry.y < 0 ||
        (geometry.pos() == Vector2D{} && !fitted))
        return original(seat, time, local);
    // During a button grab Hyprland bypasses windowSurfaceAt() and subtracts
    // the cropped window box. Keep motion in the same surface coordinates as
    // pointer enter, so even a slight movement cannot cancel a GTK button.
    auto relative = g_pInputManager->getMouseCoordsInternal() - window->position(Desktop::View::IGeometric::GEOMETRIC_GOAL);
    if (fitted) relative = relative * (geometry.size() / target);
    original(seat, time, relative + geometry.pos());
}

using TextureBoxFunction = CBox (*)(CSurfacePassElement*);
static CBox clientTextureBox(CSurfacePassElement* element) {
    const auto original = reinterpret_cast<TextureBoxFunction>(clientTextureBoxHook->m_original)(element);
    const auto& data = element->m_data;
    const auto window = data.pWindow;
    if (!data.mainSurface || !window || hics::window::x11(window) ||
#ifndef HICS_HYPRLAND_057
        !window->m_xdgSurface ||
#endif
        hics::window::floating(window) || g_pGlobalState->config.enabled->value() || data.w <= 0 || data.h <= 0)
        return original;
    // A client may still display its smaller stacking buffer after the final
    // tile configure. Hyprland otherwise shrinks its texture box independently
    // of the window border, leaving desktop gaps at the bottom and right.
    return {data.pos + data.localPos - data.pMonitor->m_position, {data.w, data.h}};
}

#ifdef HICS_HYPRLAND_057
// In optimized 0.57 builds onUpdateState is inlined into the backend signal
// listener. Subscribe to that public signal rather than hooking a function
// which client requests can bypass.
struct ClientStateSubscription {
    PHLWINDOWREF window;
    CHyprSignalListener state;
    bool processing = false;
};
static std::unordered_map<Desktop::View::CWindow*, std::shared_ptr<ClientStateSubscription>> clientStateSubscriptions;
static CHyprSignalListener clientStateOpen, clientStateClose;
static void observeClientState(PHLWINDOW window) {
    if (!window) return;
    auto* key = window.get();
    if (const auto it = clientStateSubscriptions.find(key); it != clientStateSubscriptions.end()) {
        if (it->second->window.lock() == window) return;
        clientStateSubscriptions.erase(it);
    }
    auto entry = std::make_shared<ClientStateSubscription>();
    entry->window = window;
    const std::weak_ptr<ClientStateSubscription> weak = entry;
    entry->state = window->backend().m_events.stateRequest.listen([weak](const Desktop::View::SBackendStateRequest& request) {
        const auto subscription = weak.lock();
        if (!subscription) return;
        const auto window = subscription->window.lock();
        if (subscription->processing || !window || !Desktop::View::validMapped(window) || !g_pGlobalState ||
            !g_pGlobalState->config.enabled->value()) return;
        subscription->processing = true;
        auto guard = Hyprutils::Utils::CScopeGuard([subscription] { subscription->processing = false; });
        if (request.maximized.has_value()) {
            auto maximized = request.maximized;
            if (!hics::window::x11(window)) {
                if (const auto surface = window->resource()) {
                    struct Request { PHLWINDOW window; std::optional<bool> value; } raw{window, std::nullopt};
                    wl_client_for_each_resource(surface->client(), [](wl_resource* resource, void* data) {
                        auto* raw = static_cast<Request*>(data);
                        if (std::string_view(wl_resource_get_class(resource)) != "xdg_toplevel") return WL_ITERATOR_CONTINUE;
                        const auto top = CXDGToplevelResource::fromResource(resource);
                        if (!top || top->m_window.lock() != raw->window) return WL_ITERATOR_CONTINUE;
                        raw->value = top->m_state.requestsMaximize;
                        return WL_ITERATOR_STOP;
                    }, &raw);
                    if (raw.value.has_value()) maximized = raw.value;
                }
            }
            runDecorationAction(window, *maximized ? "maximize-set" : "maximize-unset");
        }
        if (request.minimized.value_or(false) && Desktop::View::validMapped(window))
            runDecorationAction(window, "minimize");
    });
    clientStateSubscriptions.emplace(key, std::move(entry));
}
#else
using ClientStateFunction = void (*)(Desktop::View::CWindow*);
static void tiledClientState(Desktop::View::CWindow* window) {
    bool rejected = false;
    const PHLWINDOWREF weak = window ? window->m_self : PHLWINDOWREF{};
    // Route both xdg-shell and EWMH requests through the same stacking
    // controller, including clients whose shell decoration is hidden.
    if (window && g_pGlobalState && g_pGlobalState->config.enabled->value() && Desktop::View::validMapped(weak)) {
        const auto consume = [&](auto& state) {
            if (state.requestsMaximize.has_value() && runDecorationAction(window->m_self.lock(),
                    *state.requestsMaximize ? "maximize-set" : "maximize-unset"))
                state.requestsMaximize.reset();
            if (state.requestsMinimize.value_or(false) && runDecorationAction(window->m_self.lock(), "minimize"))
                state.requestsMinimize.reset();
        };
        if (window->m_xdgSurface && window->m_xdgSurface->m_toplevel)
            consume(window->m_xdgSurface->m_toplevel->m_state);
        else if (window->m_xwaylandSurface) consume(window->m_xwaylandSurface->m_state);
    }
    if (window && !hics::window::floating(window) && !g_pGlobalState->config.enabled->value()) {
        // CSD requests belong to stacking. This applies to undecorated clients
        // too: they never get a Hyprbar that could suppress native maximize.
        const auto reject = [&](auto& state) {
            rejected = state.requestsMaximize.has_value() || state.requestsMinimize.has_value();
            state.requestsMaximize.reset();
            state.requestsMinimize.reset();
        };
        if (window->m_xdgSurface && window->m_xdgSurface->m_toplevel)
            reject(window->m_xdgSurface->m_toplevel->m_state);
        else if (window->m_xwaylandSurface) reject(window->m_xwaylandSurface->m_state);
    }
    reinterpret_cast<ClientStateFunction>(clientStateHook->m_original)(window);
    // Acknowledge the existing tile instead of leaving a client waiting for a
    // geometry change. Video fullscreen and the close protocol are untouched.
    if (auto mapped = weak.lock(); rejected && Desktop::View::validMapped(mapped)) mapped->sendWindowSize(true);
}
#endif

using SurfaceInputFunction = SP<CWLSurfaceResource> (*)(const Desktop::CViewHitTester*,
    const Vector2D&, PHLWINDOW, Vector2D&);
static SP<CWLSurfaceResource> clientSurfaceInput(const Desktop::CViewHitTester* tester,
    const Vector2D& point, PHLWINDOW window, Vector2D& local) {
    const auto original = reinterpret_cast<SurfaceInputFunction>(clientSurfaceInputHook->m_original);
    if (!window || !Desktop::View::validMapped(window) || hics::window::x11(window) ||
#ifdef HICS_HYPRLAND_057
        window->hasPopupAt(point))
#else
        !window->m_xdgSurface ||
        (window->m_popupHead && window->m_popupHead->at(point)))
#endif
        return original(tester, point, window, local);
    const auto surface = window->wlSurface()->resource();
    if (!surface) return original(tester, point, window, local);
    const auto geometry = clientGeometry(window, surface);
    const auto target = window->size(Desktop::View::IGeometric::GEOMETRIC_GOAL);
    const bool fitted = !hics::window::floating(window) && !g_pGlobalState->config.enabled->value() &&
        target.x > 0 && target.y > 0 && geometry.size() != target;
    if (geometry.w <= 0 || geometry.h <= 0 || geometry.x < 0 || geometry.y < 0 ||
        (geometry.pos() == Vector2D{} && !fitted))
        return original(tester, point, window, local);
    // Translate window coordinates back into the uncropped Wayland surface
    // tree before selecting the recipient and computing pointer coordinates.
    auto relative = point - window->position(Desktop::View::IGeometric::GEOMETRIC_GOAL);
    if (fitted) relative = relative * (geometry.size() / target);
    const auto [recipient, coordinates] = surface->at(relative + geometry.pos(), true);
    if (recipient) local = coordinates;
    return recipient;
}

using SurfacePassFunction = void (*)(CSurfacePassElement*, const CSurfacePassElement::SRenderData&);
static void clientSurfacePass(CSurfacePassElement* element, const CSurfacePassElement::SRenderData& original) {
    auto data = original;
    const auto window = data.pWindow;
    if (window && !hics::window::x11(window) &&
#ifndef HICS_HYPRLAND_057
        window->m_xdgSurface &&
#endif
        !data.mainSurface && !data.popup && data.squishOversized) {
        // Subsurface positions include the parent's CSD shadow margins.
        // The main image's UVs already remove those margins; make the entire
        // render pass use the same window origin, including occlusion/clips.
#ifdef HICS_HYPRLAND_057
        const auto geometry = window->backend().geometry().box;
#else
        const auto geometry = window->m_xdgSurface->m_current.geometry;
#endif
        if (geometry.w > 0 && geometry.h > 0 && geometry.x >= 0 && geometry.y >= 0) {
            data.localPos -= geometry.pos();
            if (window->sizeAnimation()->isBeingAnimated()) {
#ifdef HICS_HYPRLAND_057
                const auto reported = window->backend().reportedSize();
#else
                const auto reported = window->getReportedSize();
#endif
                if (reported.x > 0 && reported.y > 0)
                    data.localPos = data.localPos * (Vector2D{data.w, data.h} / reported);
            }
        }
    }
    reinterpret_cast<SurfacePassFunction>(clientSurfacePassHook->m_original)(element, data);
}
#ifdef HICS_HYPRLAND_057
using SurfaceUVFunction = void (*)(Render::IElementRenderer*, Render::CRenderContext&, PHLWINDOW, SP<CWLSurfaceResource>,
    PHLMONITOR, bool, const Vector2D&, const Vector2D&, bool);
static void clientSurfaceUV(Render::IElementRenderer* renderer, Render::CRenderContext& ctx, PHLWINDOW window,
    SP<CWLSurfaceResource> surface, PHLMONITOR monitor, bool main,
    const Vector2D& projected, const Vector2D& logical, bool misaligned) {
    reinterpret_cast<SurfaceUVFunction>(clientSurfaceUVHook->m_original)(
        renderer, ctx, window, surface, monitor, main, projected, logical, misaligned);
#else
using SurfaceUVFunction = void (*)(Render::IElementRenderer*, PHLWINDOW, SP<CWLSurfaceResource>,
    PHLMONITOR, bool, const Vector2D&, const Vector2D&, bool);

static void clientSurfaceUV(Render::IElementRenderer* renderer, PHLWINDOW window,
    SP<CWLSurfaceResource> surface, PHLMONITOR monitor, bool main,
    const Vector2D& projected, const Vector2D& logical, bool misaligned) {
    reinterpret_cast<SurfaceUVFunction>(clientSurfaceUVHook->m_original)(
        renderer, window, surface, monitor, main, projected, logical, misaligned);
#endif
    if (!main || !window || hics::window::x11(window) ||
#ifndef HICS_HYPRLAND_057
        !window->m_xdgSurface ||
#endif
        !surface || surface != window->wlSurface()->resource()) return;

    const auto size = surface->m_current.size;
    const auto buffer = surface->m_current.bufferSize;
    const auto geometry = clientGeometry(window, surface);
    if (size.x <= 0 || size.y <= 0 || buffer.x <= 0 || buffer.y <= 0 ||
        geometry.w <= 0 || geometry.h <= 0 || geometry.x < 0 || geometry.y < 0) return;
    const bool margins = geometry.pos() != Vector2D{} || geometry.size() != size;
    const bool fitted = !hics::window::floating(window) && !g_pGlobalState->config.enabled->value() && geometry.size() != logical;
    if (!margins && !fitted && !window->sizeAnimation()->isBeingAnimated()) return;

    // Geometry is in logical surface coordinates, after any viewporter crop
    // and destination scale. Compose it with the source viewport's buffer UVs.
    const auto cropped = geometry.intersection(CBox{{}, size});
    if (cropped.empty()) return;
    Vector2D sourceTL{}, sourceBR{1.0, 1.0};
    if (surface->m_current.viewport.hasSource) {
#ifdef HICS_HYPRLAND_057
        // Match Hyprland's viewporter scale and buffer-transform handling.
        auto source = surface->m_current.viewport.source;
        const auto transformed = surface->m_current.transform % 2 == 1 ? Vector2D{buffer.y, buffer.x} : buffer;
        source.scale(surface->m_current.scale);
        source.transform(Math::wlTransformToHyprutils(Math::invertTransform(surface->m_current.transform)), transformed.x, transformed.y);
#else
        const auto source = surface->m_current.viewport.source;
#endif
        sourceTL = source.pos() / buffer;
        sourceBR = (source.pos() + source.size()) / buffer;
    }
    const auto span = sourceBR - sourceTL;
#ifdef HICS_HYPRLAND_057
    auto& data = ctx.m_data;
#else
    auto& data = hics::render::data();
#endif
    data.primarySurfaceUVTopLeft = sourceTL + span * (cropped.pos() / size);
    data.primarySurfaceUVBottomRight = sourceTL + span * ((cropped.pos() + cropped.size()) / size);
}

static void removeClientSurfacePolicy(HANDLE handle) {
#ifdef HICS_HYPRLAND_057
    clientStateOpen.reset();
    clientStateClose.reset();
    clientStateSubscriptions.clear();
#endif
#ifndef NO_XWAYLAND
    clientX11Drag.reset();
    if (clientX11MoveHook) HyprlandAPI::removeFunctionHook(handle, clientX11MoveHook);
    clientX11MoveHook = nullptr;
#endif
    if (clientPointerMotionHook) HyprlandAPI::removeFunctionHook(handle, clientPointerMotionHook);
    clientPointerMotionHook = nullptr;
    if (clientMaxSizeHook) HyprlandAPI::removeFunctionHook(handle, clientMaxSizeHook);
    clientMaxSizeHook = nullptr;
    if (clientMinSizeHook) HyprlandAPI::removeFunctionHook(handle, clientMinSizeHook);
    clientMinSizeHook = nullptr;
    if (clientTextureBoxHook) HyprlandAPI::removeFunctionHook(handle, clientTextureBoxHook);
    clientTextureBoxHook = nullptr;
    if (clientStateHook) HyprlandAPI::removeFunctionHook(handle, clientStateHook);
    clientStateHook = nullptr;
    if (clientSurfaceInputHook) HyprlandAPI::removeFunctionHook(handle, clientSurfaceInputHook);
    clientSurfaceInputHook = nullptr;
    if (clientSurfacePassHook) HyprlandAPI::removeFunctionHook(handle, clientSurfacePassHook);
    clientSurfacePassHook = nullptr;
    if (clientSurfaceUVHook) HyprlandAPI::removeFunctionHook(handle, clientSurfaceUVHook);
    clientSurfaceUVHook = nullptr;
}

static void installClientSurfacePolicy(HANDLE handle) {
    const auto install = [&](const char* name, const char* prefix, void* replacement) {
        const auto matches = HyprlandAPI::findFunctionsByName(handle, name);
        const auto found = std::ranges::find_if(matches, [&](const auto& match) {
            return match.demangled.starts_with(prefix);
        });
        if (found == matches.end()) throw std::runtime_error(std::string("[hyprstack] Missing pinned ") + name);
        auto hook = HyprlandAPI::createFunctionHook(handle, found->address, replacement);
        if (!hook || !hook->hook()) {
            if (hook) HyprlandAPI::removeFunctionHook(handle, hook);
            throw std::runtime_error(std::string("[hyprstack] Cannot hook ") + name);
        }
        return hook;
    };
    try {
#ifndef NO_XWAYLAND
        clientX11MoveHook = install("handleClientMessage", "CXWM::handleClientMessage(", reinterpret_cast<void*>(&clientX11Message));
#endif
        clientMinSizeHook = install("layoutMinSize", "CXDGToplevelResource::layoutMinSize(", reinterpret_cast<void*>(&clientMinSize));
        clientMaxSizeHook = install("layoutMaxSize", "CXDGToplevelResource::layoutMaxSize(", reinterpret_cast<void*>(&clientMaxSize));
        clientTextureBoxHook = install("getTexBox", "CSurfacePassElement::getTexBox(", reinterpret_cast<void*>(&clientTextureBox));
#ifdef HICS_HYPRLAND_057
        clientStateOpen = Event::bus()->m_events.window.open.listen([](PHLWINDOW window) { observeClientState(window); });
        clientStateClose = Event::bus()->m_events.window.close.listen([](PHLWINDOW window) { if (window) clientStateSubscriptions.erase(window.get()); });
        for (const auto& window : Desktop::windowState()->windows()) observeClientState(window);
#else
        clientStateHook = install("onUpdateState", "Desktop::View::CWindow::onUpdateState(", reinterpret_cast<void*>(&tiledClientState));
#endif
        clientSurfaceUVHook = install("calculateUVForSurface", "Render::IElementRenderer::calculateUVForSurface(",
            reinterpret_cast<void*>(&clientSurfaceUV));
        clientSurfacePassHook = install("CSurfacePassElement", "CSurfacePassElement::CSurfacePassElement(CSurfacePassElement::SRenderData const&)",
            reinterpret_cast<void*>(&clientSurfacePass));
        clientSurfaceInputHook = install("windowSurfaceAt", "Desktop::CViewHitTester::windowSurfaceAt(",
            reinterpret_cast<void*>(&clientSurfaceInput));
        clientPointerMotionHook = install("sendPointerMotion", "CSeatManager::sendPointerMotion(",
            reinterpret_cast<void*>(&clientPointerMotion));
    } catch (...) {
        removeClientSurfacePolicy(handle);
        throw;
    }
}
