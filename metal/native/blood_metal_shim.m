// Objective-C ARC implementation of the Metal 4 shim for macOS 26+ Apple Silicon.
#import "blood_metal_shim.h"

#import <Dispatch/Dispatch.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <string.h>

static _Thread_local int32_t g_last_err_code = 0;
static _Thread_local char g_last_err_msg[512];

static void bm_clear_error(void) {
    g_last_err_code = 0;
    g_last_err_msg[0] = '\0';
}

static void bm_set_error(int32_t code, NSString *msg) {
    g_last_err_code = code;
    const char *utf8 = msg ? msg.UTF8String : "unknown error";
    size_t n = strlen(utf8);
    if (n >= sizeof(g_last_err_msg)) {
        n = sizeof(g_last_err_msg) - 1;
    }
    memcpy(g_last_err_msg, utf8, n);
    g_last_err_msg[n] = '\0';
}

static uint64_t bm_copy_bytes(const char *src, size_t src_len, uint8_t *out, uint64_t cap) {
    if (!out || cap == 0 || !src) {
        return (uint64_t)src_len;
    }
    size_t n = src_len < (size_t)cap ? src_len : (size_t)cap;
    memcpy(out, src, n);
    return (uint64_t)n;
}

static bm_handle bm_retain_obj(id obj) {
    if (!obj) {
        return 0;
    }
    return (bm_handle)(uintptr_t)(__bridge_retained void *)obj;
}

static id bm_borrow_obj(bm_handle handle) {
    if (handle == 0) {
        return nil;
    }
    return (__bridge id)(void *)(uintptr_t)handle;
}

static NSString *bm_ns_string(const uint8_t *ptr, uint64_t len) {
    if (!ptr || len == 0) {
        return @"";
    }
    return [[NSString alloc] initWithBytes:ptr length:(NSUInteger)len encoding:NSUTF8StringEncoding];
}

int32_t bm_last_error_code(void) {
    return g_last_err_code;
}

uint64_t bm_last_error_copy(uint8_t *out, uint64_t cap) {
    return bm_copy_bytes(g_last_err_msg, strlen(g_last_err_msg), out, cap);
}

bm_handle bm_device_default(void) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
        if (!dev) {
            bm_set_error(1, @"no default Metal device found");
            return 0;
        }
        return bm_retain_obj(dev);
    }
}

uint32_t bm_device_supports_metal4(bm_handle device) {
    @autoreleasepool {
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev) {
            return 0;
        }
        if (@available(macOS 26.0, *)) {
            return [dev supportsFamily:MTLGPUFamilyMetal4] ? 1u : 0u;
        }
        return 0;
    }
}

uint64_t bm_device_copy_name(bm_handle device, uint8_t *out, uint64_t cap) {
    @autoreleasepool {
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev || !dev.name) {
            return 0;
        }
        const char *utf8 = dev.name.UTF8String;
        return bm_copy_bytes(utf8, strlen(utf8), out, cap);
    }
}

void bm_release(bm_handle handle) {
    @autoreleasepool {
        if (handle == 0) {
            return;
        }
        id obj = (__bridge_transfer id)(void *)(uintptr_t)handle;
        (void)obj;
    }
}

bm_handle bm_command_queue_new(bm_handle device) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bm_borrow_obj(device);
            if (!dev) {
                bm_set_error(2, @"invalid device handle");
                return 0;
            }
            id<MTL4CommandQueue> q = [dev newMTL4CommandQueue];
            if (!q) {
                bm_set_error(3, @"failed to create MTL4CommandQueue");
                return 0;
            }
            return bm_retain_obj(q);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

void bm_command_queue_add_residency_set(bm_handle queue, bm_handle set) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandQueue> q = bm_borrow_obj(queue);
            id<MTLResidencySet> rs = bm_borrow_obj(set);
            if (q && rs) {
                [q addResidencySet:rs];
            }
        }
    }
}

void bm_command_queue_remove_residency_set(bm_handle queue, bm_handle set) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandQueue> q = bm_borrow_obj(queue);
            id<MTLResidencySet> rs = bm_borrow_obj(set);
            if (q && rs) {
                [q removeResidencySet:rs];
            }
        }
    }
}

