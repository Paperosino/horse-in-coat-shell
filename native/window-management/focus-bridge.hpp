#pragma once
#include <hyprland/src/plugins/PluginAPI.hpp>

// Bars already owns the asynchronous XCB connection. The common library
// forwards its verified focus loss only while the focus plugin is loaded.
namespace hics::focus {
using Repair = void (*)(const PHLWINDOW&);
void subscribe(Repair callback);
void lost(const PHLWINDOW& window);
}
