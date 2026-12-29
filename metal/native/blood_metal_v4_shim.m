// Objective-C ARC implementation of Stage 3 Metal 4 features for macOS 26+.
#import "blood_metal_v4_shim.h"

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <IOSurface/IOSurfaceRef.h>
#import <Metal/Metal.h>
#include <string.h>

static _Thread_local int32_t g_v4_err_code = 0;
static _Thread_local char g_v4_err_msg[512];

static void bmv4_clear_error(void) {
    g_v4_err_code = 0;
    g_v4_err_msg[0] = '\0';
}

static void bmv4_set_error(int32_t code, NSString *msg) {
    g_v4_err_code = code;
    const char *utf8 = msg ? msg.UTF8String : "unknown metal v4 error";
    if (!utf8) {
        utf8 = "unknown metal v4 error";
    }
    size_t n = strlen(utf8);
    if (n >= sizeof(g_v4_err_msg)) {
        n = sizeof(g_v4_err_msg) - 1;
    }
    memcpy(g_v4_err_msg, utf8, n);
    g_v4_err_msg[n] = '\0';
}

static uint64_t bmv4_copy_bytes(const char *src, size_t src_len, uint8_t *out, uint64_t cap) {
    if (!out || cap == 0 || !src) {
        return (uint64_t)src_len;
    }
    size_t n = src_len < (size_t)cap ? src_len : (size_t)cap;
    memcpy(out, src, n);
    return (uint64_t)n;
}

static bm_handle bmv4_retain(id obj) {
    if (!obj) {
        return 0;
    }
    return (bm_handle)(uintptr_t)(__bridge_retained void *)obj;
}

static id bmv4_borrow(bm_handle handle) {
    if (handle == 0) {
        return nil;
    }
    return (__bridge id)(void *)(uintptr_t)handle;
}

static NSString *bmv4_ns_string(const uint8_t *ptr, uint64_t len) {
    if (!ptr || len == 0) {
        return @"";
    }
    NSString *s = [[NSString alloc] initWithBytes:ptr length:(NSUInteger)len encoding:NSUTF8StringEncoding];
    return s ? s : @"";
}

API_AVAILABLE(macos(26.0))
@interface BMV4TaskState : NSObject {
@public
    uint32_t kind;
    uint32_t taken;
    id<MTL4CompilerTask> task;
    id result;
    NSError *error;
}
@end

@implementation BMV4TaskState
@end

@interface BMV4IOSurface : NSObject {
@public
    IOSurfaceRef surface;
    uint64_t width;
    uint64_t height;
    uint64_t bytes_per_row;
    uint64_t bytes_per_pixel;
}
@end

@implementation BMV4IOSurface
- (void)dealloc {
    if (surface) {
        CFRelease(surface);
        surface = NULL;
    }
}
@end

API_AVAILABLE(macos(26.0))
static MTL4FunctionDescriptor *bmv4_make_fn_desc(id<MTLLibrary> lib, NSString *name, MTLFunctionConstantValues *constants) {
    MTL4LibraryFunctionDescriptor *base = [[MTL4LibraryFunctionDescriptor alloc] init];
    base.library = lib;
    base.name = name;
    if (!constants) {
        return base;
    }
    MTL4SpecializedFunctionDescriptor *spec = [[MTL4SpecializedFunctionDescriptor alloc] init];
    spec.functionDescriptor = base;
    spec.constantValues = constants;
    return spec;
}

API_AVAILABLE(macos(26.0))
static MTL4RenderPipelineDescriptor *bmv4_make_render_desc(id<MTLLibrary> lib, NSString *vs, MTLFunctionConstantValues *vs_const, NSString *fs, MTLFunctionConstantValues *fs_const, uint32_t pixel_format) {
    MTL4RenderPipelineDescriptor *desc = [[MTL4RenderPipelineDescriptor alloc] init];
    desc.vertexFunctionDescriptor = bmv4_make_fn_desc(lib, vs, vs_const);
    if (fs.length > 0) {
        desc.fragmentFunctionDescriptor = bmv4_make_fn_desc(lib, fs, fs_const);
    } else {
        desc.rasterizationEnabled = NO;
    }
    desc.colorAttachments[0].pixelFormat = (MTLPixelFormat)pixel_format;
    return desc;
}

API_AVAILABLE(macos(26.0))
static MTL4PrimitiveAccelerationStructureDescriptor *bmv4_make_tri_blas_desc(
    uint64_t vertex_gpu_addr,
    uint64_t vertex_len,
    uint64_t vertex_stride,
    uint64_t triangle_count,
    uint64_t index_gpu_addr,
    uint64_t index_len,
    uint32_t index_type
) {
    MTL4AccelerationStructureTriangleGeometryDescriptor *tri = [[MTL4AccelerationStructureTriangleGeometryDescriptor alloc] init];
    tri.vertexBuffer = MTL4BufferRangeMake(vertex_gpu_addr, vertex_len);
    tri.vertexFormat = MTLAttributeFormatFloat3;
    tri.vertexStride = (NSUInteger)vertex_stride;
    tri.triangleCount = (NSUInteger)triangle_count;
    tri.opaque = YES;
    if (index_gpu_addr != 0 && index_len > 0) {
        tri.indexBuffer = MTL4BufferRangeMake(index_gpu_addr, index_len);
        tri.indexType = (MTLIndexType)index_type;
    }
    MTL4PrimitiveAccelerationStructureDescriptor *prim = [[MTL4PrimitiveAccelerationStructureDescriptor alloc] init];
    prim.geometryDescriptors = @[tri];
    return prim;
}

static size_t bmv4_tensor_elem_size(uint32_t dt) {
    switch (dt) {
        case 3:
        case 29:
        case 33:
            return 4;
        case 16:
        case 121:
        case 37:
        case 41:
            return 2;
        case 45:
        case 49:
            return 1;
        default:
            return 0;
    }
}