void bm_command_queue_commit(bm_handle queue, bm_handle cmd_buf) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandQueue> q = bm_borrow_obj(queue);
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            if (q && cb) {
                id<MTL4CommandBuffer> cbs[1] = {cb};
                [q commit:cbs count:1];
            }
        }
    }
}

void bm_command_queue_signal_event(bm_handle queue, bm_handle event, uint64_t value) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandQueue> q = bm_borrow_obj(queue);
            id<MTLSharedEvent> ev = bm_borrow_obj(event);
            if (q && ev) {
                [q signalEvent:ev value:value];
            }
        }
    }
}

void bm_command_queue_wait_drawable(bm_handle queue, bm_handle drawable) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandQueue> q = bm_borrow_obj(queue);
            id<MTLDrawable> dr = bm_borrow_obj(drawable);
            if (q && dr) {
                [q waitForDrawable:dr];
            }
        }
    }
}

void bm_command_queue_signal_drawable(bm_handle queue, bm_handle drawable) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandQueue> q = bm_borrow_obj(queue);
            id<MTLDrawable> dr = bm_borrow_obj(drawable);
            if (q && dr) {
                [q signalDrawable:dr];
            }
        }
    }
}

bm_handle bm_command_allocator_new(bm_handle device) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bm_borrow_obj(device);
            if (!dev) {
                bm_set_error(2, @"invalid device handle");
                return 0;
            }
            id<MTL4CommandAllocator> alloc = [dev newCommandAllocator];
            if (!alloc) {
                bm_set_error(5, @"failed to create MTL4CommandAllocator");
                return 0;
            }
            return bm_retain_obj(alloc);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

void bm_command_allocator_reset(bm_handle allocator) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandAllocator> alloc = bm_borrow_obj(allocator);
            if (alloc) {
                [alloc reset];
            }
        }
    }
}

bm_handle bm_command_buffer_new(bm_handle device) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bm_borrow_obj(device);
            if (!dev) {
                bm_set_error(2, @"invalid device handle");
                return 0;
            }
            id<MTL4CommandBuffer> cb = [dev newCommandBuffer];
            if (!cb) {
                bm_set_error(6, @"failed to create MTL4CommandBuffer");
                return 0;
            }
            return bm_retain_obj(cb);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

void bm_command_buffer_begin(bm_handle cmd_buf, bm_handle allocator) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            id<MTL4CommandAllocator> alloc = bm_borrow_obj(allocator);
            if (cb && alloc) {
                [cb beginCommandBufferWithAllocator:alloc];
            }
        }
    }
}

void bm_command_buffer_end(bm_handle cmd_buf) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            if (cb) {
                [cb endCommandBuffer];
            }
        }
    }
}

bm_handle bm_residency_set_new(bm_handle device) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 15.0, *)) {
            id<MTLDevice> dev = bm_borrow_obj(device);
            if (!dev) {
                bm_set_error(2, @"invalid device handle");
                return 0;
            }
            MTLResidencySetDescriptor *desc = [[MTLResidencySetDescriptor alloc] init];
            NSError *err = nil;
            id<MTLResidencySet> rs = [dev newResidencySetWithDescriptor:desc error:&err];
            if (!rs) {
                bm_set_error(7, err ? err.localizedDescription : @"failed to create MTLResidencySet");
                return 0;
            }
            return bm_retain_obj(rs);
        }
        bm_set_error(4, @"MTLResidencySet requires macOS 15.0+");
        return 0;
    }
}

void bm_residency_set_add(bm_handle set, bm_handle allocation) {
    @autoreleasepool {
        if (@available(macOS 15.0, *)) {
            id<MTLResidencySet> rs = bm_borrow_obj(set);
            id<MTLAllocation> alloc = bm_borrow_obj(allocation);
            if (rs && alloc) {
                [rs addAllocation:alloc];
            }
        }
    }
}

void bm_residency_set_remove(bm_handle set, bm_handle allocation) {
    @autoreleasepool {
        if (@available(macOS 15.0, *)) {
            id<MTLResidencySet> rs = bm_borrow_obj(set);
            id<MTLAllocation> alloc = bm_borrow_obj(allocation);
            if (rs && alloc) {
                [rs removeAllocation:alloc];
            }
        }
    }
}

