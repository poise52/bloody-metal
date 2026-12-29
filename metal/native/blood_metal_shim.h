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

#define BM_MAX_COLOR_ATTACHMENTS 4
#define BM_MAX_VERTEX_ATTRIBUTES 8
#define BM_MAX_VERTEX_LAYOUTS 4
#define BM_MAX_COMMIT_BATCH 32

typedef struct bm_render_pass_desc {
    uint64_t color_textures[BM_MAX_COLOR_ATTACHMENTS];
    uint64_t resolve_textures[BM_MAX_COLOR_ATTACHMENTS];
    uint64_t depth_texture;
    uint64_t stencil_texture;
    uint64_t imageblock_sample_length;
    double clear_depth;
    double clear_r[BM_MAX_COLOR_ATTACHMENTS];
    double clear_g[BM_MAX_COLOR_ATTACHMENTS];
    double clear_b[BM_MAX_COLOR_ATTACHMENTS];
    double clear_a[BM_MAX_COLOR_ATTACHMENTS];
    uint32_t color_loads[BM_MAX_COLOR_ATTACHMENTS];
    uint32_t color_stores[BM_MAX_COLOR_ATTACHMENTS];
    uint32_t color_count;
    uint32_t clear_stencil;
    uint32_t depth_load;
    uint32_t depth_store;
    uint32_t stencil_load;
    uint32_t stencil_store;
} bm_render_pass_desc;

typedef struct bm_render_pipeline_desc {
    uint32_t color_formats[BM_MAX_COLOR_ATTACHMENTS];
    uint32_t color_count;
    uint32_t sample_count;
    uint32_t depth_format;
    uint32_t blend_mode;
    uint32_t vertex_stride;
    uint32_t vertex_attr_count;
    uint32_t vertex_formats[BM_MAX_VERTEX_ATTRIBUTES];
    uint32_t vertex_offsets[BM_MAX_VERTEX_ATTRIBUTES];
    uint32_t vertex_locations[BM_MAX_VERTEX_ATTRIBUTES];
    uint32_t vertex_buffer_indices[BM_MAX_VERTEX_ATTRIBUTES];
    uint32_t vertex_layout_count;
    uint32_t vertex_layout_slots[BM_MAX_VERTEX_LAYOUTS];
    uint32_t vertex_layout_strides[BM_MAX_VERTEX_LAYOUTS];
    uint32_t vertex_layout_step_fns[BM_MAX_VERTEX_LAYOUTS];
    uint32_t vertex_layout_step_rates[BM_MAX_VERTEX_LAYOUTS];
} bm_render_pipeline_desc;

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
void bm_command_queue_commit_release(bm_handle queue, bm_handle cmd_buf);
void bm_command_queue_commit_many(bm_handle queue, const uint64_t *handles, uint64_t count);
void bm_command_queue_commit_with_feedback(bm_handle queue, bm_handle cmd_buf, bm_handle feedback);
void bm_command_queue_signal_event(bm_handle queue, bm_handle event, uint64_t value);
void bm_command_queue_wait_event(bm_handle queue, bm_handle event, uint64_t value);
void bm_command_queue_wait_drawable(bm_handle queue, bm_handle drawable);
void bm_command_queue_signal_drawable(bm_handle queue, bm_handle drawable);
void bm_frame_begin(bm_handle allocator, bm_handle cmd_buf);
void bm_frame_commit_and_signal(bm_handle queue, bm_handle cmd_buf, bm_handle event, uint64_t value);

bm_handle bm_fence_new(bm_handle device);
void bm_command_encoder_update_fence(bm_handle encoder, bm_handle fence, uint64_t after_stages);
void bm_command_encoder_wait_fence(bm_handle encoder, bm_handle fence, uint64_t before_stages);
void bm_command_encoder_barrier_after_queue(bm_handle encoder, uint64_t after_queue_stages, uint64_t before_stages, uint64_t visibility_options);
void bm_command_encoder_barrier_before_queue(bm_handle encoder, uint64_t after_stages, uint64_t before_queue_stages, uint64_t visibility_options);

bm_handle bm_command_allocator_new(bm_handle device);
void bm_command_allocator_reset(bm_handle allocator);

bm_handle bm_command_buffer_new(bm_handle device);
void bm_command_buffer_begin(bm_handle cmd_buf, bm_handle allocator);
void bm_command_buffer_end(bm_handle cmd_buf);
void bm_command_buffer_use_residency_set(bm_handle cmd_buf, bm_handle set);
void bm_command_buffer_set_label(bm_handle cmd_buf, const uint8_t *label, uint64_t len);
void bm_command_buffer_push_debug_group(bm_handle cmd_buf, const uint8_t *label, uint64_t len);
void bm_command_buffer_pop_debug_group(bm_handle cmd_buf);
void bm_command_encoder_set_label(bm_handle encoder, const uint8_t *label, uint64_t len);
void bm_command_encoder_push_debug_group(bm_handle encoder, const uint8_t *label, uint64_t len);
void bm_command_encoder_pop_debug_group(bm_handle encoder);

