// Flat C ABI for the minimal AppKit NSWindow and CAMetalLayer host shim.
#pragma once

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef uint64_t bmw_handle;

bmw_handle bmw_window_new(uint32_t width, uint32_t height, const uint8_t *title, uint64_t title_len, uint64_t device_handle);
uint32_t bmw_window_pump(bmw_handle win);
bmw_handle bmw_window_next_drawable(bmw_handle win);
uint64_t bmw_drawable_texture(bmw_handle drawable);
void bmw_drawable_present(bmw_handle drawable);
void bmw_drawable_release(bmw_handle drawable);
uint64_t bmw_window_width(bmw_handle win);
uint64_t bmw_window_height(bmw_handle win);
void bmw_window_set_title(bmw_handle win, const uint8_t *title, uint64_t title_len);
void bmw_window_release(bmw_handle win);

#ifdef __cplusplus
}
#endif