void bm_residency_set_commit(bm_handle set) {
    @autoreleasepool {
        if (@available(macOS 15.0, *)) {
            id<MTLResidencySet> rs = bm_borrow_obj(set);
            if (rs) {
                [rs commit];
            }
        }
    }
}

bm_handle bm_arg_table_new(bm_handle device, uint32_t max_buffers, uint32_t max_textures, uint32_t max_samplers) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bm_borrow_obj(device);
            if (!dev) {
                bm_set_error(2, @"invalid device handle");
                return 0;
            }
            MTL4ArgumentTableDescriptor *desc = [[MTL4ArgumentTableDescriptor alloc] init];
            desc.maxBufferBindCount = max_buffers;
            desc.maxTextureBindCount = max_textures;
            desc.maxSamplerStateBindCount = max_samplers;
            NSError *err = nil;
            id<MTL4ArgumentTable> tbl = [dev newArgumentTableWithDescriptor:desc error:&err];
            if (!tbl) {
                bm_set_error(8, err ? err.localizedDescription : @"failed to create MTL4ArgumentTable");
                return 0;
            }
            return bm_retain_obj(tbl);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

void bm_arg_table_set_address(bm_handle table, uint64_t gpu_address, uint32_t index) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4ArgumentTable> tbl = bm_borrow_obj(table);
            if (tbl) {
                [tbl setAddress:(MTLGPUAddress)gpu_address atIndex:index];
            }
        }
    }
}

void bm_arg_table_set_texture(bm_handle table, uint64_t resource_id, uint32_t index) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4ArgumentTable> tbl = bm_borrow_obj(table);
            if (tbl) {
                MTLResourceID rid;
                rid._impl = resource_id;
                [tbl setTexture:rid atIndex:index];
            }
        }
    }
}

bm_handle bm_buffer_new(bm_handle device, uint64_t len_bytes) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev) {
            bm_set_error(2, @"invalid device handle");
            return 0;
        }
        id<MTLBuffer> buf = [dev newBufferWithLength:(NSUInteger)len_bytes options:MTLResourceStorageModeShared];
        if (!buf) {
            bm_set_error(9, @"failed to allocate MTLBuffer");
            return 0;
        }
        return bm_retain_obj(buf);
    }
}

uint64_t bm_buffer_gpu_address(bm_handle buffer) {
    @autoreleasepool {
        id<MTLBuffer> buf = bm_borrow_obj(buffer);
        return buf ? (uint64_t)buf.gpuAddress : 0;
    }
}

uint64_t bm_buffer_length(bm_handle buffer) {
    @autoreleasepool {
        id<MTLBuffer> buf = bm_borrow_obj(buffer);
        return buf ? (uint64_t)buf.length : 0;
    }
}

void bm_buffer_write(bm_handle buffer, uint64_t offset, const uint8_t *src, uint64_t len) {
    id<MTLBuffer> buf = bm_borrow_obj(buffer);
    if (!buf || !src || len == 0) {
        return;
    }
    uint64_t buf_len = (uint64_t)buf.length;
    if (offset >= buf_len) {
        return;
    }
    uint64_t avail = buf_len - offset;
    uint64_t n = len < avail ? len : avail;
    memcpy((uint8_t *)buf.contents + offset, src, (size_t)n);
}

void bm_buffer_read(bm_handle buffer, uint64_t offset, uint8_t *dst, uint64_t len) {
    id<MTLBuffer> buf = bm_borrow_obj(buffer);
    if (!buf || !dst || len == 0) {
        return;
    }
    uint64_t buf_len = (uint64_t)buf.length;
    if (offset >= buf_len) {
        return;
    }
    uint64_t avail = buf_len - offset;
    uint64_t n = len < avail ? len : avail;
    memcpy(dst, (const uint8_t *)buf.contents + offset, (size_t)n);
}

bm_handle bm_texture_new_2d(bm_handle device, uint32_t pixel_format, uint64_t width, uint64_t height, uint32_t usage) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev) {
            bm_set_error(2, @"invalid device handle");
            return 0;
        }
        MTLTextureDescriptor *desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:(MTLPixelFormat)pixel_format
                                                                                        width:(NSUInteger)width
                                                                                       height:(NSUInteger)height
                                                                                    mipmapped:NO];
        desc.storageMode = MTLStorageModeShared;
        desc.usage = (MTLTextureUsage)usage;
        id<MTLTexture> tex = [dev newTextureWithDescriptor:desc];
        if (!tex) {
            bm_set_error(10, @"failed to create MTLTexture");
            return 0;
        }
        return bm_retain_obj(tex);
    }
}

