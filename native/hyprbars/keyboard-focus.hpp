// Keep the Wayland seat, desktop focus and XWM activation in agreement.
#pragma once
#include "../window-compat.hpp"
#include <unistd.h>
#include <deque>
#include <chrono>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/protocols/core/Seat.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/devices/IKeyboard.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/workspace/HLWorkspace.hpp>
#else
#include <hyprland/src/desktop/Workspace.hpp>
#endif
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/xwayland/XWayland.hpp>

namespace HicsKeyboardFocus {
// Keep only changes of routing state, never key codes, client identifiers
// or text. The ring is read on demand and dies with this plugin.
struct Route {
    const char* backend;
    const char* owner;
    const char* resource;
    bool desktopMatches;
    bool grabbed;
    std::string_view layer;
    int mode;
    unsigned transition;
    bool operator==(const Route&) const = default;
};
using Clock = std::chrono::steady_clock;
inline std::deque<std::pair<Clock::time_point, Route>> routes;
inline unsigned transition = 0;
inline PHLWINDOWREF lastObserved;
inline CHyprSignalListener layerCommit, pointerPress, touchFocus;
inline WP<CWLSurfaceResource> desktopIntent;
#ifdef HICS_HYPRLAND_057
inline void rememberDesktopInput(const SP<CWLSurfaceResource>& surface) {
    desktopIntent.reset();
    const auto view = surface ? Desktop::View::CWLSurface::fromResource(surface) : nullptr;
    const auto layer = view ? Desktop::View::CLayerSurface::fromView(view->view()) : nullptr;
    if (layer && layer->m_namespace == "hyprstack-background") desktopIntent = surface;
}
#endif
inline void observeRoute() {
    if (!g_pSeatManager || g_pSessionLockManager->isSessionLocked()) return;
    const auto window = Desktop::focusState()->window();
    const auto target = Desktop::View::validMapped(window) ? window->resource() : nullptr;
    const auto current = g_pSeatManager->m_state.keyboardFocus.lock();
    const auto seat = g_pSeatManager->m_state.keyboardFocusResource.lock();
    const char* owner = !current ? "empty" : current == target ? "target" : "other";
    if (lastObserved.lock() != window) {
        lastObserved = window;
        ++transition;
    }
    std::string_view name = "-";
    int mode = -1;
    if (current && current != target) {
        const auto view = Desktop::View::CWLSurface::fromResource(current);
        const auto layer = view ? Desktop::View::CLayerSurface::fromView(view->view()) : nullptr;
        if (layer) {
            owner = "layer";
            name = "other";
#ifdef HICS_HYPRLAND_057
            mode = layer->m_keyboardInteractivity;
            for (const auto* known : {"hyprstack-background", "hyprstack-drawers", "hyprstack-area-picker",
                                      "hyprstack-shortcut-help", "hics-keyboard-test"})
                if (layer->m_namespace == known) name = known;
#endif
        }
    }
    const Route route{!target ? "none" : hics::window::x11(window) ? "x11" : "wayland",
        owner, !seat ? "absent" : current && seat->client() == current->client() ? "ok" : "mismatch",
        target && target == Desktop::focusState()->surface(), bool(g_pSeatManager->m_seatGrab), name, mode, transition};
    if (!routes.empty() && routes.back().second == route) return;
    if (routes.size() >= 48) routes.pop_front();
    routes.emplace_back(Clock::now(), route);
}
inline std::string routeReport() {
    observeRoute();
    std::string report;
    const auto now = Clock::now();
    for (const auto& [time, route] : routes)
        report += std::format("{}ms ago {} owner={} resource={} desktop={} grab={} layer={} mode={} switch={}\n",
            std::chrono::duration_cast<std::chrono::milliseconds>(now-time).count(),
            route.backend, route.owner, route.resource, route.desktopMatches, route.grabbed, route.layer, route.mode, route.transition);
    return report;
}
inline CHyprSignalListener seatChanged, workspaceChanged, key, windowChanged, windowOpened, windowClosed;
inline PHLWINDOWREF prompt;
inline bool refreshPending = false;
inline bool promptPending = false;
inline UP<SEventLoopDoLaterLock> pendingRepair;
inline void repairFocus(bool shellReady = false, bool settled = false, bool lostXInput = false);
inline void scheduleRepair(bool refresh = false) {
    refreshPending |= refresh;
    if (pendingRepair) return;
    pendingRepair = g_pEventLoopManager->doLaterLock([] {
        pendingRepair.reset();
        observeRoute();
        repairFocus(false, true);
        observeRoute();
        if (!pendingRepair) refreshPending = false;
    });
}
#ifndef NO_XWAYLAND
using Activate = void (*)(CXWM*, SP<CXWaylandSurface>, bool);
inline Activate activate = nullptr;
inline bool reconciling = false;
inline void syncXwm(bool refresh = false) {
    if (reconciling || !activate || !g_pSeatManager || !g_pXWayland || !g_pXWayland->m_wm || !g_pXWayland->m_server) return;
    const auto surface = g_pSeatManager->m_state.keyboardFocus.lock();
    const auto view = surface ? Desktop::View::CWLSurface::fromResource(surface) : nullptr;
    const auto window = view ? Desktop::View::CWindow::fromView(view->view()) : nullptr;
    reconciling = true;
    if (!surface || surface->client() != g_pXWayland->m_server->m_xwaylandClient) {
        // A layer is not a CWindow. The upstream XWM otherwise retains its
        // cached X11 target when the seat leaves for a shell popup, and can
        // suppress WM_TAKE_FOCUS when returning to that same application.
        activate(g_pXWayland->m_wm.get(), nullptr, false);
    } else if (window && Desktop::View::validMapped(window) && hics::window::x11(window) && !hics::window::overrideRedirect(window) &&
        window == Desktop::focusState()->window()) {
        // The X server may have reverted input to None although the seat and
        // CXWM still cache this window. Reissue the native activation protocol
        // only at a transition boundary, never on every keystroke.
        if (refresh) activate(g_pXWayland->m_wm.get(), nullptr, false);
#ifdef HICS_HYPRLAND_057
        window->backend().setActive(true);
#else
        activate(g_pXWayland->m_wm.get(), window->m_xwaylandSurface.lock(), true);
#endif
    }
    reconciling = false;

}
#endif
inline bool isPrompter(const PHLWINDOW& window) {
    if (!window || !Desktop::View::validMapped(window)) return false;
    const auto pid = hics::window::processID(window);
    if (pid <= 0) return false;
    // Do not grant priority on the basis of a client-controlled title/app ID.
    char path[128];
    const auto size = readlink(("/proc/" + std::to_string(pid) + "/exe").c_str(), path, sizeof(path));
    if (size <= 0 || static_cast<size_t>(size) == sizeof(path)) return false;
    const std::string_view exe(path, size);
    return exe == "/usr/lib/gcr-prompter" || exe == "/usr/libexec/gcr-prompter";
}

inline void repairFocus(bool shellReady, bool settled, bool lostXInput) {
    if (!g_pSeatManager || g_pSessionLockManager->isSessionLocked() || g_pSeatManager->m_seatGrab) return;
#ifdef HICS_HYPRLAND_057
    if (!g_pInputManager->m_exclusiveKeyboardLSes.empty()) return;
#else
    if (!g_pInputManager->m_exclusiveLSes.empty()) return;
#endif
    auto window = Desktop::focusState()->window();
    if ((settled && promptPending) || shellReady) {
        const auto dialog = prompt.lock();
        if (dialog && Desktop::View::validMapped(dialog) && !dialog->isHidden() && dialog->m_workspace &&
            hics::window::workspaceVisible(dialog->m_workspace) && dialog->resource()) {
            const auto focused = g_pSeatManager->m_state.keyboardFocus.lock();
            // Defer while another surface owns input (including a shell text field).
            if (focused && focused != dialog->resource() && (!window || focused != window->resource())) return;
            promptPending = false;
            if (window != dialog) {
                Desktop::focusState()->fullWindowFocus(dialog, Desktop::FOCUS_REASON_DISPATCH_FOCUSWINDOW);
                return;
            }
        }
    }
    // Only the first frame of a new shell may recover a cleared desktop
    // selection. A deliberate click on the desktop must stay unfocused.
    const bool recover = shellReady && !window && !g_pSeatManager->m_state.keyboardFocus.lock();
    if (recover) {
        const auto monitor = Desktop::focusState()->monitor();
        if (!monitor || monitor->m_activeSpecialWorkspace || !monitor->m_activeWorkspace) return;
        window = monitor->m_activeWorkspace->getLastFocusedWindow();
        if (!window || window->m_workspace != monitor->m_activeWorkspace) return;
    }
    if (!window || !Desktop::View::validMapped(window) || window->isHidden() || !window->m_workspace) return;
    if (!hics::window::workspaceVisible(window->m_workspace)) return;
    const auto target = window->resource();
    if (!target) return;
    if (recover) {
        Desktop::focusState()->fullWindowFocus(window, Desktop::FOCUS_REASON_DISPATCH_FOCUSWINDOW);
        return;
    }
    const auto current = g_pSeatManager->m_state.keyboardFocus.lock();
    if (current == target) {
#ifdef HICS_HYPRLAND_057
        // sendKeyboardKey and sendKeyboardMods filter by the seat resource,
        // independently of the focused surface. A retired wl_seat binding can
        // leave that weak reference empty. Rebind only the same client, without
        // a synthetic leave/enter or changing another surface's focus.
        const auto binding = g_pSeatManager->m_state.keyboardFocusResource.lock();
        if ((!binding || binding->client() != target->client()) && Desktop::focusState()->surface() == target) {
            observeRoute();
            if (const auto seat = g_pSeatManager->seatResourceForClient(target->client()))
                g_pSeatManager->m_state.keyboardFocusResource = seat;
            observeRoute();
        }
#endif
#ifndef NO_XWAYLAND
        // Seat changes can precede the desktop active-window event. Recheck
        // activation once after the transition, without polling on keypress.
        if ((settled || shellReady || refreshPending || lostXInput) && hics::window::x11(window) && Desktop::focusState()->surface() == target) {
            const bool refresh = shellReady || refreshPending || lostXInput;
            refreshPending = false;
            syncXwm(refresh);
        }
#endif
        return;
    }
    if (current) {
        const auto view = Desktop::View::CWLSurface::fromResource(current);
        const auto layer = view ? Desktop::View::CLayerSurface::fromView(view->view()) : nullptr;
        const auto previous = view ? Desktop::View::CWindow::fromView(view->view()) : nullptr;
        // A workspace switch may leave the seat on the now invisible desktop.
        if (previous && previous != window && Desktop::focusState()->surface() == target &&
            (previous->isHidden() || !Desktop::View::validMapped(previous) ||
             (previous->m_workspace && !hics::window::workspaceVisible(previous->m_workspace)))) {
            Desktop::focusState()->rawSurfaceFocus(target, window);
            return;
        }
        // Never steal from another app, a text field or an interactive popup.
#ifdef HICS_HYPRLAND_057
        if (!layer) return;
        if (Desktop::View::validMapped(layer) && layer->m_keyboardInteractivity != 0) {
            // The desktop can receive on-demand focus during a workspace
            // transition without a click. Keep genuine desktop interactions,
            // including menus and rename fields, until another window wins.
            if (layer->m_keyboardInteractivity != 2 || layer->m_namespace != "hyprstack-background" ||
                desktopIntent.lock() == current || !g_pGlobalState || !g_pGlobalState->config.enabled->value()) return;
        }
#else
        if (!layer || (Desktop::View::validMapped(layer) && layer->m_interactivity != 0)) return;
#endif
    }
    // fullWindowFocus can early-return on a cached desktop surface. Repair
    // the surface focus itself before this very key is forwarded to the seat.
    Desktop::focusState()->rawSurfaceFocus(target, window);
}
#ifndef NO_XWAYLAND
void restoreLostInput(const PHLWINDOW& window) {
    if (!Desktop::View::validMapped(window) || window != Desktop::focusState()->window() ||
        hics::window::overrideRedirect(window) || !g_pSeatManager || !window->resource() ||
        g_pSeatManager->m_state.keyboardFocus.lock() != window->resource() ||
        Desktop::focusState()->surface() != window->resource()) return;
    // Do not recover a cleared desktop selection or activate another client.
    repairFocus(false, false, true);
}
#endif
inline void repairBeforeKey(IKeyboard::SKeyEvent event, Event::SCallbackInfo&) {
    if (event.state == WL_KEYBOARD_KEY_STATE_PRESSED) repairFocus();
}
inline void install(HANDLE handle) {
#ifndef NO_XWAYLAND
    for (const auto& symbol : HyprlandAPI::findFunctionsByName(handle, "activateSurface")) {
        if (!symbol.demangled.starts_with("CXWM::activateSurface(")) continue;
        // Pinned public symbol lookup; no additional inline hook or private
        // field access is needed to invalidate XWM's stale activation cache.
        activate = reinterpret_cast<Activate>(symbol.address);
        break;
    }
#endif
#ifdef HICS_HYPRLAND_057
    pointerPress = Event::bus()->m_events.input.mouse.button.listen([](IPointer::SButtonEvent e, Event::SCallbackInfo&) {
        if (e.state == WL_POINTER_BUTTON_STATE_PRESSED)
            rememberDesktopInput(g_pSeatManager->m_state.pointerFocus.lock());
    });
    touchFocus = g_pSeatManager->m_events.touchFocusChange.listen([] {
        if (const auto surface = g_pSeatManager->m_state.touchFocus.lock()) rememberDesktopInput(surface);
    });
#endif
    seatChanged = g_pSeatManager->m_events.keyboardFocusChange.listen([] {
        observeRoute();
#ifndef NO_XWAYLAND
        syncXwm();
#endif
        layerCommit.reset();
        const auto current = g_pSeatManager->m_state.keyboardFocus.lock();
#ifdef HICS_HYPRLAND_057
        const auto view = current ? Desktop::View::CWLSurface::fromResource(current) : nullptr;
        const auto layer = view ? Desktop::View::CLayerSurface::fromView(view->view()) : nullptr;
        if (layer) {
            // An on-demand layer can relinquish input without unmapping.
            // Recheck after the commit, never redirect an interactive field.
            layerCommit = current->m_events.commit.listen([weak = PHLLSREF(layer), mode = layer->m_keyboardInteractivity]() mutable {
                const auto live = weak.lock();
                if (live && mode == live->m_keyboardInteractivity && mode != 0) return;
                if (live) mode = live->m_keyboardInteractivity;
                scheduleRepair();
            });
            scheduleRepair();
        }
#endif
        if (promptPending || !current) scheduleRepair();
    });
    workspaceChanged = Event::bus()->m_events.workspace.active.listen([](PHLWORKSPACE) { scheduleRepair(true); });
    windowOpened = Event::bus()->m_events.window.open.listen([](PHLWINDOW window) {
        if (!isPrompter(window)) return;
        prompt = window;
        promptPending = true;
        scheduleRepair();
    });
    windowClosed = Event::bus()->m_events.window.close.listen([](PHLWINDOW window) {
        if (prompt.lock() == window) {
            prompt.reset();
            promptPending = false;
        }
    });
    windowChanged = Event::bus()->m_events.window.active.listen([](PHLWINDOW window, Desktop::eFocusReason reason) {
        if (window) desktopIntent.reset();
        if (const auto dialog = prompt.lock(); dialog && window && dialog != window) {
            // A newly mapped browser or focus-follows-mouse must not take
            // input from the unlock request. Respect explicit user switches.
            promptPending = reason == Desktop::FOCUS_REASON_NEW_WINDOW || reason == Desktop::FOCUS_REASON_FFM ||
                            reason == Desktop::FOCUS_REASON_DESKTOP_STATE_CHANGE;
        }
        scheduleRepair();
    });
    key = Event::bus()->m_events.input.keyboard.key.listen(repairBeforeKey);
}
inline void remove() {
    pointerPress.reset(); touchFocus.reset(); desktopIntent.reset();
    layerCommit.reset(); lastObserved.reset(); transition = 0;
    routes.clear();
    windowOpened.reset(); windowClosed.reset(); windowChanged.reset();
    prompt.reset(); promptPending = refreshPending = false;
    key.reset(); seatChanged.reset(); workspaceChanged.reset(); pendingRepair.reset();
#ifndef NO_XWAYLAND
    activate = nullptr;
#endif
}
}