static BOOL bmv4_iosurface_format(uint32_t metal_fmt, uint32_t *out_fourcc, uint64_t *out_bpp) {
    switch (metal_fmt) {
        case 70:
            *out_fourcc = 'RGBA';
            *out_bpp = 4;
            return YES;
        case 80:
            *out_fourcc = 'BGRA';
            *out_bpp = 4;
            return YES;
        case 10:
            *out_fourcc = 'L008';
            *out_bpp = 1;
            return YES;
        case 30:
            *out_fourcc = '2C08';
            *out_bpp = 2;
            return YES;
        case 115:
            *out_fourcc = 'RGhA';
            *out_bpp = 8;
            return YES;
        default:
            return NO;
    }
}

int32_t bmv4_last_error_code(void) {
    return g_v4_err_code;
}

uint64_t bmv4_last_error_copy(uint8_t *out, uint64_t cap) {
    return bmv4_copy_bytes(g_v4_err_msg, strlen(g_v4_err_msg), out, cap);
}

bm_handle bmv4_compile_library_async(bm_handle compiler, const uint8_t *src, uint64_t len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bmv4_borrow(compiler);
            if (!comp || !src || len == 0) {
                bmv4_set_error(2, @"invalid compiler or source");
                return 0;
            }
            BMV4TaskState *state = [[BMV4TaskState alloc] init];
            state->kind = 1;
            MTL4LibraryDescriptor *desc = [[MTL4LibraryDescriptor alloc] init];
            desc.source = bmv4_ns_string(src, len);
            state->task = [comp newLibraryWithDescriptor:desc completionHandler:^(id<MTLLibrary> lib, NSError *err) {
                @synchronized(state) {
                    state->result = lib;
                    state->error = err;
                }
            }];
            if (!state->task) {
                bmv4_set_error(13, @"failed to schedule library compilation");
                return 0;
            }
            return bmv4_retain(state);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_compile_compute_async(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bmv4_borrow(compiler);
            id<MTLLibrary> lib = bmv4_borrow(library);
            if (!comp || !lib || !fn_name || fn_len == 0) {
                bmv4_set_error(2, @"invalid compiler, library, or function name");
                return 0;
            }
            MTL4ComputePipelineDescriptor *desc = [[MTL4ComputePipelineDescriptor alloc] init];
            desc.computeFunctionDescriptor = bmv4_make_fn_desc(lib, bmv4_ns_string(fn_name, fn_len), nil);
            BMV4TaskState *state = [[BMV4TaskState alloc] init];
            state->kind = 2;
            state->task = [comp newComputePipelineStateWithDescriptor:desc compilerTaskOptions:nil completionHandler:^(id<MTLComputePipelineState> pso, NSError *err) {
                @synchronized(state) {
                    state->result = pso;
                    state->error = err;
                }
            }];
            if (!state->task) {
                bmv4_set_error(15, @"failed to schedule compute pipeline compilation");
                return 0;
            }
            return bmv4_retain(state);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_compile_render_async(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bmv4_borrow(compiler);
            id<MTLLibrary> lib = bmv4_borrow(library);
            if (!comp || !lib || !vs_name || vs_len == 0) {
                bmv4_set_error(2, @"invalid compiler, library, or vertex name");
                return 0;
            }
            MTL4RenderPipelineDescriptor *desc = bmv4_make_render_desc(lib, bmv4_ns_string(vs_name, vs_len), nil, bmv4_ns_string(fs_name, fs_len), nil, pixel_format);
            BMV4TaskState *state = [[BMV4TaskState alloc] init];
            state->kind = 3;
            state->task = [comp newRenderPipelineStateWithDescriptor:desc compilerTaskOptions:nil completionHandler:^(id<MTLRenderPipelineState> pso, NSError *err) {
                @synchronized(state) {
                    state->result = pso;
                    state->error = err;
                }
            }];
            if (!state->task) {
                bmv4_set_error(16, @"failed to schedule render pipeline compilation");
                return 0;
            }
            return bmv4_retain(state);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

uint32_t bmv4_task_status(bm_handle task) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            BMV4TaskState *state = bmv4_borrow(task);
            if (!state || !state->task) {
                return 0;
            }
            return (uint32_t)state->task.status;
        }
        return 0;
    }
}

void bmv4_task_wait(bm_handle task) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            BMV4TaskState *state = bmv4_borrow(task);
            if (state && state->task) {
                [state->task waitUntilCompleted];
            }
        }
    }
}

bm_handle bmv4_task_take_result(bm_handle task, uint32_t expected_kind) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            BMV4TaskState *state = bmv4_borrow(task);
            if (!state || !state->task) {
                bmv4_set_error(2, @"invalid compiler task handle");
                return 0;
            }
            if (state->kind != expected_kind) {
                bmv4_set_error(17, @"compiler task result kind mismatch");
                return 0;
            }
            [state->task waitUntilCompleted];
            id res = nil;
            NSError *err = nil;
            @synchronized(state) {
                if (state->taken) {
                    bmv4_set_error(17, @"compiler task result already taken");
                    return 0;
                }
                state->taken = 1;
                res = state->result;
                err = state->error;
                state->result = nil;
                state->error = nil;
            }
            if (!res) {
                int32_t code = expected_kind == 1 ? 13 : (expected_kind == 2 ? 15 : 16);
                bmv4_set_error(code, err ? err.localizedDescription : @"async compilation failed");
                return 0;
            }
            return bmv4_retain(res);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_serializer_new(bm_handle device, uint64_t config) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            if (!dev) {
                bmv4_set_error(2, @"invalid device handle");
                return 0;
            }
            MTL4PipelineDataSetSerializerDescriptor *desc = [[MTL4PipelineDataSetSerializerDescriptor alloc] init];
            desc.configuration = (MTL4PipelineDataSetSerializerConfiguration)config;
            id<MTL4PipelineDataSetSerializer> ser = [dev newPipelineDataSetSerializerWithDescriptor:desc];
            if (!ser) {
                bmv4_set_error(12, @"failed to create pipeline dataset serializer");
                return 0;
            }
            return bmv4_retain(ser);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_compiler_new_with_serializer(bm_handle device, bm_handle serializer) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            id<MTL4PipelineDataSetSerializer> ser = bmv4_borrow(serializer);
            if (!dev || !ser) {
                bmv4_set_error(2, @"invalid device or serializer handle");
                return 0;
            }
            MTL4CompilerDescriptor *desc = [[MTL4CompilerDescriptor alloc] init];
            desc.pipelineDataSetSerializer = ser;
            NSError *err = nil;
            id<MTL4Compiler> comp = [dev newCompilerWithDescriptor:desc error:&err];
            if (!comp) {
                bmv4_set_error(12, err ? err.localizedDescription : @"failed to create compiler with serializer");
                return 0;
            }
            return bmv4_retain(comp);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