uint64_t bm_texture_resource_id(bm_handle texture) {
    @autoreleasepool {
        id<MTLTexture> tex = bm_borrow_obj(texture);
        return tex ? tex.gpuResourceID._impl : 0;
    }
}

uint64_t bm_texture_width(bm_handle texture) {
    @autoreleasepool {
        id<MTLTexture> tex = bm_borrow_obj(texture);
        return tex ? (uint64_t)tex.width : 0;
    }
}

uint64_t bm_texture_height(bm_handle texture) {
    @autoreleasepool {
        id<MTLTexture> tex = bm_borrow_obj(texture);
        return tex ? (uint64_t)tex.height : 0;
    }
}

int32_t bm_texture_read_rgba(bm_handle texture, uint8_t *dst, uint64_t dst_len, uint64_t bytes_per_row, uint64_t width, uint64_t height) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLTexture> tex = bm_borrow_obj(texture);
        if (!tex) {
            bm_set_error(2, @"invalid texture handle");
            return 0;
        }
        if (width == 0 || height == 0 || width > tex.width || height > tex.height) {
            bm_set_error(17, @"texture read region exceeds texture bounds");
            return 0;
        }
        if (tex.pixelFormat != MTLPixelFormatRGBA8Unorm) {
            bm_set_error(17, @"texture readback requires Rgba8Unorm format");
            return 0;
        }
        uint64_t min_row = width * 4u;
        if (bytes_per_row < min_row) {
            bm_set_error(17, @"bytes_per_row is smaller than width * 4");
            return 0;
        }
        if (height == 0 || bytes_per_row > dst_len / height) {
            bm_set_error(17, @"destination buffer is too small for texture readback");
            return 0;
        }
        if (!dst) {
            bm_set_error(17, @"destination buffer is null");
            return 0;
        }
        MTLRegion region = MTLRegionMake2D(0, 0, (NSUInteger)width, (NSUInteger)height);
        [tex getBytes:dst bytesPerRow:(NSUInteger)bytes_per_row fromRegion:region mipmapLevel:0];
        return 1;
    }
}

bm_handle bm_event_new(bm_handle device) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev) {
            bm_set_error(2, @"invalid device handle");
            return 0;
        }
        id<MTLSharedEvent> ev = [dev newSharedEvent];
        if (!ev) {
            bm_set_error(11, @"failed to create MTLSharedEvent");
            return 0;
        }
        return bm_retain_obj(ev);
    }
}

uint64_t bm_event_signaled_value(bm_handle event) {
    id<MTLSharedEvent> ev = bm_borrow_obj(event);
    return ev ? ev.signaledValue : 0;
}

int32_t bm_event_wait(bm_handle event, uint64_t value, uint64_t timeout_ms) {
    @autoreleasepool {
        id<MTLSharedEvent> ev = bm_borrow_obj(event);
        if (!ev) {
            return 0;
        }
        if (ev.signaledValue >= value) {
            return 1;
        }
        return [ev waitUntilSignaledValue:value timeoutMS:timeout_ms] ? 1 : 0;
    }
}

