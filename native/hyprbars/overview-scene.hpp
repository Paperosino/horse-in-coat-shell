#include "../render-dispatch/dispatch.hpp"
// Hyprstack's overview is a compositor scene, not a layer-shell application.
// Pinned to the same Hyprland 0.56 renderer ABI as the titlebar adaptation.
#pragma once
#include "../../native/render-state.hpp"
#include "../window-compat.hpp"
#include "tile-frame.hpp"

#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/ElementRenderer.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Framebuffer.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/render/Context.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/render/scene/SceneSelection.hpp>
#define HICS_SCENE_CONTEXT Render::CRenderContext& ctx,
#define HICS_SCENE_ARGUMENT ctx,
#define HICS_SCENE_DATA(renderer) (sceneFrame->m_data)
// Other members of the scene render inside the same hooked call but do not
// receive the context, so it is published for the duration of that call.
inline thread_local Render::CRenderContext* sceneFrame = nullptr;
#else
#define HICS_SCENE_CONTEXT
#define HICS_SCENE_ARGUMENT
#define HICS_SCENE_DATA(renderer) (renderer)->m_renderData
#endif
// The queued passes need the frame context on 0.57 and nothing on 0.56.
#ifdef HICS_RENDER_CONTEXT
#define HICS_PASS_CTX
// 0.57 passes the frame context to the hooked renderer; the scene body needs it
// for every queued pass, so it is published for that call only.
inline thread_local Render::CRenderContext* activePassContext = nullptr;
#define HICS_ADD_PASS(r, element) Render::IHyprRenderer::addPassElement(*activePassContext, (element))
#else
#define HICS_PASS_CTX
#define HICS_ADD_PASS(r, element) (r)->addPassElement((element))
#endif
#include <hyprland/src/render/pass/BorderPassElement.hpp>
#include <hyprland/src/render/pass/RectPassElement.hpp>
#include <hyprland/src/render/pass/ClearPassElement.hpp>
#include <hyprland/src/render/pass/RendererHintsPassElement.hpp>
#include <hyprland/src/render/pass/SurfacePassElement.hpp>
#include <hyprland/protocols/wlr-layer-shell-unstable-v1.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/window/Window.hpp>
#else
#include <hyprland/src/desktop/view/Window.hpp>
#endif
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/managers/TokenManager.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/workspace/HLWorkspace.hpp>
#else
#include <hyprland/src/desktop/Workspace.hpp>
#endif
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/state/WorkspaceState.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/keybinds/Manager.hpp>
#else
#include "../keybind-compat.hpp"
#endif
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#endif
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/render/decorations/DecorationPositioner.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/plugins/HookSystem.hpp>
#include <nlohmann/json.hpp>
#include <chrono>
#include <functional>
#include <set>
#include <unordered_map>
#include "overview-blur.hpp"
#include "overview-liquid.hpp"
#include "workspace-camera.hpp"

