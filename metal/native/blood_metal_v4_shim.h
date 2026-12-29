// Flat C ABI surface for Stage 3 Metal 4 features in blood-metal.
#pragma once

#include <stdint.h>
#include "blood_metal_shim.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct bmv4_accel_instance_desc {
    float transform[12];
    uint32_t options;
    uint32_t mask;
    uint32_t intersection_offset;
    uint32_t user_id;
    uint64_t accel_struct_id;
} bmv4_accel_instance_desc;

int32_t bmv4_last_error_code(void);
uint64_t bmv4_last_error_copy(uint8_t *out, uint64_t cap);

bm_handle bmv4_compile_library_async(bm_handle compiler, const uint8_t *src, uint64_t len);
bm_handle bmv4_compile_compute_async(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len);
bm_handle bmv4_compile_render_async(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format);
uint32_t bmv4_task_status(bm_handle task);
void bmv4_task_wait(bm_handle task);
bm_handle bmv4_task_take_result(bm_handle task, uint32_t expected_kind);

bm_handle bmv4_serializer_new(bm_handle device, uint64_t config);
bm_handle bmv4_compiler_new_with_serializer(bm_handle device, bm_handle serializer);
int32_t bmv4_serializer_save_archive(bm_handle serializer, const uint8_t *path, uint64_t path_len);
uint64_t bmv4_serializer_script_len(bm_handle serializer);
uint64_t bmv4_serializer_script_copy(bm_handle serializer, uint8_t *out, uint64_t cap);
bm_handle bmv4_archive_open(bm_handle device, const uint8_t *path, uint64_t path_len);
bm_handle bmv4_archive_new_compute_pipeline(bm_handle archive, bm_handle library, const uint8_t *fn_name, uint64_t fn_len);
bm_handle bmv4_archive_new_render_pipeline(bm_handle archive, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format);

bm_handle bmv4_constants_new(void);
void bmv4_constants_set_bool(bm_handle constants, uint64_t index, uint32_t value);
void bmv4_constants_set_u32(bm_handle constants, uint64_t index, uint32_t value);
void bmv4_constants_set_i32(bm_handle constants, uint64_t index, int32_t value);
void bmv4_constants_set_f32(bm_handle constants, uint64_t index, float value);
void bmv4_constants_reset(bm_handle constants);
bm_handle bmv4_compute_pipeline_new_specialized(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len, bm_handle constants);
bm_handle bmv4_render_pipeline_new_specialized(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, bm_handle vs_constants, const uint8_t *fs_name, uint64_t fs_len, bm_handle fs_constants, uint32_t pixel_format);

bm_handle bmv4_mesh_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *obj_name, uint64_t obj_len, const uint8_t *mesh_name, uint64_t mesh_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format, uint64_t max_obj_threads, uint64_t max_mesh_threads, uint64_t payload_len);
void bmv4_render_encoder_set_object_arg_table(bm_handle encoder, bm_handle table);
void bmv4_render_encoder_set_mesh_arg_table(bm_handle encoder, bm_handle table);
void bmv4_render_encoder_draw_mesh_threadgroups(bm_handle encoder, uint64_t gx, uint64_t gy, uint64_t gz, uint64_t ox, uint64_t oy, uint64_t oz, uint64_t mx, uint64_t my, uint64_t mz);

