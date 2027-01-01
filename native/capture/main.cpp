#include "../hyprland-version.hpp"
// Complete requested window exports outside native output
// coordinates. Canvas windows remain mapped there while the camera shows them.
#include <algorithm>
#include <any>
#include <array>
#include <chrono>
#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <span>
#include <sstream>
#include <string>
#include <unordered_map>
#include <variant>
#include <vector>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include "private-access.hpp"
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/window/Window.hpp>
#define HICS_CAPTURE_RENDER_CONTEXT_API 1
#else
#include <hyprland/src/desktop/view/Window.hpp>
#endif
#include <hyprland/src/state/MonitorState.hpp>

namespace {
using namespace hics::capture;
HANDLE handle = nullptr;
CFunctionHook* exportHook = nullptr;

// Even a stale handle allocates a Wayland new_id. Use the compositor's
// failed-frame implementation so destruction also works after plugin unload.
void capture(CToplevelExportClient* client, uint32_t id, int32_t cursor, PHLWINDOW window) {
    if (window)
        return reinterpret_cast<decltype(&capture)>(exportHook->m_original)(client, id, cursor, window);
    const auto manager = client->*member(Manager{});
    auto resource = makeShared<CHyprlandToplevelExportFrameV1>(manager->client(), manager->version(), id);
    if (!resource->resource()) {
        manager->noMemory();
        return;
    }
    auto frame = makeShared<CToplevelExportFrame>(resource, WP<Screenshare::CScreenshareSession>{}, !!cursor);
    frame.get()->*member(FrameOwner{}) = client->*member(Owner{});
    frame.get()->*member(FrameSelf{}) = frame;
    (PROTO::toplevelExport.get()->*member(Frames{})).push_back(frame);
}

CFunctionHook* commitHook = nullptr;
#if HICS_CAPTURE_RENDER_CONTEXT_API
using Commit = void (*)(Screenshare::CScreenshareManager*, PHLMONITOR, bool);
void onCommit(Screenshare::CScreenshareManager* manager, PHLMONITOR monitor, bool copyFBPrepared) {
    reinterpret_cast<Commit>(commitHook->m_original)(manager, monitor, copyFBPrepared);
    // Upstream skips window capture until the output copy framebuffer exists.
    if (!copyFBPrepared) return;
#else
using Commit = void (*)(Screenshare::CScreenshareManager*, PHLMONITOR);
void onCommit(Screenshare::CScreenshareManager* manager, PHLMONITOR monitor) {
    reinterpret_cast<Commit>(commitHook->m_original)(manager, monitor);
#endif
    if (!monitor) return;
    // Native onOutputCommit already handled output/region exports and windows
    // intersecting the output. Only finish window frames its position guard
    // skipped. Frame::copy retains all native permission/no-screen-share checks.
    const auto pending = (manager->*member(Pending{}));
    for (const auto& weak : pending) {
        const auto frame = weak;
        if (!frame || !(frame.get()->*member(Shared{})) || frame->done() || (frame.get()->*member(Copying{}))) continue;
        const auto session = (frame.get()->*member(Session{}));
        if (!session || (session.get()->*member(Kind{})) != Screenshare::SHARE_WINDOW || session->monitor() != monitor) continue;
        const auto window = (session.get()->*member(Window{})).lock();
        if (!validMapped(window) || window->isHidden()) continue;
        const auto geometry = window->geometricBox(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
        if (!geometry.intersection(monitor->logicalBox()).empty()) continue;
        (frame.get()->*member(Copy{}))();
    }
    std::erase_if((manager->*member(Pending{})), [](const auto& frame) { return !frame || frame->done(); });
}
}
APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE pluginHandle) {
    handle = pluginHandle;
    if (std::string(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("hics capture: compositor ABI mismatch");
    for (const auto& fn : HyprlandAPI::findFunctionsByName(handle, "captureToplevel")) {
        if (!fn.demangled.starts_with("CToplevelExportClient::captureToplevel(unsigned int, int, ")) continue;
        exportHook = HyprlandAPI::createFunctionHook(handle, fn.address, reinterpret_cast<void*>(capture));
        break;
    }
    if (!exportHook || !exportHook->hook()) throw std::runtime_error("hics capture: missing closed-window adapter");
    for (const auto& function : HyprlandAPI::findFunctionsByName(handle, "onOutputCommit")) {
        if (function.demangled.find("Screenshare::CScreenshareManager::onOutputCommit(") == std::string::npos) continue;
        commitHook = HyprlandAPI::createFunctionHook(handle, function.address, reinterpret_cast<void*>(onCommit));
        if (!commitHook || !commitHook->hook()) throw std::runtime_error("hics capture: cannot attach export adapter");
        for (const auto& monitor : State::monitorState()->monitors())
            if (monitor) g_pHyprRenderer->damageMonitor(monitor);
        return {"hics-capture", "Window export for canvas coordinates", "hics", "1.0"};
    }
    throw std::runtime_error("hics capture: screenshare commit function not found");
}
APICALL EXPORT void PLUGIN_EXIT() {
    if (exportHook) exportHook->unhook();
    exportHook = nullptr;
    if (commitHook) commitHook->unhook();
    commitHook = nullptr;
}