namespace HyprstackOverview {
using Json = nlohmann::json;
using Clock = std::chrono::steady_clock;
#ifdef HICS_HYPRLAND_057
using WorkspaceRender = void (*)(Render::IHyprRenderer*, Render::CRenderContext&, PHLMONITOR, PHLWORKSPACE,
    const Time::steady_tp&, Render::eSceneMode, const Vector2D&, const float&);
using LayerRender = void (*)(Render::IHyprRenderer*, Render::CRenderContext&, PHLLS, PHLMONITOR, const Time::steady_tp&, bool, bool, bool);
using BackgroundRender = void (*)(Render::IHyprRenderer*, Render::CRenderContext&, PHLMONITOR);
using FadeoutRender = void (*)(Render::IHyprRenderer*, Render::CRenderContext&, PHLMONITOR, Desktop::eFadeoutPlane, PHLWORKSPACE, Render::eSceneMode);
#else
using WorkspaceRender = void (*)(Render::IHyprRenderer*, PHLMONITOR, PHLWORKSPACE,
    const Time::steady_tp&, const Vector2D&, const float&);
using LayerRender = void (*)(Render::IHyprRenderer*, PHLLS, PHLMONITOR, const Time::steady_tp&, bool, bool);
using BackgroundRender = void (*)(Render::IHyprRenderer*, PHLMONITOR);
using FadeoutRender = void (*)(Render::IHyprRenderer*, PHLMONITOR, Desktop::eFadeoutPlane, PHLWORKSPACE);
#endif

static CFunctionHook* renderHook = nullptr;
static CFunctionHook* rectHook = nullptr;
static CFunctionHook* fadeoutHook = nullptr;
static bool canvasSuspended = false;
static LayerRender renderLayer = nullptr;
static BackgroundRender renderBackground = nullptr;

struct Camera {
    double x = 0, y = 0, zoom = 1;
    bool operator==(const Camera& other) const {
        return std::abs(x - other.x) < .01 && std::abs(y - other.y) < .01 && std::abs(zoom - other.zoom) < .0001;
    }
};
static Camera mix(Camera a, Camera b, double t) {
    return {a.x + (b.x-a.x)*t, a.y + (b.y-a.y)*t, a.zoom + (b.zoom-a.zoom)*t};
}
static CBox mix(CBox a, CBox b, double t) { return {a.pos()+(b.pos()-a.pos())*t, a.size()+(b.size()-a.size())*t}; }
static CBox box(const Json& value) { return {value.value("x", 0.0), value.value("y", 0.0), value.value("width", 1.0), value.value("height", 1.0)}; }
static Camera camera(const Json& value) { return {value.value("x", 0.0), value.value("y", 0.0), value.value("zoom", 1.0)}; }
static Json encode(CBox b) { return {{"x", b.x}, {"y", b.y}, {"width", b.w}, {"height", b.h}}; }

struct Window {
    PHLWINDOWREF window;
    uint64_t stableId = 0;
    std::string address, identity;
    int64_t workspace = 0;
    bool original = false;
    CBox world, worldFrom, from, to, preview, flightFrom;
    Clock::time_point flight{};
    double delay = 0;
    Clock::time_point start, worldStart;
};
struct Row { int64_t workspace; CBox world; Vector2D origin; int64_t merge = 0; CBox from{}; };
struct ClosedWindow {
    std::string address;
    SP<Render::IFramebuffer> snapshot;
    CBox frame;
    Camera camera;
    Clock::time_point start;
    size_t zIndex;
};

// Run after the real background surfaces, before any windows or shell panels.
// The blur is cached in a private framebuffer, never in a borrowed work buffer.
class BackgroundPass final : public IPassElement {
  public:
#ifdef HICS_HYPRLAND_057
    explicit BackgroundPass(std::function<std::vector<UP<IPassElement>>(Render::CRenderContext&)> draw) : m_draw(std::move(draw)) {}
    std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override { return m_draw(ctx); }
    bool needsLiveBlur(Render::CRenderContext&) override { return false; }
    bool needsPrecomputeBlur(Render::CRenderContext&) override { return false; }
    bool disableSimplification(Render::CRenderContext&) override { return true; }
#else
    explicit BackgroundPass(std::function<std::vector<UP<IPassElement>>()> draw) : m_draw(std::move(draw)) {}
    std::vector<UP<IPassElement>> draw() override { return m_draw(); }
    bool needsLiveBlur() override { return false; }
    bool needsPrecomputeBlur() override { return false; }
    bool disableSimplification() override { return true; }
#endif
    const char* passName() override { return "HyprstackOverviewBackground"; }
    ePassElementType type() override { return EK_CUSTOM; }
  private:
#ifdef HICS_HYPRLAND_057
    std::function<std::vector<UP<IPassElement>>(Render::CRenderContext&)> m_draw;
#else
    std::function<std::vector<UP<IPassElement>>()> m_draw;
#endif
};

class Scene {
  public:
    Scene() {
        m_unmap = Event::bus()->m_events.window.close.listen([this](PHLWINDOW window) { captureClosingWindow(window); });
#ifdef HICS_HYPRLAND_057
        // Runs after the scheduler selects a solitary client but before the
        // renderer tests scanout/tearing. Limit the override to our output.
        m_preChecks = Event::bus()->m_events.render.preChecks.listen([this](PHLMONITOR monitor) {
            if (runningFor(monitor)) monitor->m_solitaryClient.reset();
        });
        m_render = Event::bus()->m_events.render.stage.listen([this](const Event::SRenderStageEvent& event) {
            const auto stage = event.stage;
            const auto monitor = m_monitor.lock();
            if (!monitor || !event.context || event.monitor != monitor) return;
            auto& ctx = event.context->get();
            if (stage == RENDER_BEGIN && m_running) {
                monitor->m_solitaryClient.reset();
                ctx.m_data.noSimplify = true;
            }
#else
        m_render = Event::bus()->m_events.render.stage.listen([this](eRenderStage stage) {
            const auto monitor = m_monitor.lock();
            if (!monitor || hics::render::data().pMonitor != monitor) return;
            if (stage == RENDER_BEGIN && m_running) {
                // A fullscreen client must still go through the workspace scene.
                monitor->m_solitaryClient.reset();
                hics::render::data().noSimplify = true;
            } else if (stage == RENDER_POST) hics::render::data().noSimplify = false;
#endif
        });
        m_key = Event::bus()->m_events.input.keyboard.key.listen([this](IKeyboard::SKeyEvent event, Event::SCallbackInfo& info) {
            if (event.state == WL_KEYBOARD_KEY_STATE_RELEASED) {
                if (m_keys.erase(event.keycode)) info.cancelled = true;
                return;
            }
            if (!acceptsInput()) return;
            if (m_launcher && drawerFocused()) return;
            if (m_menuId) {
                m_keys.insert(event.keycode);
                info.cancelled = true;
                if (event.keycode == 1) dismissMenu();
                return;
            }
            const auto keyboard = g_pSeatManager->m_keyboard.lock();
            const uint32_t mods = keyboard ? static_cast<uint32_t>(keyboard->getModifiers()) : 0u;
            std::string action;
            switch (event.keycode) {
                case 1: action = "overviewCancel"; break;
                case 102: if (!mods) action = "overviewFirst"; break;
                case 107: if (!mods) action = "overviewLast"; break;
                case 104: if (!mods) action = "overviewPreviousDesktop"; break;
                case 109: if (!mods) action = "overviewNextDesktop"; break;
                case 28: case 96: action = "overviewAccept"; break;
                case 15: action = mods & static_cast<uint32_t>(Input::HL_MODIFIER_SHIFT) ? "overviewBackcycle" : "overviewCycle"; break;
                case 35: case 105: action = "overviewH"; break;
                // Let the layout resolve arrow keys. Page keys and the wheel
                // always address the desktop strip, even in a split layout.
                case 36: case 108: action = "overviewRowDown"; break;
                case 37: case 103: action = "overviewRowUp"; break;
                case 38: case 106: action = "overviewL"; break;
                case 24: if (mods & static_cast<uint32_t>(Input::HL_MODIFIER_META)) action = "overview"; break;
                case 16: if (mods & static_cast<uint32_t>(Input::HL_MODIFIER_META)) action = "overviewClose"; break;
                case 32: if (mods & static_cast<uint32_t>(Input::HL_MODIFIER_META)) action = "launcher"; break;
            }
            if (!action.empty() || !(mods & static_cast<uint32_t>(Input::HL_MODIFIER_META))) {
                m_keys.insert(event.keycode);
                info.cancelled = true;
            }
            if (!action.empty()) dispatch(action);
        });
        m_move = Event::bus()->m_events.input.mouse.move.listen([this](Vector2D point, Event::SCallbackInfo& info) {
            if (!acceptsInput()) return;
            if (!m_cardPress && !m_dragActive && !contains(point)) return;
            if (drawerAt(point)) return;
            // Pointer motion belongs to the overview, never to an underlying
            // titlebar or client. Cursor movement itself is unaffected.
            info.cancelled = true;
            if (m_menuId) {
                const auto monitor = m_monitor.lock();
                const int row = monitor ? menuRow(point - monitor->m_position) : -1;
                if (monitor && row != m_hover) { m_hover = row; g_pHyprRenderer->damageMonitor(monitor); }
                return;
            }
            if (m_cardPress) {
                if (const auto monitor = m_monitor.lock()) {
                    updateCardDrag(point, point - monitor->m_position);
                    g_pHyprRenderer->damageMonitor(monitor);
                }
                return;
            }
            if (m_dragActive && !m_dragAddress.empty()) {
                m_dragCurrent = point;
                if (!m_dragMoved && (point - m_dragStart).size() > 8) {
                    m_dragMoved = true;
                }
                if (m_dragMoved) {
                    m_timer->updateTimeout(std::chrono::milliseconds(1));
                    if (const auto monitor = m_monitor.lock()) g_pHyprRenderer->damageMonitor(monitor);
                }
            }
        });
        m_button = Event::bus()->m_events.input.mouse.button.listen([this](IPointer::SButtonEvent event, Event::SCallbackInfo& info) {
            const auto point = g_pInputManager->getMouseCoordsInternal();
            if (!acceptsInput() || (!m_cardPress && !m_dragActive && !contains(point))) {
                if (m_dragActive) {
                    m_dragActive = m_dragMoved = false;
                    m_dragAddress.clear();
                    if (const auto monitor = m_monitor.lock()) g_pHyprRenderer->damageMonitor(monitor);
                }
                return;
            }
            if (event.state == WL_POINTER_BUTTON_STATE_RELEASED && m_drawerButtons.erase(event.button)) return;
            if (event.state == WL_POINTER_BUTTON_STATE_PRESSED && drawerAt(point)) {
                m_drawerButtons.insert(event.button);
                return;
            }
            info.cancelled = true;
            const auto monitor = m_monitor.lock();
            const auto local = point - monitor->m_position;

            if (event.state == WL_POINTER_BUTTON_STATE_RELEASED) {
                m_buttons.erase(event.button);
                if (event.button == 272 && m_cardPress) {
                    updateCardDrag(point, local);
                    const auto source = m_cardPress, target = m_cardTarget;
                    const bool dragged = m_cardMoved;
                    if (dragged) startCardMotion();
                    m_cardPress = m_cardTarget = 0;
                    m_cardMoved = false;
                    g_pHyprRenderer->damageMonitor(monitor);
                    if (dragged && target && source != target)
                        m_input = {{"action","reorder"}, {"source",source}, {"target",target}};
                    else if (!dragged)
                        m_input = {{"action","accept"}, {"workspace",source}, {"address",""}};
                    else return;
                    dispatch("overviewPointer");
                    return;
                }
                if (event.button == 272 && m_dragActive) {
                    const bool wasDrag = m_dragMoved || (point - m_dragStart).size() > 8;
                    const auto draggedAddr = m_dragAddress;
                    const auto draggedWs = m_dragWorkspace;
                    const auto draggedIdentity = m_dragIdentity;
                    if (wasDrag) {
                        const auto state = std::ranges::find_if(m_windows, [&](const auto& w) { return w.address == draggedAddr && w.identity == draggedIdentity; });
                        if (state != m_windows.end()) {
                            auto dropped = m_dragFrame;
                            dropped.x += m_dragDrawn.x-m_dragStart.x;
                            dropped.y += m_dragDrawn.y-m_dragStart.y;
                            const auto cam = currentCamera();
                            state->world = state->worldFrom = {{(dropped.x-cam.x)/cam.zoom, (dropped.y-cam.y)/cam.zoom}, dropped.size()/cam.zoom};
                            state->from = state->to = dropped;
                            state->start = state->worldStart = Clock::now();
                        }
                    }
                    m_dragActive = false;
                    m_dragMoved = false;
                    m_dragAddress.clear();
                    if (monitor) g_pHyprRenderer->damageMonitor(monitor);

                    if (wasDrag) {
                        std::string targetAddress = "";
                        int64_t targetWorkspace = draggedWs;
                        std::string targetIdentity;
                        if (!contains(point)) { dispatch("overviewPointer"); return; }
                        const auto& order = Desktop::windowState()->windows();
                        for (auto it = order.rbegin(); it != order.rend(); ++it) {
                            const auto* state = stateFor(*it);
                            if (!state || state->address == draggedAddr) continue;
                            if (visualFrame(*state).containsPoint(local)) {
                                targetAddress = state->address;
                                targetWorkspace = state->workspace;
                                targetIdentity = state->identity;
                                break;
                            }
                        }
                        if (targetAddress.empty()) {
                            const auto cam = currentCamera();
                            const bool portrait = monitor && monitor->m_size.y > monitor->m_size.x;
                            for (const auto& row : m_rows) {
                                const auto proj = project(row.world, &cam);
                                if (proj.containsPoint(local)) {
                                    targetWorkspace = row.workspace;
                                    break;
                                }
                                if (m_stacking) continue;
                                if (portrait) {
                                    const double startX = cam.x + row.origin.x * cam.zoom;
                                    const double endX = startX + (monitor ? monitor->m_size.x : proj.w) * cam.zoom;
                                    if (local.x >= startX && local.x <= endX) {
                                        targetWorkspace = row.workspace;
                                        break;
                                    }
                                } else {
                                    const double startY = cam.y + row.origin.y * cam.zoom;
                                    const double endY = startY + (monitor ? monitor->m_size.y : proj.h) * cam.zoom;
                                    if (local.y >= startY && local.y <= endY) {
                                        targetWorkspace = row.workspace;
                                        break;
                                    }
                                }
                            }
                        }
                        // The strip is above every overview row, including during a camera transition.
                        for (const auto& card : m_desktops) {
                            if (!cardBounds(card).containsPoint(local)) continue;
                            targetWorkspace = card.workspace;
                            if (targetWorkspace > 0 && targetWorkspace != draggedWs && !m_reduced) {
                                m_dragAddressAtDrop = draggedAddr;
                                m_landId = targetWorkspace;
                                m_landFrom = draggedBox();
                                m_landStart = Clock::now();
                                m_timer->updateTimeout(std::chrono::milliseconds(1));
                            }
                            targetAddress.clear();
                            targetIdentity.clear();
                            break;
                        }
                        m_input = {
                            {"action", "drag_drop"},
                            {"source", draggedAddr},
                            {"sourceWorkspace", draggedWs},
                            {"sourceIdentity", draggedIdentity},
                            {"targetIdentity", targetIdentity.empty() ? Json(nullptr) : Json(targetIdentity)},
                            {"target", targetAddress},
                            {"workspace", targetWorkspace},
                            {"x", local.x},
                            {"y", local.y}
                        };
                        dispatch("overviewPointer");
                        return;
                    } else {
                        m_input = {{"action", "accept"}, {"address", draggedAddr}, {"identity", draggedIdentity}, {"workspace", draggedWs}};
                        dispatch("overviewPointer");
                        return;
                    }
                }
                return;
            }

            if (event.state != WL_POINTER_BUTTON_STATE_PRESSED) return;
            m_buttons.insert(event.button);
            if (m_menuId) {
                const int row = menuRow(local);
                if (event.button == 272 && row >= 0) {
                    if (!row) m_input = {{"action","accept"},{"workspace",m_menuId},{"address",""}};
                    else m_input = {{"action","remove"},{"source",m_menuId},{"target",m_mergeId}};
                    dispatch("overviewPointer");
                }
                dismissMenu();
                return;
            }
            if (event.button == 273 && !m_dragActive && !m_cardPress) {
                for (const auto& card : m_desktops) if (cardBounds(card).containsPoint(local)) {
                    m_menuId = card.workspace;
                    m_mergeId = card.merge;
                    const auto w = std::min(248.,monitor->m_size.x-16.);
                    const auto h = m_mergeId ? 96. : 54.;
                    m_menu = {std::clamp(local.x-w/2,8.,std::max(8.,monitor->m_size.x-w-8.)),
                              std::min(cardBounds(card).y+cardBounds(card).h+6,monitor->m_size.y-h-8),w,h};
                    m_hover = -1;
                    g_pHyprRenderer->damageMonitor(monitor);
                    return;
                }
            }
            if (event.button != 272) {
                m_dragActive = m_dragMoved = false;
                m_dragAddress.clear();
                m_input = {{"action", "cancel"}};
                dispatch("overviewPointer");
                return;
            }

            // The strip is in monitor-local coordinates, independent of the animated camera.
            if (addBounds().w > 0 && addBounds().containsPoint(local)) {
                m_input = {{"action","add"}};
                dispatch("overviewPointer");
                return;
            }
            for (const auto& card : m_desktops) {
                if (!cardBounds(card).containsPoint(local)) continue;
                m_cardPress = m_cardTarget = card.workspace;
                m_cardMoved = false;
                m_cardOrigin = card.world.x;
                m_cardSlot = m_cardOrigin;
                m_cardStart = point;
                m_cardDelta = {};
                return;
            }

            const auto& order = Desktop::windowState()->windows();
            for (auto it = order.rbegin(); it != order.rend(); ++it) {
                const auto* state = stateFor(*it);
                if (!state || !visualFrame(*state).containsPoint(local)) continue;
                if (closeBounds(*state).containsPoint(local)) {
                    if (m_pendingClose.size() < 64)
                        m_pendingClose.push_back({{"address",state->address},{"identity",state->identity},{"workspace",state->workspace}});
                    dispatch("overviewPointer");
                    return;
                }
                m_dragActive = true;
                m_dragMoved = false;
                m_dragAddress = state->address;
                m_dragWorkspace = state->workspace;
                m_dragIdentity = state->identity;
                m_dragFrame = frame(*state);
                m_landId = 0;
                m_shrink = m_shrinkTarget = 0;
                m_dragStart = point;
                m_dragCurrent = m_dragDrawn = point;
                m_dragRendered = Clock::now();
                return;
            }
            for (const auto& row : m_rows) {
                if (project(row.world).containsPoint(local)) {
                    m_input = {{"action", "accept"}, {"address", ""}, {"workspace", row.workspace}};
                    dispatch("overviewPointer"); return;
                }
            }
            m_input = {{"action", "cancel"}}; dispatch("overviewPointer");
        });
        m_axis = Event::bus()->m_events.input.mouse.axis.listen([this](IPointer::SAxisEvent event, Event::SCallbackInfo& info) {
            if (!acceptsInput() || !contains(g_pInputManager->getMouseCoordsInternal()) || drawerAt(g_pInputManager->getMouseCoordsInternal())) return;
            info.cancelled = true;
            if (event.delta != 0) dispatch(event.delta > 0 ? "overviewJ" : "overviewK");
        });
        // Navigation while overview is open belongs to the scene. Letting the
        // same swipe reach scroll_move/workspace would move the hidden desktop.
        m_swipeBegin = Event::bus()->m_events.gesture.swipe.begin.listen([this](IPointer::SSwipeBeginEvent event, Event::SCallbackInfo& info) {
            m_swipeOwned = acceptsInput() && HyprstackCamera::cameras && HyprstackCamera::cameras->navigationFingers(event.fingers);
            m_swipeDelta = {};
            if (m_swipeOwned) info.cancelled = true;
        });
        m_swipeUpdate = Event::bus()->m_events.gesture.swipe.update.listen([this](IPointer::SSwipeUpdateEvent event, Event::SCallbackInfo& info) {
            if (!m_swipeOwned) return;
            info.cancelled = true;
            m_swipeDelta += event.delta;
        });
        m_swipeEnd = Event::bus()->m_events.gesture.swipe.end.listen([this](IPointer::SSwipeEndEvent event, Event::SCallbackInfo& info) {
            if (!std::exchange(m_swipeOwned, false)) return;
            info.cancelled = true;
            if (!acceptsInput() || event.cancelled || std::max(std::abs(m_swipeDelta.x), std::abs(m_swipeDelta.y)) < 40) return;
            if (std::abs(m_swipeDelta.x) > std::abs(m_swipeDelta.y)) dispatch(m_swipeDelta.x < 0 ? "overviewL" : "overviewH");
            else dispatch(m_swipeDelta.y < 0 ? "overviewJ" : "overviewK");
        });
        m_timer = makeShared<CEventLoopTimer>(std::nullopt, [this](SP<CEventLoopTimer> timer, void*) {
            const auto monitor = m_monitor.lock();
            if (!m_running || !monitor) { reset(); return; }
            if (g_pSessionLockManager->isSessionLocked() ||
                (!m_closing && std::chrono::duration<double>(Clock::now()-m_heartbeat).count() > 3.0) ||
                (m_closing && phase() >= 1)) { reset(); return; }
            // A settled overview needs no synthetic frames. Client/surface
            // damage still renders normally; the slow timer only checks the
            // shell heartbeat. Animations retain the monitor's full refresh.
            const auto now = Clock::now();
            const auto recent = [&](Clock::time_point t) { return std::chrono::duration<double>(now-t).count() < m_duration; };
            bool moving = (m_landId && recent(m_landStart)) || cardProgress()<1 || m_closing || recent(m_started) || recent(m_cameraStarted) ||
                (m_dragActive && ((m_dragCurrent-m_dragDrawn).size() > .01 || std::abs(m_shrink-m_shrinkTarget) > .001));
            for (const auto& w : m_windows) moving |= recent(w.start) || recent(w.worldStart) || recent(w.flight);
            for (const auto& w : m_closed) moving |= recent(w.start);
            if (moving || m_animationPending) { ++m_syntheticFrames; g_pHyprRenderer->damageMonitor(monitor); }
            m_animationPending = moving;
            timer->updateTimeout(std::chrono::milliseconds(moving ? std::max(1, static_cast<int>(1000 / monitor->m_refreshRate)) : 250));
        }, nullptr);
        g_pEventLoopManager->addTimer(m_timer);
    }
    ~Scene() { reset(); if (g_pEventLoopManager) g_pEventLoopManager->removeTimer(m_timer); }

    void reset() {
        if (const auto monitor = m_monitor.lock()) g_pHyprRenderer->damageMonitor(monitor);
        if (m_running) {
            Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_SPECIAL_ACTION);
#ifndef HICS_HYPRLAND_057
            g_pHyprRenderer->m_directScanoutBlocked = m_previousScanout;
#endif
        }
        m_running = m_closing = false;
        m_cardPress = m_cardTarget = m_entering = m_menuId = m_landId = m_anchor = 0;
        m_shrink = m_shrinkTarget = 0;
        m_leaving = {};
        m_cardStarted = {};
        m_liquid.release();
        m_labels[0].reset(); m_labels[1].reset();
        m_pendingClose.clear();
        m_drawerButtons.clear();
        m_launcher=false;
        m_blur.releaseScratch();
        m_dragActive = m_dragMoved = false;
        m_dragAddress.clear();
        m_windowIndex.clear(); m_windows.clear(); m_closed.clear(); m_rows.clear(); m_desktops.clear(); m_input = Json::object();
        // Retain the private blur and its commit listeners across entries.
        // Inactive wallpaper commits invalidate it without waking the output.
        // Monitor/format/scale/transform changes are checked before reuse.
        // Keep consumed key/button releases paired even after closing.
        if (m_timer) m_timer->updateTimeout(std::nullopt);
    }
    bool runningFor(PHLMONITOR monitor) const { return m_running && m_monitor == monitor && !g_pSessionLockManager->isSessionLocked(); }
    void heartbeat() { m_heartbeat = Clock::now(); }
    Json takeInput() {
        auto input = std::exchange(m_input, Json::object());
        if (!m_pendingClose.empty()) input["closeWindows"] = std::exchange(m_pendingClose, Json::array());
        return input;
    }
    static Json geometry() {
        Json result = Json::object();
        for (const auto& w : Desktop::windowState()->windows()) {
            if (!Desktop::View::validMapped(w)) continue;
            const auto pos = hics::window::floatingPosition(w);
            const auto size = w->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
            auto rect = encode(CBox{pos, size});
            const auto ext = w->getWindowExtentsUnified(Desktop::View::INPUT_EXTENTS | Desktop::View::RESERVED_EXTENTS);
            rect["extents"] = {{"left", ext.topLeft.x}, {"top", ext.topLeft.y}, {"right", ext.bottomRight.x}, {"bottom", ext.bottomRight.y}};
            result[std::format("0x{:x}", reinterpret_cast<uintptr_t>(w.get()))] = rect;
        }
        return result;
    }

    void update(const Json& data) {
        PHLMONITOR monitor;
        for (const auto& m : State::monitorState()->monitors()) if (m->m_name == data.at("monitor").get<std::string>()) monitor = m;
        if (!monitor || g_pSessionLockManager->isSessionLocked()) return;
        const bool fresh = !m_running || m_closing || m_monitor != monitor;
        if (fresh) reset();
        m_monitor = monitor;
        m_stacking = data.value("mode", "scrolling") == "stacking";
        m_dragSmoothing = std::clamp(data.value("dragMs", 35.0), 0.0, 120.0) / 1000.0;
        m_duration = std::clamp(data.value("motionMs", 320.0), 120.0, 700.0) / 1000.0;
        m_selected = data.value("selected", ""); m_workspace = data.value("workspace", int64_t{1});
        const auto wallpaper = data.value("wallpaper", "");
        if (wallpaper != m_wallpaper) { m_wallpaper = wallpaper; m_backgroundDirty = true; }
        const auto theme = [&](const char* name, CHyprColor fallback) {
            const auto it = data.find(name);
            if (it == data.end() || !it->is_array() || it->size() != 3) return fallback;
            for (const auto& channel : *it)
                if (!channel.is_number() || channel < 0 || channel > 1) return fallback;
            return CHyprColor((*it)[0].get<float>(), (*it)[1].get<float>(), (*it)[2].get<float>(), 1);
        };
        m_colour = theme("colour", CHyprColor(.5,.6,.9,1.));
        m_surface = theme("surface", CHyprColor(.11,.12,.16,1.));
        m_highlight = theme("highlight", CHyprColor(.30,.31,.38,1.));
        m_outline = theme("outline", CHyprColor(.52,.54,.60,.85));
        const auto ink = theme("ink", CHyprColor(.96,.96,1.,1.));
        const auto danger = theme("danger", CHyprColor(1.,.67,.65,1.));
        if (fresh || ink != m_ink || danger != m_danger) {
            m_labels[0].reset();
            m_labels[1].reset();
            m_ink = ink;
            m_danger = danger;
        }
        if (fresh) {
            m_home = camera(data.value("originCamera", Json::object()));
            m_cameraFrom = m_cameraTo = m_home;
            m_started = m_cameraStarted = Clock::now();
            m_originalWorkspace = data.value("originalWorkspace", m_workspace);
#ifndef HICS_HYPRLAND_057
            m_previousScanout = g_pHyprRenderer->m_directScanoutBlocked;
            g_pHyprRenderer->m_directScanoutBlocked = true;
#endif
            // Overview owns pointer input, so it must also own its image.
            // The previously focused client may have supplied a hidden cursor.
            Pointer::Cursor::overrideController->setOverride("left_ptr", Pointer::Cursor::CURSOR_OVERRIDE_SPECIAL_ACTION);
            m_running = true; m_closing = false;
        }
        heartbeat();
        const auto nextCamera = camera(data.value("camera", Json::object()));
        if (!m_stacking && !(m_cameraTo == nextCamera)) {
            m_cameraFrom = currentCamera(); m_cameraTo = nextCamera; m_cameraStarted = Clock::now();
        }
        m_launcher = data.value("launcherOpen",false);
        m_reduced = data.value("reducedMotion", false);
        m_text[0] = data.value("openLabel","Open workspace");
        m_text[1] = data.value("removeLabel","Remove workspace");
        auto previousCards = std::move(m_desktops);
        m_desktops.clear();
        m_add = data.contains("addButton") ? box(data.at("addButton")) : CBox{};
        for (const auto& card : data.value("desktops", Json::array()))
            m_desktops.push_back({card.at("workspace"),box(card),{},card.value("merge",int64_t{0})});
        if (m_landId && progress(m_landStart)>=1) m_landId=0;
        if (m_menuId && std::ranges::none_of(m_desktops,[&](const Row& c){ return c.workspace==m_menuId && c.merge==m_mergeId; }))
            dismissMenu();
        const bool changed = !std::ranges::equal(previousCards,m_desktops,[](const Row& a,const Row& b){
            return a.workspace == b.workspace && sameBox(a.world,b.world);
        });
        if (changed) {
            for (auto& old : previousCards) old.world = cardBounds(old);
            m_entering = m_anchor = 0;
            m_leaving = {};
            m_cardStarted = {};
            if (!fresh && !m_reduced && !previousCards.empty()) {
                for (auto& card : m_desktops) {
                    auto old = std::ranges::find(previousCards,card.workspace,&Row::workspace);
                    if (old != previousCards.end()) card.from = old->world;
                    else {
                        m_anchor = previousCards.back().workspace;
                        m_entering = card.workspace;
                        card.from = bud(previousCards.back().world,card.world);
                    }
                }
                for (const auto& old : previousCards) {
                    if (!old.merge || std::ranges::find(m_desktops,old.workspace,&Row::workspace)!=m_desktops.end()) continue;
                    if (std::ranges::find(m_desktops,old.merge,&Row::workspace)==m_desktops.end()) continue;
                    m_leaving = old;
                    m_anchor = old.merge;
                    break;
                }
                m_cardStarted = Clock::now();
            }
        } else {
            for (size_t i=0;i<m_desktops.size();++i) m_desktops[i].from = previousCards[i].from;
        }
        m_rows.clear();
        for (const auto& row : data.value("worldRows", Json::array()))
            m_rows.push_back({row.at("workspace"), box(row), {row.value("originX", 0.0), row.value("originY", row.value("y", 0.0))}});
        size_t departing = 0;
        // Treat addresses as temporary lookup keys only. Keep the previous
        // scene intact until all incoming records have been validated.
        const auto& live = Desktop::windowState()->windows();
        std::unordered_map<std::string, PHLWINDOW> clients;
        clients.reserve(live.size());
        for (const auto& w : live)
            if (Desktop::View::validMapped(w))
                clients.emplace(std::format("0x{:x}", reinterpret_cast<uintptr_t>(w.get())), w);

        std::vector<Window> next;
        decltype(m_windowIndex) nextIndex;
        const auto& entries = data.at("windows");
        next.reserve(entries.size());
        nextIndex.reserve(entries.size());
        for (const auto& entry : entries) {
            const auto& address = entry.at("address").get_ref<const std::string&>();
            const auto& identity = entry.at("identity").get_ref<const std::string&>();
            const auto it = clients.find(address);
            if (it == clients.end()) continue;
            const auto& window = it->second;
            const auto stableId = hics::window::stableID(window);
            if (std::format("{:x}", stableId) != identity || !nextIndex.emplace(stableId, next.size()).second) continue;
            const auto* previous = stateFor(window);
            const CBox destination = box(entry.at("frame"));
            Window state;
            if (previous) state = *previous;
            else {
                state.window = window; state.stableId = stableId; state.address = address; state.identity = identity;
                state.original = entry.value("workspace", int64_t{0}) == m_originalWorkspace && !entry.value("minimized", false);
                state.from = nativeBox(window, false); state.to = destination; state.start = Clock::now();
                state.world = state.worldFrom = box(entry.at("world")); state.worldStart = Clock::now();
            }
            const auto nextId = entry.value("workspace", int64_t{0});
            if (!m_reduced && state.workspace != nextId && previous) {
                if (nextId == m_landId && identity == m_dragIdentity && address == m_dragAddressAtDrop) {
                    state.flightFrom = m_landFrom;
                    state.flight = Clock::now();
                    state.delay = 0;
                    m_landId = 0;
                } else if (m_leaving.workspace && state.workspace == m_leaving.workspace && state.preview.w > 0) {
                    state.flightFrom = state.preview;
                    state.flight = m_cardStarted;
                    state.delay = std::min(.26, .05 * departing++);
                }
            }
            state.workspace = nextId;
            state.preview = entry.contains("preview") ? box(entry.at("preview")) : CBox{};
            const auto nextWorld = box(entry.at("world"));
            if (!sameBox(state.world, nextWorld)) {
                state.worldFrom = worldFrame(state); state.world = nextWorld; state.worldStart = Clock::now();
            }
            if (m_stacking && (std::abs(state.to.x-destination.x) > .5 || std::abs(state.to.y-destination.y) > .5 || std::abs(state.to.w-destination.w) > .5 || std::abs(state.to.h-destination.h) > .5)) {
                state.from = frame(state); state.to = destination; state.start = Clock::now();
            }
            next.push_back(std::move(state));
        }
        m_windows = std::move(next);
        m_windowIndex = std::move(nextIndex);
        m_timer->updateTimeout(std::chrono::milliseconds(1));
        g_pHyprRenderer->damageMonitor(monitor);
    }

    void close(bool accept) {
        if (!m_running || m_closing) return;
        const auto monitor = m_monitor.lock(); if (!monitor) { reset(); return; }
        const auto renderedCamera = currentCamera();
        if (accept) {
            // Focus has already calculated the destination viewport. Finish its
            // underlying layout animation behind the overview so the single
            // overview camera can meet the exact desktop geometry at its end.
            for (const auto& state : m_windows) if (valid(state)) {
                const auto w = state.window.lock();
                w->positionAnimation()->setValueAndWarp(w->positionAnimation()->goal());
                w->sizeAnimation()->setValueAndWarp(w->sizeAnimation()->goal());
                hics::window::updateDecorations(w);
            }
            // Outgoing workspace fades/slides must also have ended at handoff.
            for (const auto& weak : State::workspaceState()->workspaces()) {
                const auto ws = weak.lock();
                if (!ws || ws->m_monitor != monitor) continue;
                ws->m_renderOffset->setValueAndWarp(ws->m_renderOffset->goal());
                ws->m_alpha->setValueAndWarp(ws->m_alpha->goal());
            }
        }
        m_cameraFrom = renderedCamera; m_cameraTo = m_home;
        if (accept && !m_stacking) {
            const auto selected = std::ranges::find_if(m_windows, [&](const auto& w) { return w.address == m_selected; });
            const auto row = std::ranges::find_if(m_rows, [&](const auto& r) { return r.workspace == m_workspace; });
            m_cameraTo.y = row != m_rows.end() ? -row->origin.y : m_home.y;
            m_cameraTo.x = row != m_rows.end() ? -row->origin.x : m_home.x;
            m_cameraTo.zoom = 1;
            if (selected != m_windows.end() && valid(*selected)) {
                const auto destination = nativeBox(selected->window.lock(), true);
                m_cameraTo.x = destination.x - selected->world.x;
                m_cameraTo.y = destination.y - selected->world.y;
            }
        }
        for (auto& state : m_windows) {
            const auto window = state.window.lock(); if (!valid(state)) continue;
            state.from = frame(state, &renderedCamera); state.to = nativeBox(window, true); state.start = Clock::now();
            state.original = window->m_workspace == monitor->m_activeWorkspace && !window->isHidden();
        }
        m_closing = true; m_started = m_cameraStarted = Clock::now();
        m_timer->updateTimeout(std::chrono::milliseconds(1));
    }

    Json status() const {
        Json result = {{"active", m_running && !m_closing}, {"closing", m_closing}, {"renderer", "native"}, {"frames", Json::array()}};
        result["blurBufferBytes"] = m_blur.bytes();
        if (!m_running) return result;
        const auto cam = currentCamera();
        result["camera"] = {{"x", cam.x}, {"y", cam.y}, {"zoom", cam.zoom}};
        result["progress"] = phase();
        result["wallpaper"] = m_wallpaper;
        result["backgroundBlurred"] = m_background && !m_backgroundDirty;
        result["backgroundBlur"] = "gaussian";
        result["backgroundRenders"] = m_backgroundRenders;
        result["syntheticFrames"] = m_syntheticFrames;
        result["menu"] = m_menuId ? encode(m_menu) : Json(nullptr);
        result["cardProgress"] = cardProgress();
        result["liquidFrames"] = m_liquidFrames;
        result["flights"] = std::ranges::count_if(m_windows,[this](const auto& w){ return progress(w.flight)<1; });
        result["backgroundError"] = m_blur.error();
        result["rows"] = Json::array();
        result["closingWindows"] = Json::array();
        for (const auto& closed : m_closed) {
            auto rect = encode(closedFrame(closed, cam)); rect["address"] = closed.address;
            rect["alpha"] = closedAlpha(closed); rect["hasContent"] = static_cast<bool>(closed.snapshot);
            result["closingWindows"].push_back(rect);
        }
        for (const auto& row : m_rows) { auto rect = encode(row.world); rect["workspace"] = row.workspace; result["rows"].push_back(rect); }
        for (const auto& window : m_windows) if (valid(window)) {
            auto rect = encode(frame(window, &cam)); rect["address"] = window.address;
            rect["visual"] = encode(visualFrame(window, &cam));
            rect["hasContent"] = window.window->wlSurface() && window.window->wlSurface()->resource() && window.window->wlSurface()->resource()->m_current.texture;
            result["frames"].push_back(rect);
        }
        return result;
    }

#ifdef HICS_RENDER_CONTEXT
    void render(Render::CRenderContext& ctx, Render::IHyprRenderer* renderer, PHLMONITOR monitor, const Time::steady_tp& now) {
        sceneFrame = &ctx;
#else
    void render(Render::IHyprRenderer* renderer, PHLMONITOR monitor, const Time::steady_tp& now) {
#endif
        HICS_SCENE_DATA(renderer).noSimplify = true;
        const auto renderCamera = currentCamera();
        if (m_dragActive && m_dragMoved) {
            const double dt = std::clamp(std::chrono::duration<double>(Clock::now()-m_dragRendered).count(), 0.0, .05);
            const double follow = m_dragSmoothing > 0 ? 1-std::exp(-dt/m_dragSmoothing) : 1;
            m_dragDrawn += (m_dragCurrent-m_dragDrawn)*follow;
            m_shrinkTarget = 0;
            for (const auto& card : m_desktops)
                if (card.workspace > 0 && cardBounds(card).containsPoint(m_dragCurrent-monitor->m_position)) m_shrinkTarget = 1;
            m_shrink += (m_shrinkTarget-m_shrink)*(m_reduced ? 1 : 1-std::exp(-dt/.055));
            m_dragRendered = Clock::now();
        }
        watchBackground(monitor);
#ifdef HICS_RENDER_CONTEXT
        renderBackground(renderer, ctx, monitor);
        const auto layers = [&](int layer) {
            for (const auto& weak : monitor->m_layerSurfaceLayers[layer]) renderLayer(renderer, ctx, weak.lock(), monitor, now, false, false, false);
        };
#else
        renderBackground(renderer, monitor);
        const auto layers = [&](int layer) {
            for (const auto& weak : monitor->m_layerSurfaceLayers[layer]) renderLayer(renderer, weak.lock(), monitor, now, false, false);
        };
#endif
        // One full-screen wallpaper joins every workspace seamlessly. Only the
        // windows belong to the ribbon; there are no separate wallpaper cards.
        layers(ZWLR_LAYER_SHELL_V1_LAYER_BACKGROUND);
#ifdef HICS_RENDER_CONTEXT
        HICS_ADD_PASS(renderer, makeUnique<BackgroundPass>([this](Render::CRenderContext&) { return backgroundPass(); }));
#else
        HICS_ADD_PASS(renderer, makeUnique<BackgroundPass>([this] { return backgroundPass(); }));
#endif
        layers(ZWLR_LAYER_SHELL_V1_LAYER_BOTTOM);
        std::erase_if(m_closed, [&](const auto& w) { return closedAlpha(w) <= 0; });
        // Preserve native stacking order during the transition. Grid windows
        // do not overlap once settled, and tiled columns share one camera.
        if (acceptsInput() && (m_stacking || (m_dragActive && m_dragMoved))) {
            const auto pointer = g_pInputManager->getMouseCoordsInternal() - monitor->m_position;
            for (const auto& row : m_rows) {
                const auto area = project(row.world, &renderCamera);
                auto colour = m_colour;
                colour.a = phase() * ((m_dragMoved && area.containsPoint(pointer)) ? .85f : .18f);
                CBorderPassElement::SBorderData border;
                border.box = area.copy().scale(monitor->m_scale);
                border.grad1 = Config::CGradientValueData(colour);
                border.borderSize = m_dragMoved && area.containsPoint(pointer) ? 3 : 1;
                border.round = std::round(18 * monitor->m_scale);
                border.roundingPower = 2;
                HICS_ADD_PASS(renderer, makeUnique<CBorderPassElement>(border));
            }
        }
        size_t zIndex = 0, closedIndex = 0;
        const Window* draggedState = nullptr;
        std::string targetAddress = "";
        if (m_dragActive && m_dragMoved) {
            const auto local = m_dragCurrent - monitor->m_position;
            const auto& order = Desktop::windowState()->windows();
            for (auto it = order.rbegin(); it != order.rend(); ++it) {
                const auto* state = stateFor(*it);
                if (!state || state->address == m_dragAddress) continue;
                if (visualFrame(*state).containsPoint(local)) {
                    targetAddress = state->address;
                    break;
                }
            }
        }
        std::vector<const Window*> previews;
        previews.reserve(m_windows.size());
        for (const auto& real : Desktop::windowState()->windows()) {
            while (closedIndex < m_closed.size() && m_closed[closedIndex].zIndex <= zIndex)
                closedPass(renderer, m_closed[closedIndex++], renderCamera, monitor);
            ++zIndex;
            const auto* state = stateFor(real);
            if (!state) continue;
            if (pendingLanding(*state) || (!m_closing && progress(state->flight)<.55)) continue;
            if (state->preview.w > 0 && state->preview.h > 0 && !(m_dragActive && m_dragMoved && state->address==m_dragAddress))
                previews.push_back(state);
            if (m_dragActive && m_dragMoved && state->address == m_dragAddress) {
                draggedState = state;
                continue;
            }
            auto destination = frame(*state, &renderCamera), source = nativeBox(real, false);
            if (destination.x+destination.w < 0 || destination.y+destination.h < 0 || destination.x > monitor->m_size.x || destination.y > monitor->m_size.y) continue;
            const double scale = destination.w / std::max(1.0, source.w);
            const auto wsOffset = real->m_workspace && !hics::window::pinned(real) ? real->m_workspace->m_renderOffset->value() : Vector2D{};
            hints(renderer, scale, destination.pos() - (source.pos()+wsOffset)*scale, monitor);
            const float opacity = m_closing && !state->original ? 1-phase() : m_stacking && !state->original ? phase() : 1;
            const auto reveal = progress(state->flight);
            windowPass(renderer, real, monitor, now, opacity * std::clamp((reveal-.55)/.45,0.,1.));
            hints(renderer, 1, {}, monitor);
            if (state->address == targetAddress && acceptsInput())
                targetOutline(renderer, *state, renderCamera, monitor);
            else if (state->address == m_selected && acceptsInput())
                outline(renderer, *state, renderCamera, monitor);
        }
        while (closedIndex < m_closed.size()) closedPass(renderer, m_closed[closedIndex++], renderCamera, monitor);
        if (draggedState && acceptsInput() && m_shrink < .001) {
            const auto real = draggedState->window.lock();
            if (real) {
                auto destination = m_dragFrame, source = nativeBox(real, false);
                destination.x += (m_dragDrawn.x - m_dragStart.x);
                destination.y += (m_dragDrawn.y - m_dragStart.y);
                const double scale = destination.w / std::max(1.0, source.w);
                const auto wsOffset = real->m_workspace && !hics::window::pinned(real) ? real->m_workspace->m_renderOffset->value() : Vector2D{};
                hints(renderer, scale, destination.pos() - (source.pos()+wsOffset)*scale, monitor);
                windowPass(renderer, real, monitor, now, 0.95f);
                hints(renderer, 1, {}, monitor);
                outline(renderer, *draggedState, renderCamera, monitor);
            }
        }
        layers(ZWLR_LAYER_SHELL_V1_LAYER_TOP);
        if (!m_desktops.empty()) {
            const float alpha = m_closing ? 1 - phase() : phase();
            const auto tile = [&](CBox area, CHyprColor color, double rounding) {
                CRectPassElement::SRectData rect;
                rect.box = area.scale(monitor->m_scale);
                color.a *= alpha;
                rect.color = color;
                rect.round = std::round(rounding * monitor->m_scale);
                HICS_ADD_PASS(renderer, makeUnique<CRectPassElement>(rect));
            };
            const auto button = [&](CBox b, bool close) {
                const Vector2D center{b.x+b.w/2,b.y+b.h/2};
                tile(b, m_surface, b.w/2);
                const auto ink = close ? m_danger : m_ink;
                const double r = b.w*.22;
                for (double angle : {0., 1.57079632679}) {
                    CBox line{center.x-r,center.y-1,2*r,2};
                    line.rot = angle + (close ? .78539816339 : 0.);
                    tile(line, ink, 1);
                }
            };
            if (!m_dragActive && !m_cardPress)
                for (const auto& state : m_windows) if (!pendingLanding(state) && progress(state.flight)>.9 && valid(state)) {
                    const auto b = closeBounds(state);
                    if (b.w > 5 && b.x+b.w > 0 && b.y+b.h > 0 && b.x < monitor->m_size.x && b.y < monitor->m_size.y)
                        button(b,true);
                }
            if (const auto plus=addBounds(); plus.w>4) button(plus,false);
            const auto texture = [&](const auto& resource,CBox area,double radius=0.,double opacity=1.) {
                if (!resource || !resource->m_current.texture || area.w<1 || area.h<1) return;
                CTexPassElement::SRenderData tex;
                tex.tex = resource->m_current.texture;
                tex.box = area.scale(monitor->m_scale);
                tex.round = std::round(radius*monitor->m_scale);
                tex.a = alpha*opacity;
                HICS_ADD_PASS(renderer, makeUnique<CTexPassElement>(tex));
            };
            const double t = cardProgress();
            CBox fading;
            bool joined=false;
            if (t<1 && m_anchor && !m_cardPress) {
                const auto anchor=std::ranges::find(m_desktops,m_anchor,&Row::workspace);
                const auto arriving=std::ranges::find(m_desktops,m_entering,&Row::workspace);
                if (anchor!=m_desktops.end() && (m_leaving.workspace || arriving!=m_desktops.end())) {
                    const auto a=cardBounds(*anchor);
                    const auto u=m_leaving.workspace ? 1-t : t;
                    const auto goal=m_leaving.workspace ? m_leaving.world : arriving->world;
                    const auto b=lobe(a,goal,u);
                    if (m_leaving.workspace) fading=b;
                    const double span=std::max(goal.w,anchor->world.w);
                    const double height=std::max(goal.h,anchor->world.h);
                    const auto center=(a.pos()+a.size()*.5+b.pos()+b.size()*.5)*.5;
                    const CBox bounds{center.x-span*1.42,center.y-height*.76,span*2.84,height*1.52};
                    if (std::abs(a.y-goal.y)<height*.5 && m_liquid.prepare()) {
                        joined=true;
                        const auto pass=[this,a,b,bounds,u,alpha,scale=monitor->m_scale](
#ifdef HICS_HYPRLAND_057
                            Render::CRenderContext& ctx
#endif
                        ){
                            std::vector<UP<IPassElement>> output;
                            SP<Render::ITexture> wallpaper;
                            for (const auto& weak:m_backgroundSources)
                                if (auto surface=weak.lock(); surface && surface->m_current.texture && surface->m_current.texture->m_type!=Render::TEXTURE_EXTERNAL)
                                    wallpaper=surface->m_current.texture;
                            if (!wallpaper && m_background) wallpaper=m_background->getTexture();
                            CTexPassElement::SRenderData tex;
                            tex.tex=m_liquid.render(
#ifdef HICS_HYPRLAND_057
                                ctx,ctx.m_data.currentFB,
#else
                                g_pHyprRenderer->m_renderData.currentFB,
#endif
                                wallpaper,bounds,scale,a,b,u,m_colour,m_anchor==m_workspace,m_entering==m_workspace);
                            if (tex.tex) {
                                ++m_liquidFrames;
                                tex.box=bounds.copy().scale(scale);
                                tex.a=alpha;
                                output.push_back(makeUnique<CTexPassElement>(tex));
                            } else {
                                for (auto box:{a,b}) {
                                    CRectPassElement::SRectData rect;
                                    rect.box=box.scale(scale); rect.color=m_colour; rect.round=10*scale;
                                    output.push_back(makeUnique<CRectPassElement>(rect));
                                }
                            }
                            return output;
                        };
                        HICS_ADD_PASS(renderer,makeUnique<BackgroundPass>(pass));
                    }
                }
            } else m_liquid.release();
            const auto drawCard = [&](const Row& desktop,CBox area,double round) {
                const bool selected = (m_cardPress && desktop.workspace == m_cardPress) || desktop.workspace == m_workspace || (m_dragActive && m_shrinkTarget && area.containsPoint(m_dragCurrent-monitor->m_position));
                const bool liquid=joined && (desktop.workspace==m_anchor || desktop.workspace==m_entering || desktop.workspace==m_leaving.workspace);
                if (!liquid) {
                    tile(area,selected ? m_colour : m_outline,round);
                    auto inside=area.copy().expand(selected ? -3 : -1);
                    tile(inside,m_surface,round-1);
                    for (const auto& weak : m_backgroundSources) texture(weak.lock(),inside,round-1);
                }
                for (const auto* state : previews) {
                    if (state->workspace!=desktop.workspace || progress(state->flight)<1 || !valid(*state)) continue;
                    const auto surface=state->window.lock()->wlSurface();
                    if (surface) {
                        const auto extra=liquid && desktop.workspace!=m_anchor ? std::sin(t*3.14159265)*area.h*.11 : 0.;
                        texture(surface->resource(),mappedPreview(state->preview,desktop.world,area.copy().expand(-extra)),extra);
                    }
                }
            };
            if (fading.w>0) drawCard(m_leaving,fading,10+smooth(t)*std::max(0.,fading.h/2-10));
            const auto paint=[&](const Row& card){
                const auto area=cardBounds(card);
                drawCard(card,area,10+(card.workspace==m_entering ? (1-smooth(t))*std::max(0.,area.h/2-10) : 0));
            };
            for (const auto& card : m_desktops) if (card.workspace!=m_cardPress) paint(card);
            if (m_cardPress) for (const auto& card : m_desktops) if (card.workspace==m_cardPress) paint(card);
            for (const auto& state : m_windows) {
                const bool dragging = &state==draggedState && m_shrink>=.001;
                const bool pending = pendingLanding(state);
                const double p=progress(state.flight);
                if ((!dragging && !pending && p>=1) || !valid(state)) continue;
                const auto surface=state.window.lock()->wlSurface();
                if (!surface) continue;
                if (dragging || pending) {
                    texture(surface->resource(),dragging ? draggedBox() : m_landFrom,5);
                    continue;
                }
                auto card=std::ranges::find(m_desktops,state.workspace,&Row::workspace);
                if (card==m_desktops.end()) continue;
                const auto area=cardBounds(*card);
                const bool hidden=state.preview.w<=0;
                auto dest=hidden ? area.copy().expand(-8) : mappedPreview(state.preview,card->world,area);
                const double u=smooth((p-state.delay)/(1-state.delay));
                auto b=mix(state.flightFrom,dest,u);
                const auto lift=std::sin(3.14159265*u);
                const auto squeeze=lift*std::min(b.w,b.h)*.09;
                b.expand(-squeeze);
                b.y-=lift*std::min(20.,area.h*.22);
                const auto radius=4*(1-u);
                texture(surface->resource(),b,radius,hidden ? 1-u : 1.);
            }
            if (m_menuId) {
                tile(m_menu.copy().expand(2),m_colour,19);
                tile(m_menu,m_surface,17);
                for (int i=0;i<(m_mergeId ? 2 : 1);++i) {
                    CBox line{m_menu.x+6,m_menu.y+6+i*42,m_menu.w-12,42};
                    if (i==m_hover) tile(line,m_highlight,12);
                    if (!m_labels[i]) m_labels[i]=renderer->renderText(m_text[i],i ? m_danger : m_ink,
                        std::round(15*monitor->m_scale),false,"",int((line.w-24)*monitor->m_scale));
                    if (!m_labels[i]) continue;
                    CTexPassElement::SRenderData tex;
                    tex.tex=m_labels[i];
                    tex.box={Vector2D{line.x+12,line.y+21}*monitor->m_scale-Vector2D{0.,tex.tex->m_size.y/2},tex.tex->m_size};
                    tex.a=alpha;
                    HICS_ADD_PASS(renderer,makeUnique<CTexPassElement>(tex));
                }
            }
        }
        layers(ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY);
    }

  private:
    static bool valid(const Window& state) {
        return state.window && Desktop::View::validMapped(state.window) && hics::window::stableID(state.window) == state.stableId;
    }
    const Window* stateFor(const PHLWINDOW& window) const {
        if (!Desktop::View::validMapped(window)) return nullptr;
        const auto it = m_windowIndex.find(hics::window::stableID(window));
        if (it == m_windowIndex.end()) return nullptr;
        const auto& state = m_windows[it->second];
        return state.window == window ? &state : nullptr;
    }
    static bool sameBox(CBox a, CBox b) { return std::abs(a.x-b.x)<.5 && std::abs(a.y-b.y)<.5 && std::abs(a.w-b.w)<.5 && std::abs(a.h-b.h)<.5; }
    bool m_launcher=false;
    std::set<uint32_t> m_drawerButtons;
    bool drawerFocused() const {
        const auto monitor=m_monitor.lock();
        const auto focused=g_pSeatManager->m_state.keyboardFocus.lock();
        if (!monitor || !focused) return false;
        for (const auto& ref : monitor->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY]) {
            const auto layer=ref.lock();
            if (layer && layer->m_namespace=="hyprstack-drawers" && layer->wlSurface() && layer->wlSurface()->resource()==focused) return true;
        }
        return false;
    }
    bool drawerAt(Vector2D point) const {
        if (m_cardPress || m_dragActive || m_menuId) return false;
        const auto monitor=m_monitor.lock();
        if (!monitor) return false;
        PHLLS layer;
        Vector2D local;
        // Use the Wayland mask, including the raised portion of a magnified icon.
        return Desktop::viewState()->hitTest().layerSurfaceAt(point,&monitor->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY],&local,&layer)
            && layer && layer->m_namespace=="hyprstack-drawers";
    }
    bool acceptsInput() const { return m_running && !m_closing && !g_pSessionLockManager->isSessionLocked(); }
    bool contains(Vector2D point) const { const auto m=m_monitor.lock(); return m && CBox{m->m_position, m->m_size}.containsPoint(point); }
    static void dispatch(const std::string& action) {
        hics::keybinds::invokeDispatcher("global","hyprstack:"+action);
    }
    double phase() const { return ease(std::chrono::duration<double>(Clock::now()-m_started).count()/m_duration); }
    static double ease(double t) { t=std::clamp(t,0.0,1.0); return 1-std::pow(1-t,3); }
    Camera currentCamera() const { return mix(m_cameraFrom,m_cameraTo,ease(std::chrono::duration<double>(Clock::now()-m_cameraStarted).count()/m_duration)); }
    CBox project(CBox b, const Camera* fixed = nullptr) const { const auto c=fixed ? *fixed : currentCamera(); return {{c.x+b.x*c.zoom,c.y+b.y*c.zoom}, b.size()*c.zoom}; }
    CBox worldFrame(const Window& w) const { return mix(w.worldFrom,w.world,ease(std::chrono::duration<double>(Clock::now()-w.worldStart).count()/m_duration)); }
    CBox frame(const Window& w, const Camera* fixed = nullptr) const {
        // Tiling keeps one rigid world during both entry and exit. Sending
        // every hidden workspace to its native (same-screen) rectangle on exit
        // made those windows cross the selected row and flash over it.
        return m_stacking ? mix(w.from,w.to,ease(std::chrono::duration<double>(Clock::now()-w.start).count()/m_duration)) : project(worldFrame(w), fixed);
    }
    static float closedAlpha(const ClosedWindow& w) {
        const double t = std::clamp(std::chrono::duration<double>(Clock::now()-w.start).count()/.2,0.0,1.0);
        return 1-t*t*(3-2*t);
    }
    CBox closedFrame(const ClosedWindow& w, const Camera& cam) const {
        if (m_stacking) return w.frame;
        const double scale = cam.zoom / w.camera.zoom;
        return {w.frame.pos()*scale + Vector2D{cam.x-w.camera.x*scale,cam.y-w.camera.y*scale},w.frame.size()*scale};
    }
    void closedPass(Render::IHyprRenderer* r, const ClosedWindow& w, const Camera& cam, PHLMONITOR monitor) const {
        CTexPassElement::SRenderData data;
        data.tex = w.snapshot->getTexture();
#ifndef HICS_RENDER_CONTEXT
        data.flipEndFrame = true;
#endif
        data.a = closedAlpha(w);
        const double scale = m_stacking ? 1 : cam.zoom / w.camera.zoom;
        data.box = CBox{{},monitor->m_transformedSize}.scale(scale);
        if (!m_stacking) data.box.translate(Vector2D{cam.x-w.camera.x*scale,cam.y-w.camera.y*scale}*monitor->m_scale);
        HICS_ADD_PASS(r, makeUnique<CTexPassElement>(data));
    }
    void captureClosingWindow(PHLWINDOW window) {
        const auto monitor = m_monitor.lock();
        if (!m_running || m_closing || !monitor || g_pSessionLockManager->isSessionLocked()) return;
        const auto* state = stateFor(window);
        if (!state || !window->wlSurface() || !window->wlSurface()->resource()) return;
        const auto cam = currentCamera();
        const auto source = nativeBox(window, false), destination = frame(*state, &cam);
        if (destination.intersection(CBox{{},monitor->m_size}).empty()) return;
        auto* r = g_pHyprRenderer.get();
        auto snapshot = r->createFB("Overview closing window");
        if (!snapshot || !snapshot->alloc(monitor->m_pixelSize.x,monitor->m_pixelSize.y,DRM_FORMAT_ABGR16161616F)) return;
        snapshot->setImageDescription(monitor->workBufferImageDescription());
        CRegion damage{CBox{{},monitor->m_transformedSize}};
        if (!r->beginFullFakeRender(monitor,damage,snapshot)) return;
#ifdef HICS_RENDER_CONTEXT
        // The snapshot render owns its own context; use it explicitly.
        activePassContext = &r->context();
        r->draw(r->context(), CClearPassElement::SClearData{CHyprColor(0,0,0,0)}, damage);
        r->startRenderPass(r->context());
#else
        const bool oldSnapshot = r->m_bRenderingSnapshot;
        r->m_bRenderingSnapshot = true;
        r->draw(CClearPassElement::SClearData{CHyprColor(0,0,0,0)});
        r->startRenderPass();
#endif
        const auto wsOffset = window->m_workspace && !hics::window::pinned(window) ? window->m_workspace->m_renderOffset->value() : Vector2D{};
        const double scale = destination.w / std::max(1.0,source.w);
        hints(r,scale,destination.pos()-(source.pos()+wsOffset)*scale,monitor);
        windowPass(r,window,monitor,Time::steadyNow(),1);
        hints(r,1,{},monitor);
#ifdef HICS_RENDER_CONTEXT
        r->endRender();
        activePassContext = nullptr;
#else
        r->endRender(); r->m_bRenderingSnapshot = oldSnapshot;
#endif
        const auto& windows = Desktop::windowState()->windows();
        const auto position = std::ranges::find(windows,window);
        m_closed.push_back({state->address,snapshot,destination,cam,Clock::now(),static_cast<size_t>(std::distance(windows.begin(),position))});
        std::ranges::stable_sort(m_closed,{},&ClosedWindow::zIndex);
        g_pHyprRenderer->damageMonitor(monitor);
    }
    CBox visualFrame(const Window& state, const Camera* fixed = nullptr) const {
        auto result = frame(state, fixed);
        const auto window = state.window.lock();
        const auto source = nativeBox(window, false);
        const double scale = result.w / std::max(1.0, source.w);
        const auto extents = window->getWindowExtentsUnified(Desktop::View::INPUT_EXTENTS | Desktop::View::RESERVED_EXTENTS);
        result.addExtents({extents.topLeft * scale, extents.bottomRight * scale});
        return result;
    }
    CBox nativeBox(PHLWINDOW w, bool goal) const {
        const auto monitor=m_monitor.lock();
        return { (goal ? w->positionAnimation()->goal() : w->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT)) + hics::window::floatingOffset(w) - monitor->m_position,
            goal ? w->sizeAnimation()->goal() : w->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT) };
    }
    static void hints(Render::IHyprRenderer* r, double scale, Vector2D translation, PHLMONITOR monitor) {
        Render::SRenderModifData transform;
        if (std::abs(scale-1) > .00001) transform.modifs.emplace_back(Render::SRenderModifData::RMOD_TYPE_SCALE, static_cast<float>(scale));
        if (translation != Vector2D{}) transform.modifs.emplace_back(Render::SRenderModifData::RMOD_TYPE_TRANSLATE, translation*monitor->m_scale);
        HICS_ADD_PASS(r, makeUnique<CRendererHintsPassElement>(CRendererHintsPassElement::SData{transform}));
    }
    void watchBackground(PHLMONITOR monitor) {
        std::vector<SP<CWLSurfaceResource>> sources;
        for (const auto& weak : monitor->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_BACKGROUND]) {
            const auto layer = weak.lock();
            if (!layer || !Desktop::View::validMapped(layer) || !layer->wlSurface()) continue;
            const auto surface = layer->wlSurface()->resource();
            if (surface) sources.push_back(surface);
        }
        if (sources.size() == m_backgroundSources.size() && std::equal(sources.begin(), sources.end(), m_backgroundSources.begin(),
            [](const auto& a, const auto& b) { return a == b.lock(); })) return;
        m_backgroundCommits.clear(); m_backgroundSources.clear();
        m_backgroundDirty = true;
        for (const auto& surface : sources) {
            m_backgroundSources.push_back(surface);
            m_backgroundCommits.push_back(surface->m_events.commit.listen([this] {
                m_backgroundDirty = true;
                if (m_running) if (const auto monitor = m_monitor.lock()) g_pHyprRenderer->damageMonitor(monitor);
            }));
        }
    }
    std::vector<UP<IPassElement>> backgroundPass() {
        std::vector<UP<IPassElement>> elements;
        const auto monitor = m_monitor.lock();
        if (!m_running || !monitor) return elements;
        auto* r = g_pHyprRenderer.get();
        const auto target = HICS_SCENE_DATA(r).currentFB;
        if (!target) return elements;
        const CBox canvas{{}, monitor->m_transformedSize};
        if (!m_background || m_backgroundMonitor != monitor || m_backgroundScale != monitor->m_scale ||
            m_backgroundTransform != static_cast<int>(monitor->m_transform) || m_backgroundSourceSize != target->m_size ||
            m_backgroundDescription != target->imageDescription()) m_backgroundDirty = true;
        if (m_backgroundDirty) {
#ifdef HICS_RENDER_CONTEXT
            m_background = m_blur.render(*sceneFrame, target, 48.0 * monitor->m_scale);
#else
            m_background = m_blur.render(target, 48.0 * monitor->m_scale);
#endif
            if (!m_background) return elements;
            m_backgroundDirty = false;
            m_backgroundSourceSize = target->m_size; m_backgroundDescription = target->imageDescription();
            m_backgroundMonitor = monitor; m_backgroundScale = monitor->m_scale;
            m_backgroundTransform = static_cast<int>(monitor->m_transform);
            ++m_backgroundRenders;
        }
        CTexPassElement::SRenderData texture;
        texture.tex = m_background->getTexture(); texture.box = canvas;
        // The Gaussian preserves raw framebuffer coordinates. Undo the output
        // rotation when sampling it back through the compositor's projection.
        texture.tex->m_transform = Math::wlTransformToHyprutils(Math::invertTransform(monitor->m_transform));
        texture.a = m_closing ? 1-phase() : phase();
        elements.push_back(makeUnique<CTexPassElement>(texture));
        return elements;
    }
    void targetOutline(Render::IHyprRenderer* r, const Window& state, const Camera& cam, PHLMONITOR monitor) const {
        const auto window = state.window.lock();
        auto b = visualFrame(state, &cam);
        const double scale = frame(state, &cam).w / std::max(1.0, nativeBox(window, false).w);
        auto colour = m_colour; colour.a = 0.95f;
        CBorderPassElement::SBorderData border;
        border.box = b.copy().scale(monitor->m_scale);
        border.grad1 = Config::CGradientValueData(colour);
        border.borderSize = 4;
        border.round = std::round(std::max(12.0, static_cast<double>(hics::window::rounding(window))) * scale * monitor->m_scale);
        border.roundingPower = hics::window::roundingPower(window);
        HICS_ADD_PASS(r, makeUnique<CBorderPassElement>(border));
    }
    void outline(Render::IHyprRenderer* r, const Window& state, const Camera& cam, PHLMONITOR monitor) const {
        const auto window = state.window.lock();
        auto b = visualFrame(state, &cam);
        if (m_dragActive && m_dragMoved && state.address == m_dragAddress) {
            b = m_dragFrame;
            b.x += (m_dragDrawn.x - m_dragStart.x);
            b.y += (m_dragDrawn.y - m_dragStart.y);
        }
        const double scale = frame(state, &cam).w / std::max(1.0, nativeBox(window, false).w);
        const double p = m_stacking ? phase() : std::clamp((1-currentCamera().zoom)/.6,0.0,1.0);
        auto colour=m_colour; colour.a=static_cast<float>(p*.8);
        CBorderPassElement::SBorderData border;
        border.box = b.copy().scale(monitor->m_scale);
        border.grad1 = Config::CGradientValueData(colour);
        border.borderSize = 2;
        border.round = std::round(std::max(12.0, static_cast<double>(hics::window::rounding(window))) * scale * monitor->m_scale);
        border.roundingPower = hics::window::roundingPower(window);
        HICS_ADD_PASS(r, makeUnique<CBorderPassElement>(border));
    }
    static void windowPass(Render::IHyprRenderer* r, PHLWINDOW window, PHLMONITOR monitor, const Time::steady_tp& now, float opacity) {
        const auto surface=window->wlSurface(); if (!surface || !surface->resource()) return;
        const auto offset=window->m_workspace && !hics::window::pinned(window) ? window->m_workspace->m_renderOffset->value() : Vector2D{};
        CSurfacePassElement::SRenderData data{monitor,now};
        data.pos=window->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT)+hics::window::floatingOffset(window)+offset;
        const auto size=window->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
        data.w=std::max(1.0,size.x); data.h=std::max(1.0,size.y); data.pWindow=window;
        data.alpha=hics::window::activeAlphaValue(window); data.fadeAlpha=opacity;
        data.dontRound=false; data.rounding=std::round(hics::window::rounding(window)*monitor->m_scale); data.roundingPower=hics::window::roundingPower(window);
        // Overview opacity is independent of hidden-workspace/fullscreen alpha.
        // Keep actual subsurfaces, native CSD geometry and compositor decorations.
        HICS_SCENE_DATA(r).currentWindow=window;
        // Decorations read native animated geometry during this stage too.
        #ifdef HICS_RENDER_CONTEXT
        Event::bus()->m_events.render.stage.emit(Event::SRenderStageEvent{.stage = RENDER_PRE_WINDOW});