bm_handle bm_compiler_new(bm_handle device) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTLDevice> dev = bm_borrow_obj(device);
            if (!dev) {
                bm_set_error(2, @"invalid device handle");
                return 0;
            }
            MTL4CompilerDescriptor *desc = [[MTL4CompilerDescriptor alloc] init];
            NSError *err = nil;
            id<MTL4Compiler> compiler = [dev newCompilerWithDescriptor:desc error:&err];
            if (!compiler) {
                bm_set_error(12, err ? err.localizedDescription : @"failed to create MTL4Compiler");
                return 0;
            }
            return bm_retain_obj(compiler);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bm_library_new_source(bm_handle compiler, bm_handle device, const uint8_t *src, uint64_t len) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bm_borrow_obj(compiler);
            id<MTLDevice> dev = bm_borrow_obj(device);
            if (!comp || !dev) {
                bm_set_error(2, @"invalid compiler or device handle");
                return 0;
            }
            MTL4LibraryDescriptor *desc = [[MTL4LibraryDescriptor alloc] init];
            desc.source = bm_ns_string(src, len);
            NSError *err = nil;
            id<MTLLibrary> lib = [comp newLibraryWithDescriptor:desc error:&err];
            if (!lib) {
                bm_set_error(13, err ? err.localizedDescription : @"failed to compile MSL library");
                return 0;
            }
            return bm_retain_obj(lib);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bm_library_new_data(bm_handle device, const uint8_t *data, uint64_t len) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev || !data || len == 0) {
            bm_set_error(2, @"invalid device or library data");
            return 0;
        }
        dispatch_data_t dd = dispatch_data_create(data, (size_t)len, dispatch_get_main_queue(), DISPATCH_DATA_DESTRUCTOR_DEFAULT);
        NSError *err = nil;
        id<MTLLibrary> lib = [dev newLibraryWithData:dd error:&err];
        if (!lib) {
            bm_set_error(14, err ? err.localizedDescription : @"failed to load metallib data");
            return 0;
        }
        return bm_retain_obj(lib);
    }
}

bm_handle bm_compute_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *fn_name, uint64_t fn_len) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bm_borrow_obj(compiler);
            id<MTLLibrary> lib = bm_borrow_obj(library);
            if (!comp || !lib) {
                bm_set_error(2, @"invalid compiler or library handle");
                return 0;
            }
            MTL4LibraryFunctionDescriptor *fn_desc = [[MTL4LibraryFunctionDescriptor alloc] init];
            fn_desc.library = lib;
            fn_desc.name = bm_ns_string(fn_name, fn_len);
            MTL4ComputePipelineDescriptor *pipe_desc = [[MTL4ComputePipelineDescriptor alloc] init];
            pipe_desc.computeFunctionDescriptor = fn_desc;
            NSError *err = nil;
            id<MTLComputePipelineState> pso = [comp newComputePipelineStateWithDescriptor:pipe_desc compilerTaskOptions:nil error:&err];
            if (!pso) {
                bm_set_error(15, err ? err.localizedDescription : @"failed to create compute pipeline");
                return 0;
            }
            return bm_retain_obj(pso);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bm_render_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bm_borrow_obj(compiler);
            id<MTLLibrary> lib = bm_borrow_obj(library);
            if (!comp || !lib) {
                bm_set_error(2, @"invalid compiler or library handle");
                return 0;
            }
            MTL4LibraryFunctionDescriptor *vs_desc = [[MTL4LibraryFunctionDescriptor alloc] init];
            vs_desc.library = lib;
            vs_desc.name = bm_ns_string(vs_name, vs_len);
            MTL4LibraryFunctionDescriptor *fs_desc = [[MTL4LibraryFunctionDescriptor alloc] init];
            fs_desc.library = lib;
            fs_desc.name = bm_ns_string(fs_name, fs_len);
            MTL4RenderPipelineDescriptor *pipe_desc = [[MTL4RenderPipelineDescriptor alloc] init];
            pipe_desc.vertexFunctionDescriptor = vs_desc;
            pipe_desc.fragmentFunctionDescriptor = fs_desc;
            pipe_desc.colorAttachments[0].pixelFormat = (MTLPixelFormat)pixel_format;
            pipe_desc.colorAttachments[0].blendingState = MTL4BlendStateEnabled;
            pipe_desc.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
            pipe_desc.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
            pipe_desc.colorAttachments[0].sourceAlphaBlendFactor = MTLBlendFactorOne;
            pipe_desc.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
            NSError *err = nil;
            id<MTLRenderPipelineState> pso = [comp newRenderPipelineStateWithDescriptor:pipe_desc compilerTaskOptions:nil error:&err];
            if (!pso) {
                bm_set_error(16, err ? err.localizedDescription : @"failed to create render pipeline");
                return 0;
            }
            return bm_retain_obj(pso);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

bm_handle bm_compute_encoder_begin(bm_handle cmd_buf) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            if (!cb) {
                return 0;
            }
            id<MTL4ComputeCommandEncoder> enc = [cb computeCommandEncoder];
            return bm_retain_obj(enc);
        }
        return 0;
    }
}

