#pragma once
#include <string>
#include <utility>
#if __has_include(<hyprland/src/ipc/s2/S2.hpp>)
#include <hyprland/src/ipc/s2/S2.hpp>
#else
#include <hyprland/src/managers/EventManager.hpp>
#endif

// Socket2 remains the public event stream in both supported Hyprland APIs.
namespace hics::ipc {
inline void post(std::string event, std::string data) {
#if __has_include(<hyprland/src/ipc/s2/S2.hpp>)
    if (IPC::Socket2::sock()) IPC::Socket2::sock()->postEvent({std::move(event), std::move(data)});
#else
    if (g_pEventManager) g_pEventManager->postEvent({std::move(event), std::move(data)});
#endif
}
}
