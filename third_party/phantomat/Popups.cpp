#include "PinnedAccess.hpp"
#define WLR_USE_UNSTABLE
#include "../../native/window-compat.hpp"

// Popup placement for canvas windows. Hyprland keeps a popup inside the
// monitor that holds its window's real position; on the canvas the window is
// drawn somewhere else (wherever the camera shows it), so menus flipped or
// slid away from their window. Here the popup is kept inside the screen as
// the canvas shows it (see canvasPopupConstraint in scrollOverview.cpp).
//
// This file only reaches into CPopup, whose positioner is private; standard
// headers come first so the access trick below never touches them.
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

#include <hyprland/src/desktop/DesktopTypes.hpp>
#include <hyprland/src/helpers/math/Math.hpp>

#include <hyprland/src/desktop/view/Popup.hpp>
#ifdef HICS_HYPRLAND_057
#include <hyprland/src/desktop/view/window/Window.hpp>
#else
#include <hyprland/src/desktop/view/Window.hpp>
#endif
#include <hyprland/src/protocols/XDGShell.hpp>

std::optional<CBox> canvasPopupConstraint(const PHLWINDOW& window);

#ifdef HICS_HYPRLAND_057
bool canvasRepositionPopup(Desktop::View::CPopup* popup) {
    const auto OWNER = popup ? popup->windowOwner() : PHLWINDOW{};
    if (!OWNER)
        return false;
    const auto CONSTRAINT = canvasPopupConstraint(OWNER);
    if (!CONSTRAINT)
        return false;
    return hics::popup::reposition(popup, *CONSTRAINT);
}
#endif

// Whether any popup of the window is fading in or out.
bool popupTreeFading(const PHLWINDOW& window) {
    const auto HEAD = window ? hics::window::popupHead(window) : SP<Desktop::View::CPopup>{};
    if (!window || hics::window::x11(window) || !HEAD)
        return false;
    bool fading = false;
    HEAD->breadthfirst(
        [&fading](SP<Desktop::View::CPopup> popup, void*) {
            if (popup && popup->alpha().get(Desktop::View::POPUP_ALPHA_FADE)->isBeingAnimated())
                fading = true;
        },
        nullptr);
    return fading;
}
