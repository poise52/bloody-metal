// Flat C ABI surface for the blood-metal Objective-C Metal 4 shim.
#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef uint64_t bm_handle;

typedef struct bm_extent_3d {
    uint64_t width;
    uint64_t height;
    uint64_t depth;
} bm_extent_3d;

typedef struct bm_size_3d {
    uint64_t width;
    uint64_t height;
    uint64_t depth;
} bm_size_3d;

typedef struct bm_clear_color {
    double r;
    double g;
    double b;
    double a;
} bm_clear_color;

typedef struct bm_render_pass_desc {
    bm_handle target_texture;
    uint32_t load_action;
    uint32_t store_action;
    bm_clear_color clear;
} bm_render_pass_desc;

typedef struct bm_viewport {
    double origin_x;
    double origin_y;
    double width;
    double height;
    double z_near;
    double z_far;
} bm_viewport;

int32_t bm_last_error_code(void);
uint64_t bm_last_error_copy(uint8_t *out, uint64_t cap);

bm_handle bm_device_default(void);
uint32_t bm_device_supports_metal4(bm_handle device);
uint64_t bm_device_copy_name(bm_handle device, uint8_t *out, uint64_t cap);
void bm_release(bm_handle handle);

bm_handle bm_command_queue_new(bm_handle device);
void bm_command_queue_add_residency_set(bm_handle queue, bm_handle set);
void bm_command_queue_remove_residency_set(bm_handle queue, bm_handle set);
void bm_command_queue_commit(bm_handle queue, bm_handle cmd_buf);
void bm_command_queue_signal_event(bm_handle queue, bm_handle event, uint64_t value);
void bm_command_queue_wait_drawable(bm_handle queue, bm_handle drawable);
void bm_command_queue_signal_drawable(bm_handle queue, bm_handle drawable);

bm_handle bm_command_allocator_new(bm_handle device);
void bm_command_allocator_reset(bm_handle allocator);

bm_handle bm_command_buffer_new(bm_handle device);
void bm_command_buffer_begin(bm_handle cmd_buf, bm_handle allocator);
void bm_command_buffer_end(bm_handle cmd_buf);

bm_handle bm_residency_set_new(bm_handle device);
void bm_residency_set_add(bm_handle set, bm_handle allocation);
void bm_residency_set_remove(bm_handle set, bm_handle allocation);
void bm_residency_set_commit(bm_handle set);

bm_handle bm_arg_table_new(bm_handle device, uint32_t max_buffers, uint32_t max_textures, uint32_t max_samplers);
void bm_arg_table_set_address(bm_handle table, uint64_t gpu_address, uint32_t index);
void bm_arg_table_set_texture(bm_handle table, uint64_t resource_id, uint32_t index);
void bm_arg_table_set_sampler(bm_handle table, uint64_t resource_id, uint32_t index);

bm_handle bm_buffer_new(bm_handle device, uint64_t len_bytes, uint32_t storage_mode);
uint64_t bm_buffer_gpu_address(bm_handle buffer);
uint64_t bm_buffer_length(bm_handle buffer);
int32_t bm_buffer_write(bm_handle buffer, uint64_t offset, const uint8_t *src, uint64_t len);
int32_t bm_buffer_read(bm_handle buffer, uint64_t offset, uint8_t *dst, uint64_t len);

bm_handle bm_texture_new(bm_handle device, uint32_t pixel_format, uint32_t texture_type, uint64_t width, uint64_t height, uint64_t depth, uint64_t array_length, uint64_t mip_levels, uint32_t sample_count, uint32_t storage_mode, uint32_t usage);
uint64_t bm_texture_resource_id(bm_handle texture);
uint64_t bm_texture_width(bm_handle texture);
uint64_t bm_texture_height(bm_handle texture);
uint64_t bm_texture_depth(bm_handle texture);
uint64_t bm_texture_mip_levels(bm_handle texture);
uint64_t bm_texture_array_length(bm_handle texture);
int32_t bm_texture_upload_region(bm_handle texture, uint64_t x, uint64_t y, uint64_t z, uint64_t width, uint64_t height, uint64_t depth, uint64_t mip_level, uint64_t slice, const uint8_t *src, uint64_t src_len, uint64_t bytes_per_row, uint64_t bytes_per_image);
int32_t bm_texture_read_rgba(bm_handle texture, uint8_t *dst, uint64_t dst_len, uint64_t bytes_per_row, uint64_t width, uint64_t height);

bm_handle bm_sampler_new(bm_handle device, uint32_t min_filter, uint32_t mag_filter, uint32_t mip_filter, uint32_t address_mode, uint32_t anisotropy);
uint64_t bm_sampler_resource_id(bm_handle sampler);

bm_handle bm_event_new(bm_handle device);
uint64_t bm_event_signaled_value(bm_handle event);
int32_t bm_event_wait(bm_handle event, uint64_t value, uint64_t timeout_ms);

bm_handle bm_compiler_new(bm_handle device);
bm_handle bm_library_new_source(bm_handle compiler, bm_handle device, const uint8_t *src, uint64_t len);
bm_handle bm_library_new_data(bm_handle device, const uint8_t *data, uint64_t len);

bm_handle bm_compute_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len);
bm_handle bm_render_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format);

bm_handle bm_compute_encoder_begin(bm_handle cmd_buf);
void bm_compute_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline);
void bm_compute_encoder_set_arg_table(bm_handle encoder, bm_handle table);
void bm_compute_encoder_dispatch_threads(bm_handle encoder, uint64_t gx, uint64_t gy, uint64_t gz, uint64_t tx, uint64_t ty, uint64_t tz);
void bm_compute_encoder_end(bm_handle encoder);

bm_handle bm_render_encoder_begin(bm_handle cmd_buf, const bm_render_pass_desc *desc);
void bm_render_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline);
void bm_render_encoder_set_viewport(bm_handle encoder, const bm_viewport *vp);
void bm_render_encoder_set_vertex_arg_table(bm_handle encoder, bm_handle table);
void bm_render_encoder_set_fragment_arg_table(bm_handle encoder, bm_handle table);
void bm_render_encoder_draw(bm_handle encoder, uint32_t primitive_type, uint64_t vertex_start, uint64_t vertex_count, uint64_t instance_count);
void bm_render_encoder_end(bm_handle encoder);

#ifdef __cplusplus
}
#endif