#else
        Event::bus()->m_events.render.stage.emit(RENDER_PRE_WINDOW);
#endif
        g_pDecorationPositioner->onWindowUpdate(window);
        const bool decorate=!hics::window::suggestsNoBorder(window);
        if (decorate) for (const auto& deco:hics::window::decorations(window))
            if (deco->getDecorationLayer()==DECORATION_LAYER_BOTTOM || deco->getDecorationLayer()==DECORATION_LAYER_UNDER) {
#ifdef HICS_RENDER_CONTEXT
                deco->draw(*sceneFrame, monitor, opacity, window->presentation().renderPresentation());
#else
                deco->draw(monitor, opacity);
#endif
            }
        surface->resource()->breadthfirst([&](SP<CWLSurfaceResource> child,const Vector2D& local,void*) {
            if (!child->m_current.texture || child->m_current.size.x<1 || child->m_current.size.y<1) return;
            data.surface=child; data.texture=child->m_current.texture; data.localPos=local; data.mainSurface=child==surface->resource();
            HICS_ADD_PASS(r, makeUnique<CSurfacePassElement>(data));
            child->frame(now);
        },nullptr);
        if (decorate) for (const auto& deco:hics::window::decorations(window))
            if (deco->getDecorationLayer()==DECORATION_LAYER_OVER) {
#ifdef HICS_RENDER_CONTEXT
                deco->draw(*sceneFrame, monitor, opacity, window->presentation().renderPresentation());
#else
                deco->draw(monitor, opacity);
#endif
            }
