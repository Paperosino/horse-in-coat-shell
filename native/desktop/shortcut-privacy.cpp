// The only output is a boolean. Never inspect accessible text, names or keys.
#include <atspi/atspi.h>
#include <cstdio>
#include <csignal>
#include <sys/prctl.h>
#include <unistd.h>

static void focusChanged(AtspiEvent* event, void*) {
    if (!event) return;
    if (event->detail1 && event->source) {
        // Suppress the overlay until the role is known, including on timeout.
        std::puts("private");
        std::fflush(stdout);
        GError* error = nullptr;
        const auto role = atspi_accessible_get_role(event->source, &error);
        if (!error && role != ATSPI_ROLE_PASSWORD_TEXT && role != ATSPI_ROLE_INVALID && role != ATSPI_ROLE_UNKNOWN) {
            std::puts("public");
            std::fflush(stdout);
        }
        g_clear_error(&error);
    }
    g_boxed_free(ATSPI_TYPE_EVENT,event);
}

int main() {
    const auto parent = getppid();
    if (parent <= 1 || prctl(PR_SET_PDEATHSIG,SIGTERM) || getppid()!=parent) return 1;
    atspi_set_timeout(300,1000);
    if (atspi_init()!=0) return 1;
    auto *listener = atspi_event_listener_new(focusChanged,nullptr,nullptr);
    if (!listener || !atspi_event_listener_register(listener,"object:state-changed:focused",nullptr)) return 1;
    std::puts("ready");
    std::fflush(stdout);
    atspi_event_main();
    g_object_unref(listener);
    return atspi_exit();
}