void bm_compute_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4ComputeCommandEncoder> enc = bm_borrow_obj(encoder);
            id<MTLComputePipelineState> pso = bm_borrow_obj(pipeline);
            if (enc && pso) {
                [enc setComputePipelineState:pso];
            }
        }
    }
}

void bm_compute_encoder_set_arg_table(bm_handle encoder, bm_handle table) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4ComputeCommandEncoder> enc = bm_borrow_obj(encoder);
            id<MTL4ArgumentTable> tbl = bm_borrow_obj(table);
            if (enc && tbl) {
                [enc setArgumentTable:tbl];
            }
        }
    }
}

void bm_compute_encoder_dispatch_threads(bm_handle encoder, uint64_t gx, uint64_t gy, uint64_t gz, uint64_t tx, uint64_t ty, uint64_t tz) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4ComputeCommandEncoder> enc = bm_borrow_obj(encoder);
            if (enc) {
                [enc dispatchThreads:MTLSizeMake((NSUInteger)gx, (NSUInteger)gy, (NSUInteger)gz)
               threadsPerThreadgroup:MTLSizeMake((NSUInteger)tx, (NSUInteger)ty, (NSUInteger)tz)];
            }
        }
    }
}

void bm_compute_encoder_end(bm_handle encoder) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4ComputeCommandEncoder> enc = bm_borrow_obj(encoder);
            if (enc) {
                [enc endEncoding];
            }
        }
    }
}

bm_handle bm_render_encoder_begin(bm_handle cmd_buf, const bm_render_pass_desc *desc) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            if (!cb || !desc) {
                return 0;
            }
            id<MTLTexture> tex = bm_borrow_obj(desc->target_texture);
            if (!tex) {
                return 0;
            }
            MTL4RenderPassDescriptor *rp = [[MTL4RenderPassDescriptor alloc] init];
            rp.colorAttachments[0].texture = tex;
            rp.colorAttachments[0].loadAction = (MTLLoadAction)desc->load_action;
            rp.colorAttachments[0].storeAction = (MTLStoreAction)desc->store_action;
            rp.colorAttachments[0].clearColor = MTLClearColorMake(desc->clear.r, desc->clear.g, desc->clear.b, desc->clear.a);
            id<MTL4RenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
            return bm_retain_obj(enc);
        }
        return 0;
    }
}

void bm_render_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bm_borrow_obj(encoder);
            id<MTLRenderPipelineState> pso = bm_borrow_obj(pipeline);
            if (enc && pso) {
                [enc setRenderPipelineState:pso];
            }
        }
    }
}

void bm_render_encoder_set_viewport(bm_handle encoder, const bm_viewport *vp) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bm_borrow_obj(encoder);
            if (enc && vp) {
                MTLViewport mvp = {vp->origin_x, vp->origin_y, vp->width, vp->height, vp->z_near, vp->z_far};
                [enc setViewport:mvp];
            }
        }
    }
}

void bm_render_encoder_set_vertex_arg_table(bm_handle encoder, bm_handle table) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bm_borrow_obj(encoder);
            id<MTL4ArgumentTable> tbl = bm_borrow_obj(table);
            if (enc && tbl) {
                [enc setArgumentTable:tbl atStages:MTLRenderStageVertex];
            }
        }
    }
}

void bm_render_encoder_set_fragment_arg_table(bm_handle encoder, bm_handle table) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bm_borrow_obj(encoder);
            id<MTL4ArgumentTable> tbl = bm_borrow_obj(table);
            if (enc && tbl) {
                [enc setArgumentTable:tbl atStages:MTLRenderStageFragment];
            }
        }
    }
}

void bm_render_encoder_draw(bm_handle encoder, uint32_t primitive_type, uint64_t vertex_start, uint64_t vertex_count, uint64_t instance_count) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bm_borrow_obj(encoder);
            if (enc) {
                [enc drawPrimitives:(MTLPrimitiveType)primitive_type
                        vertexStart:(NSUInteger)vertex_start
                        vertexCount:(NSUInteger)vertex_count
                      instanceCount:(NSUInteger)instance_count];
            }
        }
    }
}

void bm_render_encoder_end(bm_handle encoder) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4RenderCommandEncoder> enc = bm_borrow_obj(encoder);
            if (enc) {
                [enc endEncoding];
            }
        }
    }
}