uint32_t bmv4_device_supports_raytracing(bm_handle device);
int32_t bmv4_triangle_blas_sizes(bm_handle device, uint64_t vertex_gpu_addr, uint64_t vertex_len, uint64_t vertex_stride, uint64_t triangle_count, uint64_t index_gpu_addr, uint64_t index_len, uint32_t index_type, uint64_t *out_sizes);
int32_t bmv4_triangle_blas_sizes_full(bm_handle device, uint64_t vertex_gpu_addr, uint64_t vertex_len, uint64_t vertex_stride, uint64_t triangle_count, uint64_t index_gpu_addr, uint64_t index_len, uint32_t index_type, uint64_t transform_gpu_addr, uint64_t transform_len, uint64_t *out_sizes);
int32_t bmv4_instance_tlas_sizes(bm_handle device, uint64_t instance_gpu_addr, uint64_t instance_len, uint64_t instance_count, uint64_t *out_sizes);
bm_handle bmv4_accel_struct_new(bm_handle device, uint64_t size);
uint64_t bmv4_accel_struct_size(bm_handle as);
uint64_t bmv4_accel_struct_resource_id(bm_handle as);
void bmv4_arg_table_set_accel_struct(bm_handle table, uint64_t resource_id, uint32_t index);
int32_t bmv4_buffer_write_instance_descs(bm_handle buffer, uint64_t offset_bytes, const bmv4_accel_instance_desc *descs, uint64_t count);
int32_t bmv4_compute_encoder_build_triangle_blas(bm_handle encoder, bm_handle as, uint64_t vertex_gpu_addr, uint64_t vertex_len, uint64_t vertex_stride, uint64_t triangle_count, uint64_t index_gpu_addr, uint64_t index_len, uint32_t index_type, uint64_t scratch_gpu_addr, uint64_t scratch_len);
int32_t bmv4_compute_encoder_build_triangle_blas_full(bm_handle encoder, bm_handle as, uint64_t vertex_gpu_addr, uint64_t vertex_len, uint64_t vertex_stride, uint64_t triangle_count, uint64_t index_gpu_addr, uint64_t index_len, uint32_t index_type, uint64_t transform_gpu_addr, uint64_t transform_len, uint64_t scratch_gpu_addr, uint64_t scratch_len);
int32_t bmv4_compute_encoder_build_instance_tlas(bm_handle encoder, bm_handle tlas, uint64_t instance_gpu_addr, uint64_t instance_len, uint64_t instance_count, uint64_t scratch_gpu_addr, uint64_t scratch_len);
void bmv4_compute_encoder_write_compacted_size(bm_handle encoder, bm_handle as, uint64_t dst_gpu_addr, uint64_t dst_len);
void bmv4_compute_encoder_copy_and_compact_as(bm_handle encoder, bm_handle src_as, bm_handle dst_as);
void bmv4_compute_encoder_copy_as(bm_handle encoder, bm_handle src_as, bm_handle dst_as);
int32_t bmv4_compute_encoder_refit_triangle_blas(bm_handle encoder, bm_handle src_as, bm_handle dst_as, uint64_t vertex_gpu_addr, uint64_t vertex_len, uint64_t vertex_stride, uint64_t triangle_count, uint64_t index_gpu_addr, uint64_t index_len, uint32_t index_type, uint64_t transform_gpu_addr, uint64_t transform_len, uint64_t scratch_gpu_addr, uint64_t scratch_len);
int32_t bmv4_compute_encoder_refit_instance_tlas(bm_handle encoder, bm_handle src_as, bm_handle dst_as, uint64_t instance_gpu_addr, uint64_t instance_len, uint64_t instance_count, uint64_t scratch_gpu_addr, uint64_t scratch_len);

bm_handle bmv4_tensor_new(bm_handle device, const uint64_t *dims, uint64_t rank, uint32_t data_type, uint64_t usage, uint32_t storage_mode);
uint64_t bmv4_tensor_rank(bm_handle tensor);
uint64_t bmv4_tensor_extent(bm_handle tensor, uint64_t dim);
uint64_t bmv4_tensor_resource_id(bm_handle tensor);
int32_t bmv4_tensor_write(bm_handle tensor, const uint8_t *src, uint64_t src_len);
int32_t bmv4_tensor_read(bm_handle tensor, uint8_t *dst, uint64_t dst_len);
bm_handle bmv4_ml_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len, const uint64_t *input_dims, uint64_t rank, uint64_t buffer_index);
uint64_t bmv4_ml_pipeline_intermediates_size(bm_handle pipeline);
bm_handle bmv4_ml_encoder_begin(bm_handle cmd_buf);
void bmv4_ml_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline);
void bmv4_ml_encoder_set_arg_table(bm_handle encoder, bm_handle table);
int32_t bmv4_ml_encoder_dispatch_network(bm_handle encoder, bm_handle heap);
void bmv4_ml_encoder_end(bm_handle encoder);
void bmv4_ml_encoder_end_release(bm_handle encoder);

