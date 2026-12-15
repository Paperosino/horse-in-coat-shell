#pragma once
#include <hyprland/src/protocols/core/DataDevice.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/render/pass/BorderPassElement.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include "../window-compat.hpp"

namespace hics {
// Use the compositor's actual data-device destination. Never inspect the
// payload or put an input surface between the source and the destination.
class DropTarget {
    using Clock = std::chrono::steady_clock;
    static constexpr auto dwell = std::chrono::seconds(1);
    static constexpr auto fade = std::chrono::milliseconds(155);
    PHLWINDOWREF target;
    Clock::time_point entered, lastMotion;
    Vector2D origin;
    CHyprColor accent{.49,.61,.85,1};
    bool reduced = false, activated = false;
    CHyprSignalListener changed, pointer, move, button, stage;
    SP<CEventLoopTimer> timer;

    static PHLWINDOW destination() {
        if (!PROTO::data || !PROTO::data->dndActive() || g_pSessionLockManager->isSessionLocked()) return nullptr;
        const auto surface = g_pSeatManager->m_state.dndPointerFocus.lock();
        const auto view = surface ? Desktop::View::CWLSurface::fromResource(surface) : nullptr;
        const auto window = view ? Desktop::View::CWindow::fromView(view->view()) : nullptr;
        if (!Desktop::View::validMapped(window) || window->isHidden() || !window->m_workspace ||
            !window::workspaceVisible(window->m_workspace)) return nullptr;
        return window;
    }

    void clear() {
        if (const auto old = target.lock(); Desktop::View::validMapped(old)) g_pHyprRenderer->damageWindow(old);
        target.reset();
        timer->updateTimeout(std::nullopt);
        move.reset();
        stage.reset();
    }

    void update() {
        const auto next = destination();
        if (next == target.lock()) return;
        clear();
        if (!next) return;
        target = next;
        entered = lastMotion = Clock::now();
        origin = g_pInputManager->getMouseCoordsInternal();
        activated = next == Desktop::focusState()->window();
        move = Event::bus()->m_events.input.mouse.move.listen([this](Vector2D pos, Event::SCallbackInfo&) {
            if (!activated && std::hypot(pos.x - origin.x, pos.y - origin.y) >= 2.0) {
                origin = pos;
                lastMotion = Clock::now();
            }
        });
        stage = Event::bus()->m_events.render.stage.listen([this](const Event::SRenderStageEvent& event) {
            if (event.stage != RENDER_POST_WINDOW || !event.context) return;
            auto& ctx = event.context->get();
            const auto window = target.lock();
            if (!window || ctx.m_data.currentWindow != window || !PROTO::data->dndActive()) return;
            const auto monitor = ctx.m_data.pMonitor.lock();
            if (!monitor || g_pSessionLockManager->isSessionLocked()) return;
            const auto elapsed = std::chrono::duration<double>(Clock::now()-entered).count();
            const double t = reduced ? 1.0 : std::min(1.0,elapsed/std::chrono::duration<double>(fade).count());
            const double amount = 1 - std::pow(1-t,3);
            auto box = window->getWindowMainSurfaceBox();
            box.addExtents(window->getFullWindowReservedArea());
            if (!window::pinned(window)) box.translate(window->m_workspace->m_renderOffset->value());
            // Inset the stroke so it remains visible at maximized edges.
            if (box.w < 10 || box.h < 10) return;
            box.expand(-3);
            auto color = accent;
            color.a = .38 + .60 * amount;
            CBorderPassElement::SBorderData data;
            data.box = box.translate(-monitor->m_position).scale(monitor->m_scale).round();
            data.grad1 = Config::CGradientValueData(color);
            data.round = std::round(std::max(0.f,window::rounding(window)-3.f)*monitor->m_scale);
            data.roundingPower = window::roundingPower(window);
            data.borderSize = std::round(1+2*amount);
            g_pHyprRenderer->addPassElement(ctx,makeUnique<CBorderPassElement>(data));
        });
        g_pHyprRenderer->damageWindow(next);
        timer->updateTimeout(std::chrono::milliseconds(1));
    }

    void tick() {
        const auto window = target.lock();
        if (!window || window != destination()) return clear();
        const auto now = Clock::now();
        const auto monitor = window->m_monitor.lock();
        if (!monitor) return clear();
        if (!reduced) g_pHyprRenderer->damageWindow(window);
        if (!reduced && now-entered < fade) {
            timer->updateTimeout(std::chrono::milliseconds(std::max(1, int(1000/monitor->m_refreshRate))));
            return;
        }
        if (activated) return;
        if (now-lastMotion < dwell) {
            timer->updateTimeout(dwell-(now-lastMotion));
            return;
        }
        activated = true;
        if (g_pSeatManager->m_seatGrab || !g_pInputManager->m_exclusiveKeyboardLSes.empty() ||
            window == Desktop::focusState()->window()) return;
        const auto focused = g_pSeatManager->m_state.keyboardFocus.lock();
        const auto view = focused ? Desktop::View::CWLSurface::fromResource(focused) : nullptr;
        if (view && Desktop::View::CLayerSurface::fromView(view->view())) return;
        Desktop::focusState()->fullWindowFocus(window, Desktop::FOCUS_REASON_DISPATCH_FOCUSWINDOW);
    }

  public:
    DropTarget() {
        timer = makeShared<CEventLoopTimer>(std::nullopt,[this](SP<CEventLoopTimer>,void*) { tick(); },nullptr);
        g_pEventLoopManager->addTimer(timer);
        changed = g_pSeatManager->m_events.dndPointerFocusChange.listen([this] { update(); });
        pointer = g_pSeatManager->m_events.pointerFocusChange.listen([this] { if (target) update(); });
        button = Event::bus()->m_events.input.mouse.button.listen([this](IPointer::SButtonEvent e, Event::SCallbackInfo&) {
            if (target && e.state == WL_POINTER_BUTTON_STATE_RELEASED) clear();
        });
    }
    ~DropTarget() {
        clear();
        if (g_pEventLoopManager) g_pEventLoopManager->removeTimer(timer);
    }
    void theme(CHyprColor color, bool reducedMotion) { accent=color; reduced=reducedMotion; }
};
}
