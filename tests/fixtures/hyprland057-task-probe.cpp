#include "../../native/hyprbars/task-animation.hpp"
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <cstdio>
static PHLWINDOWREF selected;
APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
 if (std::string(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash()) throw std::runtime_error("ABI mismatch");
 for (const auto& w : Desktop::windowState()->windows()) {
   if (w && w->metadata().appID() == "org.hics.TaskProbe") { selected = w; break; }
 }
 const auto window = selected.lock();
 if (!window) throw std::runtime_error("probe window missing");
 const CBox source = window->getFullWindowBoundingBox();
 window->effects().transformers()->emplace<CTaskAnimation>(window, source, CBox{80,100,150,100}, 850);
 std::fprintf(stderr,"HICS_TASK_SOURCE %.0f %.0f %.0f %.0f\n", source.x,source.y,source.w,source.h);
 g_pHyprRenderer->damageWindow(window);
 return {"hics-task-probe", "task transform probe", "hics", "1"};
}
APICALL EXPORT void PLUGIN_EXIT(){ if (const auto w = selected.lock()) CTaskAnimation::clear(w); selected.reset(); }