#ifdef HICS_RENDER_CONTEXT
        Event::bus()->m_events.render.stage.emit(Event::SRenderStageEvent{.stage = RENDER_POST_WINDOW});
#else
        Event::bus()->m_events.render.stage.emit(RENDER_POST_WINDOW);
#endif
        HICS_SCENE_DATA(r).currentWindow.reset();
    }

    PHLMONITORREF m_monitor;
    bool m_running=false,m_closing=false,m_stacking=false,m_previousScanout=false;
    int64_t m_workspace=1,m_originalWorkspace=1;
    std::string m_selected;
    std::vector<Window> m_windows;
    std::unordered_map<uint64_t, size_t> m_windowIndex;
    std::vector<ClosedWindow> m_closed;
    CBox m_add;
    Json m_pendingClose = Json::array();
    int64_t m_cardPress = 0, m_cardTarget = 0, m_entering = 0;
    bool m_cardMoved = false;
    double m_cardOrigin = 0, m_cardSlot = 0;
    Vector2D m_cardStart, m_cardDelta;
    Clock::time_point m_cardStarted{},m_landStart{};
    int64_t m_menuId=0,m_mergeId=0,m_anchor=0,m_landId=0;
    int m_hover=-1;
    Row m_leaving{};
    CBox m_menu,m_landFrom;
    bool m_reduced=false;
    double m_shrink=0,m_shrinkTarget=0;
    std::string m_dragAddressAtDrop,m_text[2];
    SP<Render::ITexture> m_labels[2];
    int menuRow(Vector2D point) const {
        if (!m_menu.copy().expand(-6).containsPoint(point)) return -1;
        return point.y<m_menu.y+48 ? 0 : (m_mergeId ? 1 : -1);
    }
    void dismissMenu() {
        m_menuId=0;
        if (auto monitor=m_monitor.lock()) g_pHyprRenderer->damageMonitor(monitor);
    }
    double progress(Clock::time_point start) const {
        return std::clamp(std::chrono::duration<double>(Clock::now()-start).count()/m_duration,0.,1.);
    }
    static double smooth(double t) {
        t=std::clamp(t,0.,1.);
        return t*t*(3-2*t);
    }
    static CBox bud(CBox parent,CBox other) {
        const double r=parent.h*.16;
        auto center=parent.pos()+parent.size()*.5;
        center.x+=(other.x>=parent.x ? 1 : -1)*(parent.w*.5-r);
        return {center.x-r,center.y-r,2*r,2*r};
    }
    static CBox mappedPreview(CBox b,CBox source,CBox dest) {
        const double sx=dest.w/source.w, sy=dest.h/source.h;
        return {dest.x+(b.x-source.x)*sx,dest.y+(b.y-source.y)*sy,b.w*sx,b.h*sy};
    }
    CBox draggedBox() const {
        auto b=m_dragFrame.copy().translate(m_dragDrawn-m_dragStart);
        if (m_desktops.empty()) return b;
        const auto& card=m_desktops.front().world;
        const auto size=b.size()*std::min({1.,card.w*.75/b.w,card.h*.75/b.h});
        const auto monitor=m_monitor.lock();
        if (!monitor) return b;
        return mix(b,CBox{m_dragDrawn-monitor->m_position-size*.5,size},m_shrink);
    }
    LiquidCards m_liquid;
    uint64_t m_liquidFrames=0;
    double cardProgress() const {
        const auto duration=m_anchor ? std::clamp(m_duration*1.6,.36,.82) : m_duration;
        return std::clamp(std::chrono::duration<double>(Clock::now()-m_cardStarted).count()/duration,0.,1.);
    }
    static CBox lobe(CBox a,CBox goal,double u) {
        const auto seed=bud(a,goal);
        const auto dir=goal.x>=a.x ? 1. : -1.;
        // Lead with the centre of mass. Volume follows after the neck snaps.
        const auto move=smooth(u/.82);
        const auto grow=smooth((u-.08)/.92);
        const double recoil=std::sin(3.14159265*smooth((u-.62)/.38));
        auto center=seed.pos()+seed.size()*.5;
        center+=(goal.pos()+goal.size()*.5-center)*move;
        center.x+=dir*goal.h*.085*recoil;
        const auto size=Vector2D{std::lerp(seed.w,goal.w,grow)-goal.w*.04*recoil,
            std::lerp(seed.h,goal.h,smooth(u/.82))+goal.h*.045*recoil};
        return {center-size*.5,size};
    }
    void startCardMotion() {
        // Retarget from what is on screen, including a previous unfinished slide.
        for (auto& card : m_desktops) card.from = cardBounds(card);
        m_entering = m_anchor = 0;
        m_leaving = {};
        m_cardStarted = m_reduced ? Clock::time_point{} : Clock::now();
    }
    void updateCardDrag(Vector2D point, Vector2D local) {
        const auto delta = point - m_cardStart;
        if (!m_cardMoved && delta.size() < 8) return;
        m_cardMoved = true;
        m_cardDelta = {delta.x, 0.0};
        // Hit-test fixed slots, never the cards moving out of the way. Gaps
        // belong to the next slot in the direction of travel.
        int64_t target = 0;
        double slot = m_cardOrigin;
        for (const auto& card : m_desktops) {
            const auto& box = card.world;
            if (local.y < box.y-16 || local.y > box.y+box.h+16) continue;
            if (local.x < box.x-(delta.x>0 ? 10 : 0) || local.x > box.x+box.w+(delta.x<0 ? 10 : 0)) continue;
            target = card.workspace;
            slot = box.x;
            if (box.containsPoint(local) || target != m_cardPress) break;
        }
        if (target == m_cardTarget) return;
        startCardMotion();
        m_cardSlot = slot;
        m_cardTarget = target;
    }
    CBox cardBounds(const Row& card) const {
        auto area=card.world;
        if (m_cardPress && m_cardMoved) {
            if (card.workspace == m_cardPress) {
                area.translate(m_cardDelta);
                return area;
            }
            if (m_desktops.size() > 1) {
                const auto stride = m_desktops[1].world.x - m_desktops[0].world.x;
                if (area.x > m_cardOrigin && area.x <= m_cardSlot) area.x -= stride;
                else if (area.x < m_cardOrigin && area.x >= m_cardSlot) area.x += stride;
            }
        }
        const double t=cardProgress();
        if (t<1 && card.from.w>0) {
            area=mix(card.from,area,smooth(t));
            if (card.workspace==m_entering && m_anchor) {
                auto parent=std::ranges::find(m_desktops,m_anchor,&Row::workspace);
                if (parent!=m_desktops.end()) area=lobe(cardBounds(*parent),card.world,t);
            }
        }

        return area;
    }
    CBox addBounds() const {
        if (!m_leaving.workspace || m_add.w<=0) return m_add;
        const auto scale=smooth((cardProgress()-.65)/.35);
        return {m_add.pos()+m_add.size()*(.5*(1-scale)),m_add.size()*scale};
    }
    bool pendingLanding(const Window& state) const {
        return m_landId && state.address==m_dragAddressAtDrop && state.identity==m_dragIdentity && progress(m_landStart)<1;
    }
    CBox closeBounds(const Window& state) const {
        const auto area = visualFrame(state);
        const auto size = std::min({28., area.w, area.h});
        return {area.x + area.w - size, area.y, size, size};
    }
    std::vector<Row> m_rows, m_desktops;
    Camera m_home,m_cameraFrom,m_cameraTo;
    CHyprColor m_colour, m_surface, m_highlight, m_outline, m_ink, m_danger;
    std::string m_wallpaper;
    SP<Render::IFramebuffer> m_background;
    Vector2D m_backgroundSourceSize;
    NColorManagement::PImageDescription m_backgroundDescription;
    WallpaperBlur m_blur;
    uint64_t m_syntheticFrames = 0;
    bool m_animationPending = false;
    bool m_backgroundDirty = true;
    PHLMONITORREF m_backgroundMonitor;
    double m_backgroundScale = 0;
    int m_backgroundTransform = -1;
    uint64_t m_backgroundRenders = 0;
    std::vector<WP<CWLSurfaceResource>> m_backgroundSources;
    std::vector<CHyprSignalListener> m_backgroundCommits;
    Clock::time_point m_started,m_cameraStarted,m_heartbeat;
    double m_duration=.28;
    Json m_input=Json::object();
    std::set<uint32_t> m_keys,m_buttons;
    SP<CEventLoopTimer> m_timer;
    CHyprSignalListener m_key,m_move,m_button,m_axis,m_render,m_unmap,m_swipeBegin,m_swipeUpdate,m_swipeEnd;