int32_t bmv4_serializer_save_archive(bm_handle serializer, const uint8_t *path, uint64_t path_len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4PipelineDataSetSerializer> ser = bmv4_borrow(serializer);
            if (!ser || !path || path_len == 0) {
                bmv4_set_error(2, @"invalid serializer or archive path");
                return 0;
            }
            NSURL *url = [NSURL fileURLWithPath:bmv4_ns_string(path, path_len)];
            NSError *err = nil;
            if (![ser serializeAsArchiveAndFlushToURL:url error:&err]) {
                bmv4_set_error(12, err ? err.localizedDescription : @"failed to serialize pipeline archive (requires CaptureBinaries only)");
                return 0;
            }
            return 1;
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

uint64_t bmv4_serializer_script_len(bm_handle serializer) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4PipelineDataSetSerializer> ser = bmv4_borrow(serializer);
            if (!ser) {
                bmv4_set_error(2, @"invalid serializer handle");
                return 0;
            }
            NSError *err = nil;
            NSData *data = [ser serializeAsPipelinesScriptWithError:&err];
            if (!data) {
                bmv4_set_error(12, err ? err.localizedDescription : @"failed to serialize pipelines script");
                return 0;
            }
            return (uint64_t)data.length;
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

uint64_t bmv4_serializer_script_copy(bm_handle serializer, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4PipelineDataSetSerializer> ser = bmv4_borrow(serializer);
            if (!ser) {
                bmv4_set_error(2, @"invalid serializer handle");
                return 0;
            }
            NSError *err = nil;
            NSData *data = [ser serializeAsPipelinesScriptWithError:&err];
            if (!data) {
                bmv4_set_error(12, err ? err.localizedDescription : @"failed to serialize pipelines script");
                return 0;
            }
            return bmv4_copy_bytes((const char *)data.bytes, data.length, out, cap);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_archive_open(bm_handle device, const uint8_t *path, uint64_t path_len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            if (!dev || !path || path_len == 0) {
                bmv4_set_error(2, @"invalid device or archive path");
                return 0;
            }
            NSURL *url = [NSURL fileURLWithPath:bmv4_ns_string(path, path_len)];
            NSError *err = nil;
            id<MTL4Archive> arch = [dev newArchiveWithURL:url error:&err];
            if (!arch) {
                bmv4_set_error(14, err ? err.localizedDescription : @"failed to open MTL4Archive");
                return 0;
            }
            return bmv4_retain(arch);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_archive_new_compute_pipeline(bm_handle archive, bm_handle library, const uint8_t *fn_name, uint64_t fn_len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Archive> arch = bmv4_borrow(archive);
            id<MTLLibrary> lib = bmv4_borrow(library);
            if (!arch || !lib || !fn_name || fn_len == 0) {
                bmv4_set_error(2, @"invalid archive, library, or function name");
                return 0;
            }
            MTL4ComputePipelineDescriptor *desc = [[MTL4ComputePipelineDescriptor alloc] init];
            desc.computeFunctionDescriptor = bmv4_make_fn_desc(lib, bmv4_ns_string(fn_name, fn_len), nil);
            NSError *err = nil;
            id<MTLComputePipelineState> pso = [arch newComputePipelineStateWithDescriptor:desc error:&err];
            if (!pso) {
                bmv4_set_error(15, err ? err.localizedDescription : @"failed to load compute pipeline from archive");
                return 0;
            }
            return bmv4_retain(pso);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_archive_new_render_pipeline(bm_handle archive, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Archive> arch = bmv4_borrow(archive);
            id<MTLLibrary> lib = bmv4_borrow(library);
            if (!arch || !lib || !vs_name || vs_len == 0) {
                bmv4_set_error(2, @"invalid archive, library, or vertex name");
                return 0;
            }
            MTL4RenderPipelineDescriptor *desc = bmv4_make_render_desc(lib, bmv4_ns_string(vs_name, vs_len), nil, bmv4_ns_string(fs_name, fs_len), nil, pixel_format);
            NSError *err = nil;
            id<MTLRenderPipelineState> pso = [arch newRenderPipelineStateWithDescriptor:desc error:&err];
            if (!pso) {
                bmv4_set_error(16, err ? err.localizedDescription : @"failed to load render pipeline from archive");
                return 0;
            }
            return bmv4_retain(pso);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_constants_new(void) {
    @autoreleasepool {
        bmv4_clear_error();
        MTLFunctionConstantValues *vals = [[MTLFunctionConstantValues alloc] init];
        if (!vals) {
            bmv4_set_error(12, @"failed to allocate MTLFunctionConstantValues");
            return 0;
        }
        return bmv4_retain(vals);
    }
}

void bmv4_constants_set_bool(bm_handle constants, uint64_t index, uint32_t value) {
    @autoreleasepool {
        MTLFunctionConstantValues *vals = bmv4_borrow(constants);
        if (!vals) {
            return;
        }
        BOOL b = value != 0;
        [vals setConstantValue:&b type:MTLDataTypeBool atIndex:(NSUInteger)index];
    }
}

void bmv4_constants_set_u32(bm_handle constants, uint64_t index, uint32_t value) {
    @autoreleasepool {
        MTLFunctionConstantValues *vals = bmv4_borrow(constants);
        if (!vals) {
            return;
        }
        [vals setConstantValue:&value type:MTLDataTypeUInt atIndex:(NSUInteger)index];
    }
}

void bmv4_constants_set_i32(bm_handle constants, uint64_t index, int32_t value) {
    @autoreleasepool {
        MTLFunctionConstantValues *vals = bmv4_borrow(constants);
        if (!vals) {
            return;
        }
        [vals setConstantValue:&value type:MTLDataTypeInt atIndex:(NSUInteger)index];
    }
}

void bmv4_constants_set_f32(bm_handle constants, uint64_t index, float value) {
    @autoreleasepool {
        MTLFunctionConstantValues *vals = bmv4_borrow(constants);
        if (!vals) {
            return;
        }
        [vals setConstantValue:&value type:MTLDataTypeFloat atIndex:(NSUInteger)index];
    }
}

void bmv4_constants_reset(bm_handle constants) {
    @autoreleasepool {
        MTLFunctionConstantValues *vals = bmv4_borrow(constants);
        if (vals) {
            [vals reset];
        }
    }
}

bm_handle bmv4_compute_pipeline_new_specialized(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len, bm_handle constants) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bmv4_borrow(compiler);
            id<MTLLibrary> lib = bmv4_borrow(library);
            MTLFunctionConstantValues *vals = bmv4_borrow(constants);
            if (!comp || !lib || !fn_name || fn_len == 0) {
                bmv4_set_error(2, @"invalid compiler, library, or function name");
                return 0;
            }
            MTL4ComputePipelineDescriptor *desc = [[MTL4ComputePipelineDescriptor alloc] init];
            desc.computeFunctionDescriptor = bmv4_make_fn_desc(lib, bmv4_ns_string(fn_name, fn_len), vals);
            NSError *err = nil;
            id<MTLComputePipelineState> pso = [comp newComputePipelineStateWithDescriptor:desc compilerTaskOptions:nil error:&err];
            if (!pso) {
                bmv4_set_error(15, err ? err.localizedDescription : @"failed to create specialized compute pipeline");
                return 0;
            }
            return bmv4_retain(pso);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_render_pipeline_new_specialized(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, bm_handle vs_constants, const uint8_t *fs_name, uint64_t fs_len, bm_handle fs_constants, uint32_t pixel_format) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bmv4_borrow(compiler);
            id<MTLLibrary> lib = bmv4_borrow(library);
            MTLFunctionConstantValues *vs_vals = bmv4_borrow(vs_constants);
            MTLFunctionConstantValues *fs_vals = bmv4_borrow(fs_constants);
            if (!comp || !lib || !vs_name || vs_len == 0) {
                bmv4_set_error(2, @"invalid compiler, library, or vertex name");
                return 0;
            }
            MTL4RenderPipelineDescriptor *desc = bmv4_make_render_desc(lib, bmv4_ns_string(vs_name, vs_len), vs_vals, bmv4_ns_string(fs_name, fs_len), fs_vals, pixel_format);
            NSError *err = nil;
            id<MTLRenderPipelineState> pso = [comp newRenderPipelineStateWithDescriptor:desc compilerTaskOptions:nil error:&err];
            if (!pso) {
                bmv4_set_error(16, err ? err.localizedDescription : @"failed to create specialized render pipeline");
                return 0;
            }
            return bmv4_retain(pso);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_mesh_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *obj_name, uint64_t obj_len, const uint8_t *mesh_name, uint64_t mesh_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format, uint64_t max_obj_threads, uint64_t max_mesh_threads, uint64_t payload_len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bmv4_borrow(compiler);
            id<MTLLibrary> lib = bmv4_borrow(library);
            if (!comp || !lib || !mesh_name || mesh_len == 0) {
                bmv4_set_error(2, @"invalid compiler, library, or mesh function name");
                return 0;
            }
            MTL4MeshRenderPipelineDescriptor *desc = [[MTL4MeshRenderPipelineDescriptor alloc] init];
            if (obj_name && obj_len > 0) {
                desc.objectFunctionDescriptor = bmv4_make_fn_desc(lib, bmv4_ns_string(obj_name, obj_len), nil);
            }
            desc.meshFunctionDescriptor = bmv4_make_fn_desc(lib, bmv4_ns_string(mesh_name, mesh_len), nil);
            if (fs_name && fs_len > 0) {
                desc.fragmentFunctionDescriptor = bmv4_make_fn_desc(lib, bmv4_ns_string(fs_name, fs_len), nil);
            } else {
                desc.rasterizationEnabled = NO;
            }
            desc.colorAttachments[0].pixelFormat = (MTLPixelFormat)pixel_format;
            desc.maxTotalThreadsPerObjectThreadgroup = (NSUInteger)max_obj_threads;
            desc.maxTotalThreadsPerMeshThreadgroup = (NSUInteger)max_mesh_threads;
            desc.payloadMemoryLength = (NSUInteger)payload_len;
            NSError *err = nil;
            id<MTLRenderPipelineState> pso = [comp newRenderPipelineStateWithDescriptor:desc compilerTaskOptions:nil error:&err];
            if (!pso) {
                bmv4_set_error(16, err ? err.localizedDescription : @"failed to create mesh render pipeline");
                return 0;
            }
            return bmv4_retain(pso);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

void bmv4_render_encoder_set_object_arg_table(bm_handle encoder, bm_handle table) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bmv4_borrow(encoder);
            id<MTL4ArgumentTable> tbl = bmv4_borrow(table);
            if (enc && tbl) {
                [enc setArgumentTable:tbl atStages:MTLRenderStageObject];
            }
        }
    }
}

void bmv4_render_encoder_set_mesh_arg_table(bm_handle encoder, bm_handle table) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bmv4_borrow(encoder);
            id<MTL4ArgumentTable> tbl = bmv4_borrow(table);
            if (enc && tbl) {
                [enc setArgumentTable:tbl atStages:MTLRenderStageMesh];
            }
        }
    }
}