bm_handle bmv4_tile_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *tile_name, uint64_t tile_len, uint32_t pixel_format, uint32_t sample_count, uint32_t matches_tile_size, uint64_t max_threads);
void bmv4_render_encoder_set_tile_arg_table(bm_handle encoder, bm_handle table);
void bmv4_render_encoder_dispatch_threads_per_tile(bm_handle encoder, uint64_t w, uint64_t h);
uint64_t bmv4_render_encoder_tile_width(bm_handle encoder);
uint64_t bmv4_render_encoder_tile_height(bm_handle encoder);

bm_handle bmv4_binary_function_new(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len, uint64_t options);
uint32_t bmv4_binary_function_type(bm_handle bf);
bm_handle bmv4_compute_pipeline_new_linked(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len, bm_handle linked_library, const uint8_t *linked_names, uint64_t linked_names_len, uint32_t is_private);
bm_handle bmv4_render_pipeline_new_linked(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format, bm_handle linked_library, const uint8_t *linked_names, uint64_t linked_names_len, uint32_t is_private);
bm_handle bmv4_compute_pipeline_new_binary_linked(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len, const uint64_t *binary_fns, uint64_t count, uint64_t max_call_stack_depth);
bm_handle bmv4_visible_function_table_new(bm_handle pipeline, uint64_t count);
uint64_t bmv4_visible_function_table_resource_id(bm_handle table);
int32_t bmv4_visible_function_table_set_name(bm_handle table, bm_handle pipeline, const uint8_t *name, uint64_t name_len, uint64_t index);
int32_t bmv4_visible_function_table_set_binary(bm_handle table, bm_handle pipeline, bm_handle binary_fn, uint64_t index);

bm_handle bmv4_heap_new(bm_handle device, uint64_t size, uint32_t storage_mode, uint32_t heap_type);
uint64_t bmv4_heap_size(bm_handle heap);
uint64_t bmv4_heap_used_size(bm_handle heap);
bm_handle bmv4_heap_new_buffer(bm_handle heap, uint64_t len_bytes, uint32_t storage_mode);

bm_handle bmv4_timestamp_heap_new(bm_handle device, uint64_t count);
uint64_t bmv4_timestamp_heap_count(bm_handle heap);
uint64_t bmv4_timestamp_frequency(bm_handle device);
uint64_t bmv4_counter_entry_size(bm_handle device);
void bmv4_counter_heap_invalidate(bm_handle heap, uint64_t start, uint64_t count);
int32_t bmv4_timestamp_heap_resolve(bm_handle heap, uint64_t start, uint64_t count, uint64_t *out_ticks);
void bmv4_cmd_buf_write_timestamp(bm_handle cmd_buf, bm_handle heap, uint64_t index);
void bmv4_cmd_buf_resolve_counter_heap(bm_handle cmd_buf, bm_handle heap, uint64_t start, uint64_t count, bm_handle buffer, uint64_t offset);
void bmv4_cmd_buf_resolve_counter_heap_fenced(bm_handle cmd_buf, bm_handle heap, uint64_t start, uint64_t count, bm_handle buffer, uint64_t offset, bm_handle wait_fence, bm_handle update_fence);
void bmv4_compute_encoder_write_timestamp(bm_handle encoder, bm_handle heap, uint64_t index, uint32_t precise);
void bmv4_render_encoder_write_timestamp(bm_handle encoder, bm_handle heap, uint64_t index, uint64_t stage, uint32_t precise);

bm_handle bmv4_iosurface_new(uint32_t pixel_format, uint64_t width, uint64_t height);
uint64_t bmv4_iosurface_width(bm_handle surface);
uint64_t bmv4_iosurface_height(bm_handle surface);
uint64_t bmv4_iosurface_bytes_per_row(bm_handle surface);
int32_t bmv4_iosurface_write(bm_handle surface, const uint8_t *src, uint64_t len);
int32_t bmv4_iosurface_read(bm_handle surface, uint8_t *dst, uint64_t len);
bm_handle bmv4_texture_from_iosurface(bm_handle device, bm_handle surface, uint32_t pixel_format, uint32_t usage);

#ifdef __cplusplus
}
#endif