#ifdef HICS_HYPRLAND_057
    CHyprSignalListener m_preChecks;
#endif
    bool m_swipeOwned = false;
    Vector2D m_swipeDelta;
    bool m_dragActive = false;
    bool m_dragMoved = false;
    std::string m_dragAddress, m_dragIdentity;
    CBox m_dragFrame;
    int64_t m_dragWorkspace = 0;
    Vector2D m_dragStart;
    Vector2D m_dragCurrent, m_dragDrawn;
    Clock::time_point m_dragRendered;
    double m_dragSmoothing = .035;
};
static UP<Scene> scene;
#ifdef HICS_HYPRLAND_057
using RectDraw = void (*)(Render::GL::CHyprOpenGLImpl*, Render::CRenderContext&, const CBox&, const CHyprColor&, Render::GL::CHyprOpenGLImpl::SRectRenderData);
#else
using RectDraw = void (*)(Render::GL::CHyprOpenGLImpl*, const CBox&, const CHyprColor&, Render::GL::CHyprOpenGLImpl::SRectRenderData);
#endif
#ifdef HICS_HYPRLAND_057
static void drawSceneRect(Render::GL::CHyprOpenGLImpl* renderer, Render::CRenderContext& ctx, const CBox& source, const CHyprColor& colour,
    Render::GL::CHyprOpenGLImpl::SRectRenderData data) {
#else
static void drawSceneRect(Render::GL::CHyprOpenGLImpl* renderer, const CBox& source, const CHyprColor& colour,
    Render::GL::CHyprOpenGLImpl::SRectRenderData data) {
#endif
#ifdef HICS_HYPRLAND_057
    auto& render = hics::render::data(ctx);
#else
    auto& render = hics::render::data();
#endif
    const auto original = reinterpret_cast<RectDraw>(rectHook->m_original);
    if (!scene || !scene->runningFor(render.pMonitor.lock()) || render.renderModif.modifs.empty()) {
#ifdef HICS_HYPRLAND_057
        original(renderer, ctx, source, colour, data); return;
#else
        original(renderer, source, colour, data); return;
#endif
    }
    // The pinned GL rectangle path transforms its geometry but leaves rounded
    // corner/stencil uniforms in source coordinates. A scaled titlebar then
    // disappears partly or entirely. Bake both into the same output space.
    auto transform = render.renderModif;
    const auto clip = render.clipBox;
    Hyprutils::Utils::CScopeGuard restore([&] { render.renderModif = transform; render.clipBox = clip; });
    auto destination = source;
    transform.applyToBox(destination);
    if (!render.clipBox.empty()) transform.applyToBox(render.clipBox);
    data.round = std::round(data.round * transform.combinedScale());
    data.damage = &render.damage;
    render.renderModif = {};
#ifdef HICS_HYPRLAND_057
    original(renderer, ctx, destination, colour, data);
#else
    original(renderer, destination, colour, data);
#endif
}
using TextureDraw = void (*)(Render::IElementRenderer*, WP<CTexPassElement>, const CRegion&);
static void drawSceneTexture(void* renderer, WP<CTexPassElement> element, const CRegion& damage, hics::render::Draw original) {
    auto& render = hics::render::data();
    if (!element || !scene || !scene->runningFor(render.pMonitor.lock()) || render.renderModif.modifs.empty()) {
        original(renderer, element, damage); return;
    }
    // drawSurface intersects damage with its *source* box before drawTex.
    // Offscreen scrolling columns consequently get clipped even though their
    // transformed box is visible. Bake the same camera into texture geometry
    // and clips, then draw against the real output damage. No client is resized.
    const auto saved = element->m_data;
    const auto transform = render.renderModif;
    const auto clip = render.clipBox;
    Hyprutils::Utils::CScopeGuard restore([&] {
        render.renderModif = transform;
        render.clipBox = clip;
        element->m_data = saved;
    });
    render.renderModif.applyToBox(element->m_data.box);
    if (element->m_data.surface && render.currentWindow)
        element->m_data.clipRegion = CRegion{element->m_data.box};
    else
        render.renderModif.applyToRegion(element->m_data.clipRegion);
    element->m_data.round = std::round(element->m_data.round * render.renderModif.combinedScale());
    element->m_data.damage = render.damage;
    if (!render.clipBox.empty()) render.renderModif.applyToBox(render.clipBox);
    render.renderModif = {};
    original(renderer, element, render.damage);
}
#ifdef HICS_RENDER_CONTEXT
static void renderScene(Render::IHyprRenderer* renderer, Render::CRenderContext& ctx, PHLMONITOR monitor, PHLWORKSPACE workspace,
    const Time::steady_tp& now, Render::eSceneMode mode, const Vector2D& translate, const float& scale) {
    hics::render::ContextScope renderContext{ctx};
    const auto previousPassContext = activePassContext;
    activePassContext = &ctx;
    if (!canvasSuspended && scene && scene->runningFor(monitor)) scene->render(ctx,renderer,monitor,now);
    else reinterpret_cast<WorkspaceRender>(renderHook->m_original)(renderer,ctx,monitor,workspace,now,mode,translate,scale);
    activePassContext = previousPassContext;
}
#else
static void renderScene(Render::IHyprRenderer* renderer, PHLMONITOR monitor, PHLWORKSPACE workspace,
    const Time::steady_tp& now, const Vector2D& translate, const float& scale) {
    if (!canvasSuspended && scene && scene->runningFor(monitor)) scene->render(renderer,monitor,now);
    else reinterpret_cast<WorkspaceRender>(renderHook->m_original)(renderer,monitor,workspace,now,translate,scale);
}
#endif
#ifdef HICS_RENDER_CONTEXT
static void renderSceneFadeouts(Render::IHyprRenderer* renderer, Render::CRenderContext& ctx, PHLMONITOR monitor, Desktop::eFadeoutPlane plane, PHLWORKSPACE workspace,
                                Render::eSceneMode mode) {
#else
static void renderSceneFadeouts(Render::IHyprRenderer* renderer, PHLMONITOR monitor, Desktop::eFadeoutPlane plane, PHLWORKSPACE workspace) {
#endif
    // Closing previews already own their last transformed frame. Rendering the
    // ordinary desktop fade too would flash a second image at native size.
    if (scene && scene->runningFor(monitor) && (plane == Desktop::FADEOUT_PLANE_WINDOW_TILED ||
        plane == Desktop::FADEOUT_PLANE_WINDOW_FLOATING || plane == Desktop::FADEOUT_PLANE_WINDOW_OVER_FULLSCREEN)) return;
#ifdef HICS_RENDER_CONTEXT
    reinterpret_cast<FadeoutRender>(fadeoutHook->m_original)(renderer,ctx,monitor,plane,workspace,mode);
#else
    reinterpret_cast<FadeoutRender>(fadeoutHook->m_original)(renderer,monitor,plane,workspace);
#endif
}
static int luaScene(lua_State* L) {
    const std::string action=luaL_checkstring(L,1);
    try {
        if (action=="show") {
            if (canvasSuspended) return luaL_error(L, "Overview renderer is suspended in canvas mode");
            scene->update(Json::parse(luaL_checkstring(L,2)));
        }
        else if (action=="close") scene->close(lua_toboolean(L,2));
        else if (action=="reset") scene->reset();
        else if (action=="heartbeat") scene->heartbeat();
#ifdef HICS_HYPRLAND_057
        else if (action=="launchToken") {
            const auto id=luaL_checkinteger(L,2);
            if (id<1 || id>INT32_MAX || !g_pTokenManager || g_pSessionLockManager->isSessionLocked())
                return luaL_error(L,"Invalid overview launch target");
            // Hyprland consumes this token at first map, even after overview
            // exit and after the shorter generic exec rule has expired.
            const auto token=g_pTokenManager->registerNewToken(
                Desktop::View::SInitialWorkspaceToken{{},Workspace::SWorkspaceNumberedID{id},std::to_string(id)},std::chrono::minutes(10));
            lua_pushlstring(L,token.data(),token.size());
            return 1;
        }
#endif
        else if (action=="status" || action=="input" || action=="geometry") {
            auto data=action=="status" ? scene->status() : action=="geometry" ? Scene::geometry() : scene->takeInput();
            if (action=="status") {
                const auto state = hics::render::diagnostics();
                data["textureDispatcher"] = {{"patches",state.patches},{"participants",state.participants},{"activePriority",state.activePriority}};
            }
            const auto value=data.dump();
            lua_pushlstring(L,value.data(),value.size()); return 1;
        }
        lua_pushboolean(L,true); return 1;
    } catch (const std::exception& e) { return luaL_error(L,"Hyprstack overview: %s",e.what()); }
}
// Switching modes changes dispatch state only; it never rewrites machine code.
static int luaOverviewHooks(lua_State* L) {
    const bool enable = lua_toboolean(L, 1);
    if (scene) scene->reset();
    canvasSuspended = !enable;
    g_canvasOwnsPointer = !enable;
    hics::render::enable(drawSceneTexture, enable);
    lua_pushboolean(L, true); return 1;
}
static void remove(HANDLE handle) {
    HyprstackTileFrame::remove(handle);
    hics::render::passes().removeAllOfType("HyprstackOverviewBackground");
    scene.reset();
    canvasSuspended = false;
    g_canvasOwnsPointer = false;
    HyprstackCamera::remove();
    if (fadeoutHook) HyprlandAPI::removeFunctionHook(handle,fadeoutHook);
    fadeoutHook=nullptr;
    if (rectHook) HyprlandAPI::removeFunctionHook(handle,rectHook);
    rectHook=nullptr;
    hics::render::detach(handle);
    if (renderHook) HyprlandAPI::removeFunctionHook(handle,renderHook);
    renderHook=nullptr;
}
static void install(HANDLE handle) {
    const auto function=[&](const char* name,const char* prefix) -> void* {
        const auto matches=HyprlandAPI::findFunctionsByName(handle,name);
        const auto found=std::ranges::find_if(matches,[&](const auto& f){return f.demangled.starts_with(prefix);});
        if (found==matches.end()) throw std::runtime_error(std::string("[hyprstack] Missing pinned overview function ")+name);
        return found->address;
    };
    try {
        renderLayer=reinterpret_cast<LayerRender>(function("renderLayer","Render::IHyprRenderer::renderLayer("));
        renderBackground=reinterpret_cast<BackgroundRender>(function("renderBackground","Render::IHyprRenderer::renderBackground("));
        renderHook=HyprlandAPI::createFunctionHook(handle,function("renderAllClientsForWorkspace","Render::IHyprRenderer::renderAllClientsForWorkspace("),reinterpret_cast<void*>(&renderScene));
        if (!renderHook || !renderHook->hook()) throw std::runtime_error("[hyprstack] Cannot hook the pinned overview renderer");
        if (!hics::render::attach(handle, drawSceneTexture, 10, true))
            throw std::runtime_error("hics: cannot attach shared texture dispatcher");
        rectHook=HyprlandAPI::createFunctionHook(handle,function("renderRect","Render::GL::CHyprOpenGLImpl::renderRect("),reinterpret_cast<void*>(&drawSceneRect));
        if (!rectHook || !rectHook->hook()) throw std::runtime_error("[hyprstack] Cannot hook overview decoration rounding");
        fadeoutHook=HyprlandAPI::createFunctionHook(handle,function("renderFadeouts","Render::IHyprRenderer::renderFadeouts("),reinterpret_cast<void*>(&renderSceneFadeouts));
        if (!fadeoutHook || !fadeoutHook->hook()) throw std::runtime_error("[hyprstack] Cannot hook overview window fadeouts");
        scene=makeUnique<Scene>();
        HyprstackCamera::install(handle);
        HyprstackTileFrame::install(handle);
        HyprlandAPI::addLuaFunction(handle,"hyprbars","overview_scene",luaScene);
        HyprlandAPI::addLuaFunction(handle,"hyprbars","overview_hooks",luaOverviewHooks);
    } catch (...) { remove(handle); throw; }
}
} // namespace HyprstackOverview

// The native titlebar's explicit scissor must use the same camera transform as
// its drawing primitives. This is evaluated when the render pass is executed.
bool hyprstackOverviewRendering(PHLMONITOR monitor) {
    return HyprstackOverview::scene && HyprstackOverview::scene->runningFor(monitor);
}