void bmv4_render_encoder_draw_mesh_threadgroups(bm_handle encoder, uint64_t gx, uint64_t gy, uint64_t gz, uint64_t ox, uint64_t oy, uint64_t oz, uint64_t mx, uint64_t my, uint64_t mz) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bmv4_borrow(encoder);
            if (enc) {
                [enc drawMeshThreadgroups:MTLSizeMake((NSUInteger)gx, (NSUInteger)gy, (NSUInteger)gz)
              threadsPerObjectThreadgroup:MTLSizeMake((NSUInteger)ox, (NSUInteger)oy, (NSUInteger)oz)
                threadsPerMeshThreadgroup:MTLSizeMake((NSUInteger)mx, (NSUInteger)my, (NSUInteger)mz)];
            }
        }
    }
}

uint32_t bmv4_device_supports_raytracing(bm_handle device) {
    @autoreleasepool {
        id<MTLDevice> dev = bmv4_borrow(device);
        if (!dev) {
            return 0;
        }
        return dev.supportsRaytracing ? 1u : 0u;
    }
}

int32_t bmv4_triangle_blas_sizes(bm_handle device, uint64_t vertex_gpu_addr, uint64_t vertex_len, uint64_t vertex_stride, uint64_t triangle_count, uint64_t index_gpu_addr, uint64_t index_len, uint32_t index_type, uint64_t *out_sizes) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            if (!dev || !out_sizes || vertex_gpu_addr == 0 || triangle_count == 0) {
                bmv4_set_error(17, @"invalid BLAS size parameters");
                return 0;
            }
            if (!dev.supportsRaytracing) {
                bmv4_set_error(4, @"device does not support raytracing");
                return 0;
            }
            MTL4PrimitiveAccelerationStructureDescriptor *prim = bmv4_make_tri_blas_desc(vertex_gpu_addr, vertex_len, vertex_stride, triangle_count, index_gpu_addr, index_len, index_type);
            MTLAccelerationStructureSizes sizes = [dev accelerationStructureSizesWithDescriptor:prim];
            out_sizes[0] = (uint64_t)sizes.accelerationStructureSize;
            out_sizes[1] = (uint64_t)sizes.buildScratchBufferSize;
            out_sizes[2] = (uint64_t)sizes.refitScratchBufferSize;
            return 1;
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_accel_struct_new(bm_handle device, uint64_t size) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            if (!dev || size == 0) {
                bmv4_set_error(17, @"invalid device or acceleration structure size");
                return 0;
            }
            id<MTLAccelerationStructure> as = [dev newAccelerationStructureWithSize:(NSUInteger)size];
            if (!as) {
                bmv4_set_error(9, @"failed to allocate acceleration structure");
                return 0;
            }
            return bmv4_retain(as);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

