#pragma once
#include "../ipc-event.hpp"
#include <chrono>
#include <cmath>

// The compositor owns the button sequence even when the pointer crosses
// outputs or the user releases the modifiers before releasing the button.
namespace hics::chalk {
inline bool drawing = false, leftDown = false;
inline std::chrono::steady_clock::time_point lastSample, lastWheel;
inline bool allowed() {
    return !g_pSessionLockManager->isSessionLocked() && !g_pInputManager->isConstrained() && !g_pSeatManager->m_seatGrab;
}
inline void point(const char* kind, const Vector2D& p) {
    ipc::post("hics_chalk", std::string(kind) + "," + std::to_string(std::lround(p.x)) + "," + std::to_string(std::lround(p.y)));
}
inline void begin() {
    if (!leftDown || !allowed()) return;
    lastSample = {};
    drawing = true;
    point("start", g_pInputManager->getMouseCoordsInternal());
}
inline void move(const Vector2D& p) {
    if (!drawing) return;
    if (!allowed()) { drawing = false; return; }
    const auto now = std::chrono::steady_clock::now();
    if (now - lastSample < std::chrono::milliseconds(5)) return;
    lastSample = now;
    point("move", p);
}
inline void end() {
    if (!drawing) return;
    drawing = false;
    if (allowed()) point("end", g_pInputManager->getMouseCoordsInternal());
}
inline void wheel(double delta, Event::SCallbackInfo& info) {
    if (!drawing || !allowed() || !delta) return;
    info.cancelled = true;
    const auto now = std::chrono::steady_clock::now();
    if (now - lastWheel < std::chrono::milliseconds(65)) return;
    lastWheel = now;
    point(delta > 0 ? "next" : "prev", g_pInputManager->getMouseCoordsInternal());
}
}
