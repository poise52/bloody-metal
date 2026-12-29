// Flat C ABI for the AppKit window host, display link and input queue shim.
#pragma once

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef uint64_t bmw_handle;

typedef struct bmw_event {
    uint32_t kind;
    uint32_t mods;
    uint32_t key_code;
    uint32_t button;
    uint32_t momentum;
    uint32_t width;
    uint32_t height;
    uint32_t reserved;
    double x;
    double y;
    double dx;
    double dy;
    double scale;
} bmw_event;

bmw_handle bmw_window_new(uint32_t width, uint32_t height, const uint8_t *title, uint64_t title_len, uint64_t device_handle);
uint32_t bmw_window_pump(bmw_handle win);
bmw_handle bmw_window_next_drawable(bmw_handle win);
uint64_t bmw_drawable_texture(bmw_handle drawable);
void bmw_drawable_present(bmw_handle drawable);
void bmw_drawable_release(bmw_handle drawable);
uint32_t bmw_window_poll_event(bmw_handle win, bmw_event *out);
uint64_t bmw_window_width(bmw_handle win);
uint64_t bmw_window_height(bmw_handle win);
double bmw_window_scale(bmw_handle win);
void bmw_window_set_title(bmw_handle win, const uint8_t *title, uint64_t title_len);
void bmw_window_toggle_fullscreen(bmw_handle win);
uint32_t bmw_window_is_fullscreen(bmw_handle win);
void bmw_window_set_cursor_visible(bmw_handle win, uint32_t visible);
void bmw_window_set_min_size(bmw_handle win, uint32_t width, uint32_t height);
void bmw_window_set_max_size(bmw_handle win, uint32_t width, uint32_t height);
void bmw_window_release(bmw_handle win);

#ifdef __cplusplus
}
#endif
