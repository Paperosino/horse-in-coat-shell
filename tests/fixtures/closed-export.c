// A capture requested just after the target left the compositor must still
// produce a valid frame resource, even when the caller cancels immediately.
#include "export.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
// The v1 probe never binds the optional v2 foreign-toplevel interface.
const struct wl_interface zwlr_foreign_toplevel_handle_v1_interface = {.name = "zwlr_foreign_toplevel_handle_v1", .version = 1};

static struct hyprland_toplevel_export_manager_v1 *manager;

static void bind_manager(void *data, struct wl_registry *registry, uint32_t name,
                         const char *interface, uint32_t version) {
    if (!strcmp(interface, hyprland_toplevel_export_manager_v1_interface.name))
        manager = wl_registry_bind(registry, name, &hyprland_toplevel_export_manager_v1_interface, 1);
}

static void failed(void *data, struct hyprland_toplevel_export_frame_v1 *frame) {
    ++*(int *)data;
}

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    const uint32_t handle = (uint32_t)strtoull(argv[1], NULL, 16);
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) return 2;
    struct wl_registry *registry = wl_display_get_registry(display);
    const struct wl_registry_listener globals = {.global = bind_manager};
    wl_registry_add_listener(registry, &globals, NULL);
    if (wl_display_roundtrip(display) < 0 || !manager) return 3;

    const struct hyprland_toplevel_export_frame_v1_listener listener = {.failed = failed};
    int failures = 0;
    for (int cancel = 1; cancel >= 0; --cancel) {
        struct hyprland_toplevel_export_frame_v1 *frame =
            hyprland_toplevel_export_manager_v1_capture_toplevel(manager, 0, handle);
        hyprland_toplevel_export_frame_v1_add_listener(frame, &listener, &failures);
        if (!cancel && wl_display_roundtrip(display) < 0) return 4;
        hyprland_toplevel_export_frame_v1_destroy(frame);
        if (wl_display_roundtrip(display) < 0) return 5;
    }
    hyprland_toplevel_export_manager_v1_destroy(manager);
    wl_registry_destroy(registry);
    wl_display_disconnect(display);
    if (failures != 1) return 6;
    puts("PASS: closed window export reports failed and both frame destroys preserve the connection");
    return 0;
}