uint64_t bmv4_accel_struct_size(bm_handle as) {
    @autoreleasepool {
        id<MTLAccelerationStructure> obj = bmv4_borrow(as);
        return obj ? (uint64_t)obj.size : 0;
    }
}

uint64_t bmv4_accel_struct_resource_id(bm_handle as) {
    @autoreleasepool {
        id<MTLAccelerationStructure> obj = bmv4_borrow(as);
        return obj ? obj.gpuResourceID._impl : 0;
    }
}

void bmv4_arg_table_set_accel_struct(bm_handle table, uint64_t resource_id, uint32_t index) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4ArgumentTable> tbl = bmv4_borrow(table);
            if (tbl) {
                MTLResourceID rid;
                rid._impl = resource_id;
                [tbl setResource:rid atBufferIndex:index];
            }
        }
    }
}

int32_t bmv4_compute_encoder_build_triangle_blas(bm_handle encoder, bm_handle as, uint64_t vertex_gpu_addr, uint64_t vertex_len, uint64_t vertex_stride, uint64_t triangle_count, uint64_t index_gpu_addr, uint64_t index_len, uint32_t index_type, uint64_t scratch_gpu_addr, uint64_t scratch_len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4ComputeCommandEncoder> enc = bmv4_borrow(encoder);
            id<MTLAccelerationStructure> obj = bmv4_borrow(as);
            if (!enc || !obj || vertex_gpu_addr == 0 || scratch_gpu_addr == 0 || triangle_count == 0) {
                bmv4_set_error(17, @"invalid BLAS build parameters");
                return 0;
            }
            MTL4PrimitiveAccelerationStructureDescriptor *prim = bmv4_make_tri_blas_desc(vertex_gpu_addr, vertex_len, vertex_stride, triangle_count, index_gpu_addr, index_len, index_type);
            [enc buildAccelerationStructure:obj descriptor:prim scratchBuffer:MTL4BufferRangeMake(scratch_gpu_addr, scratch_len)];
            return 1;
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_tensor_new(bm_handle device, const uint64_t *dims, uint64_t rank, uint32_t data_type, uint64_t usage, uint32_t storage_mode) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            if (!dev || rank > MTL_TENSOR_MAX_RANK || (rank > 0 && !dims)) {
                bmv4_set_error(17, @"invalid tensor descriptor parameters");
                return 0;
            }
            NSInteger ns_dims[MTL_TENSOR_MAX_RANK];
            for (uint64_t i = 0; i < rank; i++) {
                ns_dims[i] = (NSInteger)dims[i];
            }
            MTLTensorExtents *ext = [[MTLTensorExtents alloc] initWithRank:(NSUInteger)rank values:(rank > 0 ? ns_dims : NULL)];
            if (!ext) {
                bmv4_set_error(17, @"failed to create MTLTensorExtents");
                return 0;
            }
            MTLTensorDescriptor *desc = [[MTLTensorDescriptor alloc] init];
            desc.dimensions = ext;
            desc.dataType = (MTLTensorDataType)data_type;
            desc.usage = (MTLTensorUsage)usage;
            desc.storageMode = (MTLStorageMode)storage_mode;
            NSError *err = nil;
            id<MTLTensor> tensor = [dev newTensorWithDescriptor:desc error:&err];
            if (!tensor) {
                bmv4_set_error(17, err ? err.localizedDescription : @"failed to create MTLTensor");
                return 0;
            }
            return bmv4_retain(tensor);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

uint64_t bmv4_tensor_rank(bm_handle tensor) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTLTensor> t = bmv4_borrow(tensor);
            return t ? (uint64_t)t.dimensions.rank : 0;
        }
        return 0;
    }
}

