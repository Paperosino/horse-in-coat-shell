#pragma once
#include "../window-management/focus-bridge.hpp"
#include "../window-compat.hpp"
#ifndef NO_XWAYLAND
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <xcb/xcb.h>
#include <xcb/xcbext.h>

// Share the plugin's existing X connection. Root FocusIn reports a fallback
// to None/PointerRoot even when neither the seat nor the active client changes.
namespace HicsKeyboardFocus {
struct XFocusWatch {
    unsigned sequence = 0;
    PHLWINDOWREF expected;

    void subscribe(xcb_connection_t* connection) {
        const auto screen = xcb_setup_roots_iterator(xcb_get_setup(connection)).data;
        const uint32_t mask = XCB_EVENT_MASK_FOCUS_CHANGE;
        if (screen) xcb_change_window_attributes(connection, screen->root, XCB_CW_EVENT_MASK, &mask);
    }

    void drain(xcb_connection_t* connection) {
        bool lost = false;
        while (auto* event = xcb_poll_for_event(connection)) {
            if (event->response_type == XCB_FOCUS_IN) {
                const auto* focus = reinterpret_cast<xcb_focus_in_event_t*>(event);
                if (focus->mode == XCB_NOTIFY_MODE_NORMAL)
                    lost = focus->detail == XCB_NOTIFY_DETAIL_NONE || focus->detail == XCB_NOTIFY_DETAIL_POINTER_ROOT;
            }
            std::free(event);
        }
        if (lost) {
            if (sequence) xcb_discard_reply(connection, sequence);
            sequence = 0;
            const auto window = Desktop::focusState()->window();
            if (Desktop::View::validMapped(window) && hics::window::x11(window)) {
                expected = window;
                sequence = xcb_get_input_focus(connection).sequence;
                xcb_flush(connection);
            }
        }
        if (!sequence) return;
        void* reply = nullptr;
        xcb_generic_error_t* error = nullptr;
        if (!xcb_poll_for_reply(connection, sequence, &reply, &error)) return;
        sequence = 0;
        const auto* result = static_cast<xcb_get_input_focus_reply_t*>(reply);
        if (result && (result->focus == XCB_NONE || result->focus == XCB_INPUT_FOCUS_POINTER_ROOT))
            hics::focus::lost(expected.lock());
        expected.reset();
        std::free(reply);
        std::free(error);
    }
};
}
#endif
