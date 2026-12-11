#include "../../native/motion/task-animation.hpp"
#include "../../native/motion/drag-tilt.hpp"
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <cstdio>
static PHLWINDOWREF selected;
static SP<CEventLoopTimer> exercise;
static bool enabled() { return true; }
APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
 if (std::string(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash()) throw std::runtime_error("ABI mismatch");
 for (const auto& w : Desktop::windowState()->windows())
  if (w && w->metadata().appID() == "org.hics.TaskProbe") { selected = w; break; }
 const auto window = selected.lock();
 if (!window || !window->layoutTarget()) throw std::runtime_error("probe window missing");
 g_layoutManager->beginDragTarget(window->layoutTarget(), MBIND_MOVE);
 window->effects().transformers()->emplace<CStackDragTilt>(window, Vector2D{0,0}, enabled);
 exercise = makeShared<CEventLoopTimer>(std::chrono::milliseconds(40), [](SP<CEventLoopTimer> timer, void*) {
  if (const auto w=selected.lock()) if (auto* a=CStackDragTilt::find(w)) a->move({500,250});
  timer->updateTimeout(std::nullopt);
 }, nullptr);
 g_pEventLoopManager->addTimer(exercise);
 g_pHyprRenderer->damageWindow(window);
 return {"hics-drag-probe", "drag transform probe", "hics", "1"};
}
APICALL EXPORT void PLUGIN_EXIT(){
 if (exercise && g_pEventLoopManager) g_pEventLoopManager->removeTimer(exercise);
 exercise.reset();
 if (const auto w=selected.lock()) {
  if (auto* a=CStackDragTilt::find(w)) std::fprintf(stderr,"HICS_DRAG_PAINTS %d TILT %.6f %.6f\n",a->paints(),a->tiltX(),a->tiltY());
  CStackDragTilt::clear(w);
  if (g_layoutManager->dragController()->target()==w->layoutTarget()) g_layoutManager->endDragTarget();
 }
 selected.reset();
}