uint64_t bmv4_tensor_extent(bm_handle tensor, uint64_t dim) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTLTensor> t = bmv4_borrow(tensor);
            if (!t || dim >= t.dimensions.rank) {
                return 0;
            }
            NSInteger v = [t.dimensions extentAtDimensionIndex:(NSUInteger)dim];
            return v > 0 ? (uint64_t)v : 0;
        }
        return 0;
    }
}

uint64_t bmv4_tensor_resource_id(bm_handle tensor) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTLTensor> t = bmv4_borrow(tensor);
            return t ? t.gpuResourceID._impl : 0;
        }
        return 0;
    }
}

API_AVAILABLE(macos(26.0))
static BOOL bmv4_tensor_packed_layout(id<MTLTensor> t, uint64_t *out_bytes, MTLTensorExtents **out_origin, MTLTensorExtents **out_strides) {
    size_t elem = bmv4_tensor_elem_size((uint32_t)t.dataType);
    if (elem == 0) {
        return NO;
    }
    NSUInteger rank = t.dimensions.rank;
    NSInteger origin[MTL_TENSOR_MAX_RANK];
    NSInteger strides[MTL_TENSOR_MAX_RANK];
    uint64_t total = elem;
    NSInteger running = 1;
    for (NSUInteger i = 0; i < rank; i++) {
        NSInteger d = [t.dimensions extentAtDimensionIndex:i];
        if (d <= 0) {
            return NO;
        }
        origin[i] = 0;
        strides[i] = running;
        if ((uint64_t)d > UINT64_MAX / total) {
            return NO;
        }
        total *= (uint64_t)d;
        running *= d;
    }
    *out_bytes = total;
    *out_origin = [[MTLTensorExtents alloc] initWithRank:rank values:(rank > 0 ? origin : NULL)];
    *out_strides = [[MTLTensorExtents alloc] initWithRank:rank values:(rank > 0 ? strides : NULL)];
    return (*out_origin != nil && *out_strides != nil);
}

int32_t bmv4_tensor_write(bm_handle tensor, const uint8_t *src, uint64_t src_len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLTensor> t = bmv4_borrow(tensor);
            if (!t || !src) {
                bmv4_set_error(2, @"invalid tensor or source buffer");
                return 0;
            }
            if (t.storageMode != MTLStorageModeShared) {
                bmv4_set_error(17, @"tensor storage mode is not shared");
                return 0;
            }
            uint64_t total = 0;
            MTLTensorExtents *origin = nil;
            MTLTensorExtents *strides = nil;
            if (!bmv4_tensor_packed_layout(t, &total, &origin, &strides) || src_len < total) {
                bmv4_set_error(19, @"source buffer too small for tensor write");
                return 0;
            }
            [t replaceSliceOrigin:origin sliceDimensions:t.dimensions withBytes:src strides:strides];
            return 1;
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

int32_t bmv4_tensor_read(bm_handle tensor, uint8_t *dst, uint64_t dst_len) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLTensor> t = bmv4_borrow(tensor);
            if (!t || !dst) {
                bmv4_set_error(2, @"invalid tensor or destination buffer");
                return 0;
            }
            if (t.storageMode != MTLStorageModeShared) {
                bmv4_set_error(17, @"tensor storage mode is not shared");
                return 0;
            }
            uint64_t total = 0;
            MTLTensorExtents *origin = nil;
            MTLTensorExtents *strides = nil;
            if (!bmv4_tensor_packed_layout(t, &total, &origin, &strides) || dst_len < total) {
                bmv4_set_error(19, @"destination buffer too small for tensor read");
                return 0;
            }
            [t getBytes:dst strides:strides fromSliceOrigin:origin sliceDimensions:t.dimensions];
            return 1;
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bmv4_ml_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len, const uint64_t *input_dims, uint64_t rank, uint64_t buffer_index) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bmv4_borrow(compiler);
            id<MTLLibrary> lib = bmv4_borrow(library);
            if (!comp || !lib || !fn_name || fn_len == 0) {
                bmv4_set_error(2, @"invalid compiler, library, or ML function name");
                return 0;
            }
            if (![lib respondsToSelector:NSSelectorFromString(@"executableWithDeviceSelection:")]) {
                bmv4_set_error(17, @"MTL4MachineLearningPipelineState requires a compiled ML network library, not a standard MSL library");
                return 0;
            }
            MTL4MachineLearningPipelineDescriptor *desc = [[MTL4MachineLearningPipelineDescriptor alloc] init];
            desc.machineLearningFunctionDescriptor = bmv4_make_fn_desc(lib, bmv4_ns_string(fn_name, fn_len), nil);
            if (rank > 0 && input_dims && rank <= MTL_TENSOR_MAX_RANK) {
                NSInteger ns_dims[MTL_TENSOR_MAX_RANK];
                for (uint64_t i = 0; i < rank; i++) {
                    ns_dims[i] = (NSInteger)input_dims[i];
                }
                MTLTensorExtents *ext = [[MTLTensorExtents alloc] initWithRank:(NSUInteger)rank values:ns_dims];
                if (ext) {
                    [desc setInputDimensions:ext atBufferIndex:(NSInteger)buffer_index];
                }
            }
            NSError *err = nil;
            id<MTL4MachineLearningPipelineState> pso = nil;
            @try {
                pso = [comp newMachineLearningPipelineStateWithDescriptor:desc error:&err];
            } @catch (NSException *ex) {
                bmv4_set_error(17, ex.reason ? ex.reason : @"failed to create ML pipeline");
                return 0;
            }
            if (!pso) {
                bmv4_set_error(17, err ? err.localizedDescription : @"failed to create ML pipeline");
                return 0;
            }
            return bmv4_retain(pso);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

uint64_t bmv4_ml_pipeline_intermediates_size(bm_handle pipeline) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4MachineLearningPipelineState> pso = bmv4_borrow(pipeline);
            return pso ? (uint64_t)pso.intermediatesHeapSize : 0;
        }
        return 0;
    }
}

bm_handle bmv4_ml_encoder_begin(bm_handle cmd_buf) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bmv4_borrow(cmd_buf);
            if (!cb) {
                bmv4_set_error(2, @"invalid command buffer handle");
                return 0;
            }
            id<MTL4MachineLearningCommandEncoder> enc = [cb machineLearningCommandEncoder];
            if (!enc) {
                bmv4_set_error(6, @"failed to create machine learning command encoder");
                return 0;
            }
            return bmv4_retain(enc);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

