// A render-only lift for overlapping stacking windows. Client geometry and
// input remain owned by Hyprland and never follow the temporary visual scale.
#pragma once
#include "../../native/render-state.hpp"
#include "task-animation.hpp"

class CStackFocusAnimation final : public Render::IWindowTransformer {
  public:
    CStackFocusAnimation(PHLWINDOW window, double stiffness, double damping, double amplitude) :
        m_window(window), m_stiffness(stiffness), m_damping(damping), m_amplitude(amplitude) {
        m_damage = window->getFullWindowBoundingBox().expand(160);
        m_timer = makeShared<CEventLoopTimer>(std::chrono::milliseconds(1), [this](SP<CEventLoopTimer> timer, void*) {
            auto window = m_window.lock();
            if (!Desktop::View::validMapped(window)) return;
            damage(window);
            if (elapsed() >= 0.8) {
                // Never destroy a transformer on its own timer callback stack.
                const PHLWINDOWREF weak = window;
                auto self = this;
                m_cleanup = g_pEventLoopManager->doLater([weak, self] {
                    if (auto w = weak.lock(); w && find(w) == self) clear(w);
                });
                return;
            }
            const auto monitor = window->m_monitor.lock();
            timer->updateTimeout(std::chrono::milliseconds(monitor ? std::max(1, static_cast<int>(1000.0 / monitor->m_refreshRate)) : 8));
        }, nullptr);
        g_pEventLoopManager->addTimer(m_timer);
    }
    ~CStackFocusAnimation() override {
        if (m_cleanup && g_pEventLoopManager) g_pEventLoopManager->removeDoLater(m_cleanup);
        if (m_timer && g_pEventLoopManager) g_pEventLoopManager->removeTimer(m_timer);
    }
    double scale() const {
        const double t = elapsed();
        if (t >= 0.8) return 1.0;
        const double omega = std::sqrt(m_stiffness);
        const double wd = omega * std::sqrt(1.0 - m_damping * m_damping);
        // Unit initial velocity impulse, normalized for comparable peak lifts.
        return 1.0 + m_amplitude * std::exp(-m_damping * omega * t) * std::sin(wd * t);
    }
#ifdef HICS_HYPRLAND_057
    void preWindowRender(Render::CRenderContext& ctx, CSurfacePassElement::SRenderData*) override {
        m_hasSource = !ctx.m_renderingSnapshot;
        m_frameScale = scale();
    }
    CBox transformedExtents(const CBox& source) const override {
        if (!m_hasSource) return source;
        const CBox destination{source.middle() - source.size() * m_frameScale * .5, source.size() * m_frameScale};
        const double left = std::min(source.x, destination.x), top = std::min(source.y, destination.y);
        return {left, top, std::max(source.x + source.w, destination.x + destination.w) - left,
                std::max(source.y + source.h, destination.y + destination.h) - top};
    }
    CBox sourceBoxForOutput(const CBox&, const CBox& source) const override { return source; }
    bool active() const override { return !m_removed; }
    void amendTransformedRenderData(Render::CRenderContext&, const CBox&, SMotionBlurData* data,
                                    const Render::SWindowRenderPresentation&) override {
        if (data) data->enabled = false;
    }
    Render::SWindowTransformBuffer transform(Render::CRenderContext& ctx, const Render::SWindowTransformBuffer& in,
                                              const Render::SWindowTransformContext& context) override {
        const auto monitor = context.monitor.lock();
        if (!monitor || !m_hasSource || context.standalone || context.renderingSnapshot || !in.framebuffer ||
            !in.framebuffer->getTexture() || context.currentBox.empty()) return in;
        const auto canvas = Render::pixelBoxForLogical(context.outputBox, monitor->m_scale);
        if (canvas.empty()) return in;
        const auto output = g_pHyprRenderer->getWorkBuffer(ctx, canvas.size());
        if (!output) return {.framebuffer = in.framebuffer, .box = in.box, .success = false};
        const CBox destination{context.currentBox.middle() - context.currentBox.size() * m_frameScale * .5,
                               context.currentBox.size() * m_frameScale};
        Render::GL::CFramebufferBindingGuard bindings{g_pHyprRenderer->glBackend()};
        auto state = ctx.saveDrawState();
        auto& render = ctx.m_data;
        g_pHyprRenderer->bindFB(ctx, output);
        render.damage = CRegion{0, 0, static_cast<int>(canvas.w), static_cast<int>(canvas.h)};
        render.fbSize = canvas.size();
        g_pHyprRenderer->setProjectionType(ctx, Render::RPT_EXPORT);
        g_pHyprRenderer->draw(ctx, CClearPassElement::SClearData{CHyprColor(0, 0, 0, 0)});
        if (m_amplitude >= 0 || elapsed() >= peakTime()) {
            CTexPassElement::SRenderData texture;
            texture.tex = in.framebuffer->getTexture();
            texture.box = {destination.pos() * monitor->m_scale - canvas.pos() +
                               (in.box.pos() - context.currentBox.pos() * monitor->m_scale) * m_frameScale,
                           in.box.size() * m_frameScale};
            g_pHyprRenderer->draw(ctx, texture, render.damage);
        }
        ++m_paints;
        return {.framebuffer = output, .box = canvas};
    }
#else
    void preWindowRender(CSurfacePassElement::SRenderData*) override { m_hasSource = false; }
    void amendTransformedRenderData(const CBox& source, SMotionBlurData* data) override {
        const auto monitor = hics::render::data().pMonitor;
        if (!monitor || !data) return;
        m_source = source;
        const auto factor = scale();
        m_destination = {source.middle() - source.size() * factor * 0.5, source.size() * factor};
        m_hasSource = true;
        data->enabled = false;
        data->previous = data->current = m_destination;
        data->samples = 1;
    }
    SP<Render::IFramebuffer> transform(SP<Render::IFramebuffer> in) override {
        const auto monitor = hics::render::data().pMonitor;
        if (!monitor || !m_hasSource || m_source.w < 1 || m_source.h < 1) return in;
        const auto output = monitor->resources()->getUnusedWorkBuffer();
        if (!output) return in;
        const Vector2D ratio = m_destination.size() / m_source.size();
        auto guard = g_pHyprRenderer->bindTempFB(output);
        auto& render = hics::render::data();
        const auto sourceDamage = render.damage.copy();
        Hyprutils::Utils::CScopeGuard damageGuard([&render, sourceDamage] { render.damage = sourceDamage; });
        render.damage = CRegion{0, 0, monitor->m_transformedSize.x, monitor->m_transformedSize.y};
        g_pHyprRenderer->draw(CClearPassElement::SClearData{CHyprColor(0, 0, 0, 0)});
        // Before the handoff the outgoing window is composed once in the
        // overlay pass. Suppressing its normal pass avoids doubling alpha and
        // shadows for translucent clients outside the overlap.
        if (m_amplitude < 0 && elapsed() < peakTime()) {
            ++m_paints;
            return output;
        }
        // source is the full decorated bounding box, including the compositor
        // and client shadows. Transform that image once. A second shadow around
        // this box also shadows its transparent margins and jumps in extent
        // when the transformer is attached or removed.
        CTexPassElement::SRenderData texture;
        texture.tex = in->getTexture();
        texture.box = {(m_destination.pos() - m_source.pos() * ratio) * monitor->m_scale, in->m_size * ratio};
        g_pHyprRenderer->draw(texture, CRegion{m_destination.copy().scale(monitor->m_scale).expand(2).round()});
        ++m_paints;
        return output;
    }
#endif
    int paints() const { return m_paints; }
    double progress() const { return elapsed(); }
    double peakTime() const {
        const double omega = std::sqrt(m_stiffness);
        const double wd = omega * std::sqrt(1.0 - m_damping * m_damping);
        return std::atan2(wd, m_damping * omega) / wd;
    }
    static CStackFocusAnimation* find(PHLWINDOW window) {
#ifdef HICS_HYPRLAND_057
        return window ? window->effects().transformers()->get<CStackFocusAnimation>() : nullptr;
#else
        for (const auto& t : window->m_transformers)
            if (auto focus = dynamic_cast<CStackFocusAnimation*>(t.get())) return focus;
        return nullptr;
#endif
    }
    static void clear(PHLWINDOW window) {
        if (!window) return;
        auto animation = find(window);
        if (!animation) return;
        animation->damage(window);
#ifdef HICS_HYPRLAND_057
        animation->m_removed = true;
        window->effects().transformers()->removeInactive();
#else
        std::erase_if(window->m_transformers, [](const auto& t) { return dynamic_cast<CStackFocusAnimation*>(t.get()) != nullptr; });
#endif
    }
  private:
    void damage(PHLWINDOW window) const {
        if (const auto monitor = window->m_monitor.lock())
            monitor->addDamage(m_damage.copy().translate(-monitor->m_position).scale(monitor->m_scale).round());
    }
    double elapsed() const { return std::chrono::duration<double>(Time::steadyNow() - m_start).count(); }
    PHLWINDOWREF m_window;
    CBox m_source, m_destination, m_damage;
    bool m_hasSource = false;
#ifdef HICS_HYPRLAND_057
    bool m_removed = false;
    double m_frameScale = 1.0;
#endif
    double m_stiffness, m_damping, m_amplitude;
    int m_paints = 0;
    uint64_t m_cleanup = 0;
    Time::steady_tp m_start = Time::steadyNow();
    SP<CEventLoopTimer> m_timer;
};