bm_handle bm_residency_set_new(bm_handle device);
void bm_residency_set_add(bm_handle set, bm_handle allocation);
void bm_residency_set_remove(bm_handle set, bm_handle allocation);
void bm_residency_set_commit(bm_handle set);
void bm_residency_set_add_many(bm_handle set, const uint64_t *handles, uint64_t count);
void bm_residency_set_remove_many(bm_handle set, const uint64_t *handles, uint64_t count);

bm_handle bm_arg_table_new(bm_handle device, uint32_t max_buffers, uint32_t max_textures, uint32_t max_samplers);
bm_handle bm_arg_table_new_opts(bm_handle device, uint32_t max_buffers, uint32_t max_textures, uint32_t max_samplers, uint32_t support_strides);
void bm_arg_table_set_address(bm_handle table, uint64_t gpu_address, uint32_t index);
void bm_arg_table_set_address_stride(bm_handle table, uint64_t gpu_address, uint64_t stride, uint32_t index);
void bm_arg_table_set_texture(bm_handle table, uint64_t resource_id, uint32_t index);
void bm_arg_table_set_sampler(bm_handle table, uint64_t resource_id, uint32_t index);

bm_handle bm_buffer_new(bm_handle device, uint64_t len_bytes, uint32_t storage_mode);
uint64_t bm_buffer_gpu_address(bm_handle buffer);
uint64_t bm_buffer_length(bm_handle buffer);
uint64_t bm_buffer_contents(bm_handle buffer);
int32_t bm_buffer_write(bm_handle buffer, uint64_t offset, const uint8_t *src, uint64_t len);
int32_t bm_buffer_read(bm_handle buffer, uint64_t offset, uint8_t *dst, uint64_t len);
int32_t bm_buffer_write_f32(bm_handle buffer, uint64_t start_elem, const float *src, uint64_t count);
int32_t bm_buffer_read_f32(bm_handle buffer, uint64_t start_elem, float *dst, uint64_t count);
int32_t bm_buffer_write_u32(bm_handle buffer, uint64_t start_elem, const uint32_t *src, uint64_t count);
int32_t bm_buffer_read_u32(bm_handle buffer, uint64_t start_elem, uint32_t *dst, uint64_t count);
int32_t bm_buffer_write_i32(bm_handle buffer, uint64_t start_elem, const int32_t *src, uint64_t count);
int32_t bm_buffer_read_i32(bm_handle buffer, uint64_t start_elem, int32_t *dst, uint64_t count);
int32_t bm_buffer_write_u16(bm_handle buffer, uint64_t start_elem, const uint16_t *src, uint64_t count);
int32_t bm_buffer_read_u16(bm_handle buffer, uint64_t start_elem, uint16_t *dst, uint64_t count);
int32_t bm_buffer_fill_f32_linear(bm_handle buffer, uint64_t start_elem, uint64_t count, float base, float step);
int32_t bm_buffer_write_f32_at(bm_handle buffer, uint64_t index, float value);
int32_t bm_buffer_read_f32_at(bm_handle buffer, uint64_t index, float *out);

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

bm_handle bm_feedback_new(void);
double bm_feedback_gpu_time_ms(bm_handle feedback);
double bm_feedback_gpu_start_time_s(bm_handle feedback);
double bm_feedback_gpu_end_time_s(bm_handle feedback);
uint32_t bm_feedback_has_result(bm_handle feedback);
int32_t bm_feedback_error_code(bm_handle feedback);
uint64_t bm_feedback_error_copy(bm_handle feedback, uint8_t *out, uint64_t cap);

bm_handle bm_event_new(bm_handle device);
uint64_t bm_event_signaled_value(bm_handle event);
int32_t bm_event_wait(bm_handle event, uint64_t value, uint64_t timeout_ms);

bm_handle bm_compiler_new(bm_handle device);
bm_handle bm_library_new_source(bm_handle compiler, bm_handle device, const uint8_t *src, uint64_t len);
bm_handle bm_library_new_data(bm_handle device, const uint8_t *data, uint64_t len);

bm_handle bm_compute_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len);
bm_handle bm_render_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format);
bm_handle bm_render_pipeline_new_desc(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, const bm_render_pipeline_desc *desc);

bm_handle bm_depth_stencil_new(bm_handle device, uint32_t compare_func, uint32_t depth_write);