void bmv4_ml_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4MachineLearningCommandEncoder> enc = bmv4_borrow(encoder);
            id<MTL4MachineLearningPipelineState> pso = bmv4_borrow(pipeline);
            if (enc && pso) {
                [enc setPipelineState:pso];
            }
        }
    }
}

void bmv4_ml_encoder_set_arg_table(bm_handle encoder, bm_handle table) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4MachineLearningCommandEncoder> enc = bmv4_borrow(encoder);
            id<MTL4ArgumentTable> tbl = bmv4_borrow(table);
            if (enc) {
                [enc setArgumentTable:tbl];
            }
        }
    }
}

void bmv4_ml_encoder_end(bm_handle encoder) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4MachineLearningCommandEncoder> enc = bmv4_borrow(encoder);
            if (enc) {
                [enc endEncoding];
            }
        }
    }
}

bm_handle bmv4_timestamp_heap_new(bm_handle device, uint64_t count) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            if (!dev || count == 0) {
                bmv4_set_error(17, @"invalid device or counter heap count");
                return 0;
            }
            MTL4CounterHeapDescriptor *desc = [[MTL4CounterHeapDescriptor alloc] init];
            desc.type = MTL4CounterHeapTypeTimestamp;
            desc.count = (NSUInteger)count;
            NSError *err = nil;
            id<MTL4CounterHeap> heap = [dev newCounterHeapWithDescriptor:desc error:&err];
            if (!heap) {
                bmv4_set_error(17, err ? err.localizedDescription : @"failed to create timestamp counter heap");
                return 0;
            }
            return bmv4_retain(heap);
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

uint64_t bmv4_timestamp_heap_count(bm_handle heap) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CounterHeap> h = bmv4_borrow(heap);
            return h ? (uint64_t)h.count : 0;
        }
        return 0;
    }
}

uint64_t bmv4_timestamp_frequency(bm_handle device) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            return dev ? [dev queryTimestampFrequency] : 0;
        }
        return 0;
    }
}

uint64_t bmv4_counter_entry_size(bm_handle device) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bmv4_borrow(device);
            return dev ? (uint64_t)[dev sizeOfCounterHeapEntry:MTL4CounterHeapTypeTimestamp] : 0;
        }
        return 0;
    }
}

void bmv4_counter_heap_invalidate(bm_handle heap, uint64_t start, uint64_t count) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CounterHeap> h = bmv4_borrow(heap);
            if (h && count > 0 && start < h.count && count <= h.count - start) {
                [h invalidateCounterRange:NSMakeRange((NSUInteger)start, (NSUInteger)count)];
            }
        }
    }
}

int32_t bmv4_timestamp_heap_resolve(bm_handle heap, uint64_t start, uint64_t count, uint64_t *out_ticks) {
    @autoreleasepool {
        bmv4_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4CounterHeap> h = bmv4_borrow(heap);
            if (!h || !out_ticks || count == 0 || start >= h.count || count > h.count - start) {
                bmv4_set_error(19, @"invalid counter heap resolve range");
                return 0;
            }
            NSData *data = [h resolveCounterRange:NSMakeRange((NSUInteger)start, (NSUInteger)count)];
            if (!data || data.length < count * sizeof(MTL4TimestampHeapEntry)) {
                bmv4_set_error(18, @"failed to resolve timestamp counter heap");
                return 0;
            }
            const MTL4TimestampHeapEntry *entries = (const MTL4TimestampHeapEntry *)data.bytes;
            for (uint64_t i = 0; i < count; i++) {
                out_ticks[i] = entries[i].timestamp;
            }
            return 1;
        }
        bmv4_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

void bmv4_cmd_buf_write_timestamp(bm_handle cmd_buf, bm_handle heap, uint64_t index) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bmv4_borrow(cmd_buf);
            id<MTL4CounterHeap> h = bmv4_borrow(heap);
            if (cb && h && index < h.count) {
                [cb writeTimestampIntoHeap:h atIndex:(NSUInteger)index];
            }
        }
    }
}

void bmv4_cmd_buf_resolve_counter_heap(bm_handle cmd_buf, bm_handle heap, uint64_t start, uint64_t count, bm_handle buffer, uint64_t offset) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bmv4_borrow(cmd_buf);
            id<MTL4CounterHeap> h = bmv4_borrow(heap);
            id<MTLBuffer> buf = bmv4_borrow(buffer);
            if (cb && h && buf && count > 0 && start < h.count && count <= h.count - start && offset < buf.length) {
                MTL4BufferRange range = MTL4BufferRangeMake(buf.gpuAddress + offset, buf.length - offset);
                [cb resolveCounterHeap:h withRange:NSMakeRange((NSUInteger)start, (NSUInteger)count) intoBuffer:range waitFence:nil updateFence:nil];
            }
        }
    }
}

void bmv4_compute_encoder_write_timestamp(bm_handle encoder, bm_handle heap, uint64_t index, uint32_t precise) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4ComputeCommandEncoder> enc = bmv4_borrow(encoder);
            id<MTL4CounterHeap> h = bmv4_borrow(heap);
            if (enc && h && index < h.count) {
                MTL4TimestampGranularity g = precise ? MTL4TimestampGranularityPrecise : MTL4TimestampGranularityRelaxed;
                [enc writeTimestampWithGranularity:g intoHeap:h atIndex:(NSUInteger)index];
            }
        }
    }
}

void bmv4_render_encoder_write_timestamp(bm_handle encoder, bm_handle heap, uint64_t index, uint64_t stage, uint32_t precise) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bmv4_borrow(encoder);
            id<MTL4CounterHeap> h = bmv4_borrow(heap);
            if (enc && h && index < h.count) {
                MTL4TimestampGranularity g = precise ? MTL4TimestampGranularityPrecise : MTL4TimestampGranularityRelaxed;
                [enc writeTimestampWithGranularity:g afterStage:(MTLRenderStages)stage intoHeap:h atIndex:(NSUInteger)index];
            }
        }
    }
}

