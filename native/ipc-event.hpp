#pragma once
#include <string>
#include <utility>
#include "hyprland-version.hpp"
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/ipc/s2/S2.hpp>
#else
#include <hyprland/src/managers/EventManager.hpp>
#endif

// Socket2 remains the public event stream in both supported Hyprland APIs.
namespace hics::ipc {
inline void post(std::string event, std::string data) {
#ifdef HICS_HYPRLAND_057
    if (IPC::Socket2::sock()) IPC::Socket2::sock()->postEvent({std::move(event), std::move(data)});
#else
    if (g_pEventManager) g_pEventManager->postEvent({std::move(event), std::move(data)});
#endif
}
}