bm_handle bm_compute_encoder_begin(bm_handle cmd_buf);
void bm_compute_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline);
void bm_compute_encoder_set_arg_table(bm_handle encoder, bm_handle table);
void bm_compute_encoder_set_threadgroup_memory(bm_handle encoder, uint64_t length, uint64_t index);
void bm_compute_encoder_dispatch_threads(bm_handle encoder, uint64_t gx, uint64_t gy, uint64_t gz, uint64_t tx, uint64_t ty, uint64_t tz);
void bm_compute_encoder_dispatch_threadgroups(bm_handle encoder, uint64_t gx, uint64_t gy, uint64_t gz, uint64_t tx, uint64_t ty, uint64_t tz);
void bm_compute_encoder_dispatch_threadgroups_indirect(bm_handle encoder, uint64_t indirect_gpu_addr, uint64_t tx, uint64_t ty, uint64_t tz);
void bm_compute_encoder_dispatch_threads_indirect(bm_handle encoder, uint64_t indirect_gpu_addr);
void bm_compute_encoder_copy_buffer(bm_handle encoder, bm_handle src, uint64_t src_offset, bm_handle dst, uint64_t dst_offset, uint64_t size);
void bm_compute_encoder_fill_buffer(bm_handle encoder, bm_handle buffer, uint64_t offset, uint64_t size, uint8_t value);
void bm_compute_encoder_generate_mipmaps(bm_handle encoder, bm_handle texture);
void bm_compute_encoder_copy_buffer_to_texture(bm_handle encoder, bm_handle buffer, uint64_t buffer_offset, uint64_t bytes_per_row, uint64_t bytes_per_image, uint64_t width, uint64_t height, uint64_t depth, bm_handle texture, uint64_t slice, uint64_t level, uint64_t origin_x, uint64_t origin_y, uint64_t origin_z);
void bm_compute_encoder_copy_texture_to_buffer(bm_handle encoder, bm_handle texture, uint64_t slice, uint64_t level, uint64_t origin_x, uint64_t origin_y, uint64_t origin_z, uint64_t width, uint64_t height, uint64_t depth, bm_handle dst_buffer, uint64_t dst_offset, uint64_t bytes_per_row, uint64_t bytes_per_image);
void bm_compute_encoder_copy_texture(bm_handle encoder, bm_handle src, bm_handle dst);
void bm_compute_encoder_barrier(bm_handle encoder, uint64_t after_stages, uint64_t before_stages, uint64_t visibility_options);
void bm_compute_encoder_end(bm_handle encoder);
void bm_compute_encoder_end_release(bm_handle encoder);

bm_handle bm_render_encoder_begin(bm_handle cmd_buf, const bm_render_pass_desc *desc);
void bm_render_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline);
void bm_render_encoder_set_viewport(bm_handle encoder, const bm_viewport *vp);
void bm_render_encoder_set_vertex_arg_table(bm_handle encoder, bm_handle table);
void bm_render_encoder_set_fragment_arg_table(bm_handle encoder, bm_handle table);
void bm_render_encoder_draw(bm_handle encoder, uint32_t primitive_type, uint64_t vertex_start, uint64_t vertex_count, uint64_t instance_count);
void bm_render_encoder_draw_with_base(bm_handle encoder, uint32_t primitive_type, uint64_t vertex_start, uint64_t vertex_count, uint64_t instance_count, uint64_t base_instance);
void bm_render_encoder_draw_indexed(bm_handle encoder, uint32_t primitive_type, uint64_t index_count, uint32_t index_type, uint64_t index_buffer_address, uint64_t index_buffer_length, uint64_t instance_count);
void bm_render_encoder_draw_indexed_with_base(bm_handle encoder, uint32_t primitive_type, uint64_t index_count, uint32_t index_type, uint64_t index_buffer_address, uint64_t index_buffer_length, uint64_t instance_count, int64_t base_vertex, uint64_t base_instance);
void bm_render_encoder_draw_indirect(bm_handle encoder, uint32_t primitive_type, uint64_t indirect_gpu_addr);
void bm_render_encoder_draw_indexed_indirect(bm_handle encoder, uint32_t primitive_type, uint32_t index_type, uint64_t index_buffer_address, uint64_t index_buffer_length, uint64_t indirect_gpu_addr);
void bm_render_encoder_draw_mesh_indirect(bm_handle encoder, uint64_t indirect_gpu_addr, uint64_t ox, uint64_t oy, uint64_t oz, uint64_t mx, uint64_t my, uint64_t mz);
void bm_render_encoder_set_object_threadgroup_memory(bm_handle encoder, uint64_t length, uint64_t index);
void bm_render_encoder_set_tile_threadgroup_memory(bm_handle encoder, uint64_t length, uint64_t offset, uint64_t index);
void bm_render_encoder_set_depth_stencil_state(bm_handle encoder, bm_handle state);
void bm_render_encoder_set_scissor(bm_handle encoder, uint64_t x, uint64_t y, uint64_t width, uint64_t height);
void bm_render_encoder_set_cull_mode(bm_handle encoder, uint32_t mode);
void bm_render_encoder_set_front_facing(bm_handle encoder, uint32_t winding);
void bm_render_encoder_set_fill_mode(bm_handle encoder, uint32_t mode);
void bm_render_encoder_set_depth_bias(bm_handle encoder, float depth_bias, float slope_scale, float clamp);
void bm_render_encoder_set_stencil_reference(bm_handle encoder, uint32_t value);
void bm_render_encoder_barrier(bm_handle encoder, uint64_t after_stages, uint64_t before_stages, uint64_t visibility_options);
void bm_render_encoder_end(bm_handle encoder);
void bm_render_encoder_end_release(bm_handle encoder);

#ifdef __cplusplus
}
#endif
