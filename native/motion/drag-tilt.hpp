// Render-only perspective and spring for an actively moved stacking window.
#pragma once
#include "../../native/render-state.hpp"
#include "drag-inertia.hpp"
#include "perspective.hpp"
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/render/pass/ClearPassElement.hpp>
#include <hyprland/src/render/transformer/Transformer.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/transformer/TransformerList.hpp>
#include <hyprland/src/desktop/view/window/WindowEffectsController.hpp>
#endif

class CStackDragTilt final : public Render::IWindowTransformer {
  public:
    CStackDragTilt(PHLWINDOW window, Vector2D position, bool (*enabled)()) : m_window(window), m_enabled(enabled) {
        m_position = position;
        m_last = Time::steadyNow();
        m_physics.reset(position.x, position.y, seconds(m_last));
        m_timer = makeShared<CEventLoopTimer>(std::chrono::milliseconds(1), [this](SP<CEventLoopTimer> timer, void*) {
            const auto window = m_window.lock();
            if (!Desktop::View::validMapped(window)) return;
            const auto now = Time::steadyNow();
            if (std::chrono::duration<double>(now-m_lastPolicy).count() >= .1) {
                m_lastPolicy = now;
                if (!m_enabled()) {
                    const PHLWINDOWREF weak=window; auto self=this;
                    m_cleanup=g_pEventLoopManager->doLater([weak,self]{if(auto w=weak.lock();w && find(w)==self)clear(w);});
                    return;
                }
            }
            const auto target = g_layoutManager->dragController()->target();
            const bool dragging = target && target->window() == window && g_layoutManager->dragController()->mode() == MBIND_MOVE;
            // Sample once per frame, including stationary frames while held.
            // Raw pointer events only update the most recent position.
            if (dragging) m_physics.move(m_position.x, m_position.y, seconds(now));
            else m_physics.settle(std::chrono::duration<double>(now-m_last).count());
            m_last = now;
            if (auto monitor=window->m_monitor.lock()) {
#ifdef HICS_HYPRLAND_057
                auto bounds = window->getFullWindowBoundingBox();
                const double padding = std::max(160.0, std::max(bounds.w, bounds.h) * .18 + 4);
                monitor->addDamage(bounds.expand(padding).translate(-monitor->m_position).scale(monitor->m_scale).round());
#else
                monitor->addDamage(window->getFullWindowBoundingBox().expand(160).translate(-monitor->m_position).scale(monitor->m_scale).round());
#endif
                timer->updateTimeout(std::chrono::milliseconds(std::max(1,static_cast<int>(1000.0/monitor->m_refreshRate))));
            }
            if (m_physics.settled() && (!dragging || now - m_lastInput > std::chrono::milliseconds(100))) {
                const PHLWINDOWREF weak=window; auto self=this;
                m_cleanup=g_pEventLoopManager->doLater([weak,self]{if(auto w=weak.lock();w && find(w)==self)clear(w);});
            }
        },nullptr);
        g_pEventLoopManager->addTimer(m_timer);
    }
    ~CStackDragTilt() override {
        if(m_cleanup && g_pEventLoopManager)g_pEventLoopManager->removeDoLater(m_cleanup);
        if(m_timer && g_pEventLoopManager)g_pEventLoopManager->removeTimer(m_timer);
    }
    void move(Vector2D position) {
        m_position = position;
        m_lastInput = Time::steadyNow();
        if (m_cleanup) {
            g_pEventLoopManager->removeDoLater(m_cleanup);
            m_cleanup = 0;
            m_timer->updateTimeout(std::chrono::milliseconds(1));
        }
    }
    double tiltX() const {return m_physics.tiltX();}
    double tiltY() const {return m_physics.tiltY();}
    int paints() const {return m_paints;}
#ifdef HICS_HYPRLAND_057
    void preWindowRender(Render::CRenderContext& ctx, CSurfacePassElement::SRenderData*) override {
        m_hasSource = !ctx.m_renderingSnapshot;
        m_frameTiltX = tiltX(); m_frameTiltY = tiltY();
    }
    CBox transformedExtents(const CBox& source) const override {
        // The shader can project corners outside the source rectangle.
        return m_hasSource ? source.copy().expand(std::max(source.w, source.h) * .18 + 4) : source;
    }
    CBox sourceBoxForOutput(const CBox&, const CBox& source) const override { return source; }
    bool active() const override { return !m_removed; }
    void amendTransformedRenderData(Render::CRenderContext&, const CBox&, SMotionBlurData* data,
                                    const Render::SWindowRenderPresentation&) override {
        if (data) data->enabled = false;
    }
    Render::SWindowTransformBuffer transform(Render::CRenderContext& ctx, const Render::SWindowTransformBuffer& input,
                                              const Render::SWindowTransformContext& context) override {
        const auto monitor = context.monitor.lock();
        if (!monitor || !m_hasSource || context.standalone || context.renderingSnapshot || !input.framebuffer ||
            !input.framebuffer->getTexture() || input.box.empty() || context.currentBox.empty()) return input;
        const auto canvas = Render::pixelBoxForLogical(context.outputBox, monitor->m_scale);
        if (canvas.empty()) return input;
        auto output = g_pHyprRenderer->getWorkBuffer(ctx, canvas.size());
        if (!output) return {.framebuffer = input.framebuffer, .box = input.box, .success = false};
        if (!m_perspective.apply(ctx, input.framebuffer, output, context.currentBox.copy().scale(monitor->m_scale),
                                 input.box, canvas, m_frameTiltX, m_frameTiltY)) return input;
        ++m_paints;
        return {.framebuffer = output, .box = canvas};
    }
#else
    void preWindowRender(CSurfacePassElement::SRenderData*) override {m_hasSource=false;}
    void amendTransformedRenderData(const CBox& source, SMotionBlurData* data) override {
        if(!data)return;
        m_source=source;m_hasSource=true;
        data->enabled=false;data->previous=data->current=source;data->samples=1;
    }
    SP<Render::IFramebuffer> transform(SP<Render::IFramebuffer> input) override {
        const auto monitor=hics::render::data().pMonitor;
        if(!monitor || !m_hasSource || m_source.w<1 || m_source.h<1)return input;
        auto output=monitor->resources()->getUnusedWorkBuffer();
        if(!output)return input;
        if(!m_perspective.apply(input,output,m_source.copy().scale(monitor->m_scale),tiltX(),tiltY()))return input;
        ++m_paints;return output;
    }
#endif
    static CStackDragTilt* find(PHLWINDOW window) {
#ifdef HICS_HYPRLAND_057
        return window ? window->effects().transformers()->get<CStackDragTilt>() : nullptr;
#else
        for(const auto& t:window->m_transformers)if(auto p=dynamic_cast<CStackDragTilt*>(t.get()))return p;
        return nullptr;
#endif
    }
    static void clear(PHLWINDOW window) {
        if(!window)return;
        if(auto monitor=window->m_monitor.lock()) {
#ifdef HICS_HYPRLAND_057
            auto bounds = window->getFullWindowBoundingBox();
            const double padding = std::max(160.0, std::max(bounds.w, bounds.h) * .18 + 4);
            monitor->addDamage(bounds.expand(padding).translate(-monitor->m_position).scale(monitor->m_scale).round());
#else
            monitor->addDamage(window->getFullWindowBoundingBox().expand(160).translate(-monitor->m_position).scale(monitor->m_scale).round());
#endif
        }
#ifdef HICS_HYPRLAND_057
        if (const auto animation = find(window)) {
            animation->m_removed = true;
            window->effects().transformers()->removeInactive();
        }
#else
        std::erase_if(window->m_transformers,[](const auto& t){return dynamic_cast<CStackDragTilt*>(t.get())!=nullptr;});
#endif
    }
  private:
    static double seconds(const Time::steady_tp& t) {return std::chrono::duration<double>(t.time_since_epoch()).count();}
    PHLWINDOWREF m_window;
    hics::motion::DragInertia m_physics;
    hics::motion::Perspective m_perspective;
    CBox m_source;
    bool m_hasSource=false;
#ifdef HICS_HYPRLAND_057
    bool m_removed=false;
    double m_frameTiltX=0, m_frameTiltY=0;
#endif
    int m_paints=0;
    uint64_t m_cleanup=0;
    bool (*m_enabled)();
    Vector2D m_position;
    Time::steady_tp m_lastInput = Time::steadyNow(), m_last, m_lastPolicy = Time::steadyNow();
    SP<CEventLoopTimer> m_timer;
};