bm_handle bmv4_iosurface_new(uint32_t pixel_format, uint64_t width, uint64_t height) {
    @autoreleasepool {
        bmv4_clear_error();
        uint32_t fourcc = 0;
        uint64_t bpp = 0;
        if (width == 0 || height == 0 || width > 16384 || height > 16384 || !bmv4_iosurface_format(pixel_format, &fourcc, &bpp)) {
            bmv4_set_error(17, @"unsupported IOSurface format or dimensions");
            return 0;
        }
        uint64_t raw_bpr = width * bpp;
        uint64_t bpr = (raw_bpr + 15u) & ~15u;
        uint64_t alloc_size = bpr * height;
        NSDictionary *props = @{
            (__bridge NSString *)kIOSurfaceWidth: @(width),
            (__bridge NSString *)kIOSurfaceHeight: @(height),
            (__bridge NSString *)kIOSurfaceBytesPerElement: @(bpp),
            (__bridge NSString *)kIOSurfaceBytesPerRow: @(bpr),
            (__bridge NSString *)kIOSurfaceAllocSize: @(alloc_size),
            (__bridge NSString *)kIOSurfacePixelFormat: @(fourcc),
        };
        IOSurfaceRef ref = IOSurfaceCreate((__bridge CFDictionaryRef)props);
        if (!ref) {
            bmv4_set_error(10, @"IOSurfaceCreate failed");
            return 0;
        }
        BMV4IOSurface *wrap = [[BMV4IOSurface alloc] init];
        wrap->surface = ref;
        wrap->width = (uint64_t)IOSurfaceGetWidth(ref);
        wrap->height = (uint64_t)IOSurfaceGetHeight(ref);
        wrap->bytes_per_row = (uint64_t)IOSurfaceGetBytesPerRow(ref);
        wrap->bytes_per_pixel = bpp;
        return bmv4_retain(wrap);
    }
}

uint64_t bmv4_iosurface_width(bm_handle surface) {
    @autoreleasepool {
        BMV4IOSurface *wrap = bmv4_borrow(surface);
        return wrap ? wrap->width : 0;
    }
}

uint64_t bmv4_iosurface_height(bm_handle surface) {
    @autoreleasepool {
        BMV4IOSurface *wrap = bmv4_borrow(surface);
        return wrap ? wrap->height : 0;
    }
}

uint64_t bmv4_iosurface_bytes_per_row(bm_handle surface) {
    @autoreleasepool {
        BMV4IOSurface *wrap = bmv4_borrow(surface);
        return wrap ? wrap->bytes_per_row : 0;
    }
}

int32_t bmv4_iosurface_write(bm_handle surface, const uint8_t *src, uint64_t len) {
    @autoreleasepool {
        bmv4_clear_error();
        BMV4IOSurface *wrap = bmv4_borrow(surface);
        if (!wrap || !wrap->surface || !src) {
            bmv4_set_error(2, @"invalid IOSurface or source buffer");
            return 0;
        }
        uint64_t row_bytes = wrap->width * wrap->bytes_per_pixel;
        if (len < row_bytes * wrap->height) {
            bmv4_set_error(19, @"source buffer too small for IOSurface write");
            return 0;
        }
        if (IOSurfaceLock(wrap->surface, 0, NULL) != 0) {
            bmv4_set_error(10, @"IOSurfaceLock failed");
            return 0;
        }
        uint8_t *base = (uint8_t *)IOSurfaceGetBaseAddress(wrap->surface);
        for (uint64_t y = 0; y < wrap->height; y++) {
            memcpy(base + y * wrap->bytes_per_row, src + y * row_bytes, (size_t)row_bytes);
        }
        IOSurfaceUnlock(wrap->surface, 0, NULL);
        return 1;
    }
}

int32_t bmv4_iosurface_read(bm_handle surface, uint8_t *dst, uint64_t len) {
    @autoreleasepool {
        bmv4_clear_error();
        BMV4IOSurface *wrap = bmv4_borrow(surface);
        if (!wrap || !wrap->surface || !dst) {
            bmv4_set_error(2, @"invalid IOSurface or destination buffer");
            return 0;
        }
        uint64_t row_bytes = wrap->width * wrap->bytes_per_pixel;
        if (len < row_bytes * wrap->height) {
            bmv4_set_error(19, @"destination buffer too small for IOSurface read");
            return 0;
        }
        if (IOSurfaceLock(wrap->surface, kIOSurfaceLockReadOnly, NULL) != 0) {
            bmv4_set_error(10, @"IOSurfaceLock failed");
            return 0;
        }
        const uint8_t *base = (const uint8_t *)IOSurfaceGetBaseAddress(wrap->surface);
        for (uint64_t y = 0; y < wrap->height; y++) {
            memcpy(dst + y * row_bytes, base + y * wrap->bytes_per_row, (size_t)row_bytes);
        }
        IOSurfaceUnlock(wrap->surface, kIOSurfaceLockReadOnly, NULL);
        return 1;
    }
}

bm_handle bmv4_texture_from_iosurface(bm_handle device, bm_handle surface, uint32_t pixel_format, uint32_t usage) {
    @autoreleasepool {
        bmv4_clear_error();
        id<MTLDevice> dev = bmv4_borrow(device);
        BMV4IOSurface *wrap = bmv4_borrow(surface);
        if (!dev || !wrap || !wrap->surface) {
            bmv4_set_error(2, @"invalid device or IOSurface handle");
            return 0;
        }
        MTLTextureDescriptor *desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:(MTLPixelFormat)pixel_format
                                                                                        width:(NSUInteger)wrap->width
                                                                                       height:(NSUInteger)wrap->height
                                                                                    mipmapped:NO];
        desc.usage = (MTLTextureUsage)usage;
        id<MTLTexture> tex = [dev newTextureWithDescriptor:desc iosurface:wrap->surface plane:0];
        if (!tex) {
            bmv4_set_error(10, @"failed to create MTLTexture from IOSurface");
            return 0;
        }
        return bmv4_retain(tex);
    }
}
