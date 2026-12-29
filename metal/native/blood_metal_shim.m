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

@interface BMFeedbackState : NSObject {
@public
    uint32_t has_result;
    int32_t error_code;
    double gpu_time_ms;
    double gpu_start_time_s;
    double gpu_end_time_s;
    char error_msg[512];
}
@end

@implementation BMFeedbackState
@end

static uint64_t bm_copy_bytes(const char *src, size_t src_len, uint8_t *out, uint64_t cap) {
    if (!out || cap == 0 || !src) {
        return (uint64_t)src_len;
    }
    size_t n = src_len < (size_t)cap ? src_len : (size_t)cap;
    memcpy(out, src, n);
    return (uint64_t)n;
}

#define BM_BORROW(T, h) ((__bridge __unsafe_unretained T)(void *)(uintptr_t)(h))

static bm_handle bm_retain_obj(__unsafe_unretained id obj) {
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
    if (__builtin_expect(handle == 0, 0)) {
        return;
    }
    id obj = (__bridge_transfer id)(void *)(uintptr_t)handle;
    (void)obj;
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

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_command_queue_add_residency_set(bm_handle queue, bm_handle set) {
    if (__builtin_expect(!queue || !set, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTLResidencySet> rs = BM_BORROW(id<MTLResidencySet>, set);
    [q addResidencySet:rs];
}

void bm_command_queue_remove_residency_set(bm_handle queue, bm_handle set) {
    if (__builtin_expect(!queue || !set, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTLResidencySet> rs = BM_BORROW(id<MTLResidencySet>, set);
    [q removeResidencySet:rs];
}

void bm_command_queue_commit(bm_handle queue, bm_handle cmd_buf) {
    if (__builtin_expect(!queue || !cmd_buf, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTL4CommandBuffer> cb = BM_BORROW(id<MTL4CommandBuffer>, cmd_buf);
    [q commit:&cb count:1];
}

void bm_command_queue_commit_release(bm_handle queue, bm_handle cmd_buf) {
    if (__builtin_expect(!cmd_buf, 0)) {
        return;
    }
    id<MTL4CommandBuffer> owned = (__bridge_transfer id<MTL4CommandBuffer>)(void *)(uintptr_t)cmd_buf;
    if (__builtin_expect(queue != 0, 1)) {
        __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
        __unsafe_unretained id<MTL4CommandBuffer> cb = owned;
        [q commit:&cb count:1];
    }
}

void bm_command_queue_commit_many(bm_handle queue, const uint64_t *handles, uint64_t count) {
    if (__builtin_expect(!queue || !handles || count == 0 || count > BM_MAX_COMMIT_BATCH, 0)) {
        bm_set_error(17, @"invalid command queue commit batch");
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTL4CommandBuffer> cbs[BM_MAX_COMMIT_BATCH];
    for (uint64_t i = 0; i < count; i++) {
        if (__builtin_expect(handles[i] == 0, 0)) {
            bm_set_error(2, @"invalid command buffer in commit batch");
            return;
        }
        cbs[i] = BM_BORROW(id<MTL4CommandBuffer>, handles[i]);
    }
    [q commit:cbs count:(NSUInteger)count];
}

#pragma clang diagnostic pop

void bm_command_queue_commit_with_feedback(bm_handle queue, bm_handle cmd_buf, bm_handle feedback) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandQueue> q = bm_borrow_obj(queue);
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            BMFeedbackState *st = bm_borrow_obj(feedback);
            if (!q || !cb || !st) {
                bm_set_error(2, @"invalid handle in commit with feedback");
                return;
            }
            @synchronized(st) {
                st->has_result = 0;
                st->error_code = 0;
                st->gpu_time_ms = 0.0;
                st->gpu_start_time_s = 0.0;
                st->gpu_end_time_s = 0.0;
                st->error_msg[0] = '\0';
            }
            MTL4CommitOptions *opts = [[MTL4CommitOptions alloc] init];
            [opts addFeedbackHandler:^(id<MTL4CommitFeedback> fb) {
                @synchronized(st) {
                    if (fb.error) {
                        st->error_code = 18;
                        const char *msg = fb.error.localizedDescription.UTF8String;
                        strncpy(st->error_msg, msg ? msg : "GPU execution error", sizeof(st->error_msg) - 1);
                        st->error_msg[sizeof(st->error_msg) - 1] = '\0';
                    } else {
                        st->error_code = 0;
                        st->error_msg[0] = '\0';
                    }
                    st->gpu_start_time_s = fb.GPUStartTime;
                    st->gpu_end_time_s = fb.GPUEndTime;
                    double elapsed = (fb.GPUEndTime - fb.GPUStartTime) * 1000.0;
                    st->gpu_time_ms = elapsed > 0.0 ? elapsed : 0.0;
                    st->has_result = 1;
                }
            }];
            id<MTL4CommandBuffer> cbs[1] = {cb};
            [q commit:cbs count:1 options:opts];
            return;
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
    }
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_command_queue_signal_event(bm_handle queue, bm_handle event, uint64_t value) {
    if (__builtin_expect(!queue || !event, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTLSharedEvent> ev = BM_BORROW(id<MTLSharedEvent>, event);
    [q signalEvent:ev value:value];
}

void bm_command_queue_wait_event(bm_handle queue, bm_handle event, uint64_t value) {
    if (__builtin_expect(!queue || !event, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTLSharedEvent> ev = BM_BORROW(id<MTLSharedEvent>, event);
    [q waitForEvent:ev value:value];
}

void bm_frame_begin(bm_handle allocator, bm_handle cmd_buf) {
    if (__builtin_expect(!allocator || !cmd_buf, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandAllocator> alloc = BM_BORROW(id<MTL4CommandAllocator>, allocator);
    __unsafe_unretained id<MTL4CommandBuffer> cb = BM_BORROW(id<MTL4CommandBuffer>, cmd_buf);
    [alloc reset];
    [cb beginCommandBufferWithAllocator:alloc];
}

void bm_frame_commit_and_signal(bm_handle queue, bm_handle cmd_buf, bm_handle event, uint64_t value) {
    if (__builtin_expect(!queue || !cmd_buf, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTL4CommandBuffer> cb = BM_BORROW(id<MTL4CommandBuffer>, cmd_buf);
    [cb endCommandBuffer];
    [q commit:&cb count:1];
    if (event != 0) {
        __unsafe_unretained id<MTLSharedEvent> ev = BM_BORROW(id<MTLSharedEvent>, event);
        [q signalEvent:ev value:value];
    }
}

bm_handle bm_fence_new(bm_handle device) {
    @autoreleasepool {
        bm_clear_error();
        __unsafe_unretained id<MTLDevice> dev = BM_BORROW(id<MTLDevice>, device);
        if (!dev) {
            bm_set_error(2, @"invalid device handle");
            return 0;
        }
        id<MTLFence> f = [dev newFence];
        if (!f) {
            bm_set_error(11, @"failed to create MTLFence");
            return 0;
        }
        return bm_retain_obj(f);
    }
}

void bm_command_encoder_update_fence(bm_handle encoder, bm_handle fence, uint64_t after_stages) {
    if (__builtin_expect(!encoder || !fence, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandEncoder> enc = BM_BORROW(id<MTL4CommandEncoder>, encoder);
    __unsafe_unretained id<MTLFence> f = BM_BORROW(id<MTLFence>, fence);
    [enc updateFence:f afterEncoderStages:(MTLStages)after_stages];
}

void bm_command_encoder_wait_fence(bm_handle encoder, bm_handle fence, uint64_t before_stages) {
    if (__builtin_expect(!encoder || !fence, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandEncoder> enc = BM_BORROW(id<MTL4CommandEncoder>, encoder);
    __unsafe_unretained id<MTLFence> f = BM_BORROW(id<MTLFence>, fence);
    [enc waitForFence:f beforeEncoderStages:(MTLStages)before_stages];
}

void bm_command_encoder_barrier_after_queue(bm_handle encoder, uint64_t after_queue_stages, uint64_t before_stages, uint64_t visibility_options) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandEncoder> enc = BM_BORROW(id<MTL4CommandEncoder>, encoder);
    [enc barrierAfterQueueStages:(MTLStages)after_queue_stages
                    beforeStages:(MTLStages)before_stages
               visibilityOptions:(MTL4VisibilityOptions)visibility_options];
}

void bm_command_encoder_barrier_before_queue(bm_handle encoder, uint64_t after_stages, uint64_t before_queue_stages, uint64_t visibility_options) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandEncoder> enc = BM_BORROW(id<MTL4CommandEncoder>, encoder);
    [enc barrierAfterStages:(MTLStages)after_stages
          beforeQueueStages:(MTLStages)before_queue_stages
          visibilityOptions:(MTL4VisibilityOptions)visibility_options];
}

void bm_command_queue_wait_drawable(bm_handle queue, bm_handle drawable) {
    if (__builtin_expect(!queue || !drawable, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTLDrawable> dr = BM_BORROW(id<MTLDrawable>, drawable);
    [q waitForDrawable:dr];
}

void bm_command_queue_signal_drawable(bm_handle queue, bm_handle drawable) {
    if (__builtin_expect(!queue || !drawable, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandQueue> q = BM_BORROW(id<MTL4CommandQueue>, queue);
    __unsafe_unretained id<MTLDrawable> dr = BM_BORROW(id<MTLDrawable>, drawable);
    [q signalDrawable:dr];
}

#pragma clang diagnostic pop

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

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_command_allocator_reset(bm_handle allocator) {
    if (__builtin_expect(!allocator, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandAllocator> alloc = BM_BORROW(id<MTL4CommandAllocator>, allocator);
    [alloc reset];
}

#pragma clang diagnostic pop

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

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_command_buffer_begin(bm_handle cmd_buf, bm_handle allocator) {
    if (__builtin_expect(!cmd_buf || !allocator, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandBuffer> cb = BM_BORROW(id<MTL4CommandBuffer>, cmd_buf);
    __unsafe_unretained id<MTL4CommandAllocator> alloc = BM_BORROW(id<MTL4CommandAllocator>, allocator);
    [cb beginCommandBufferWithAllocator:alloc];
}

void bm_command_buffer_end(bm_handle cmd_buf) {
    if (__builtin_expect(!cmd_buf, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandBuffer> cb = BM_BORROW(id<MTL4CommandBuffer>, cmd_buf);
    [cb endCommandBuffer];
}

void bm_command_buffer_use_residency_set(bm_handle cmd_buf, bm_handle set) {
    if (__builtin_expect(!cmd_buf || !set, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandBuffer> cb = BM_BORROW(id<MTL4CommandBuffer>, cmd_buf);
    __unsafe_unretained id<MTLResidencySet> rs = BM_BORROW(id<MTLResidencySet>, set);
    [cb useResidencySet:rs];
}

#pragma clang diagnostic pop

void bm_command_buffer_set_label(bm_handle cmd_buf, const uint8_t *label, uint64_t len) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            if (cb) {
                cb.label = bm_ns_string(label, len);
            }
        }
    }
}

void bm_command_buffer_push_debug_group(bm_handle cmd_buf, const uint8_t *label, uint64_t len) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            if (cb) {
                [cb pushDebugGroup:bm_ns_string(label, len)];
            }
        }
    }
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_command_buffer_pop_debug_group(bm_handle cmd_buf) {
    if (__builtin_expect(!cmd_buf, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandBuffer> cb = BM_BORROW(id<MTL4CommandBuffer>, cmd_buf);
    [cb popDebugGroup];
}

#pragma clang diagnostic pop

void bm_command_encoder_set_label(bm_handle encoder, const uint8_t *label, uint64_t len) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandEncoder> enc = bm_borrow_obj(encoder);
            if (enc) {
                enc.label = bm_ns_string(label, len);
            }
        }
    }
}

void bm_command_encoder_push_debug_group(bm_handle encoder, const uint8_t *label, uint64_t len) {
    @autoreleasepool {
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandEncoder> enc = bm_borrow_obj(encoder);
            if (enc) {
                [enc pushDebugGroup:bm_ns_string(label, len)];
            }
        }
    }
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_command_encoder_pop_debug_group(bm_handle encoder) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4CommandEncoder> enc = BM_BORROW(id<MTL4CommandEncoder>, encoder);
    [enc popDebugGroup];
}

#pragma clang diagnostic pop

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

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_residency_set_add(bm_handle set, bm_handle allocation) {
    if (__builtin_expect(!set || !allocation, 0)) {
        return;
    }
    __unsafe_unretained id<MTLResidencySet> rs = BM_BORROW(id<MTLResidencySet>, set);
    __unsafe_unretained id<MTLAllocation> alloc = BM_BORROW(id<MTLAllocation>, allocation);
    [rs addAllocation:alloc];
}

void bm_residency_set_remove(bm_handle set, bm_handle allocation) {
    if (__builtin_expect(!set || !allocation, 0)) {
        return;
    }
    __unsafe_unretained id<MTLResidencySet> rs = BM_BORROW(id<MTLResidencySet>, set);
    __unsafe_unretained id<MTLAllocation> alloc = BM_BORROW(id<MTLAllocation>, allocation);
    [rs removeAllocation:alloc];
}

void bm_residency_set_commit(bm_handle set) {
    if (__builtin_expect(!set, 0)) {
        return;
    }
    __unsafe_unretained id<MTLResidencySet> rs = BM_BORROW(id<MTLResidencySet>, set);
    [rs commit];
}

void bm_residency_set_add_many(bm_handle set, const uint64_t *handles, uint64_t count) {
    if (__builtin_expect(!set || !handles, 0)) {
        return;
    }
    __unsafe_unretained id<MTLResidencySet> rs = BM_BORROW(id<MTLResidencySet>, set);
    for (uint64_t i = 0; i < count; i++) {
        if (handles[i] != 0) {
            [rs addAllocation:BM_BORROW(id<MTLAllocation>, handles[i])];
        }
    }
}

void bm_residency_set_remove_many(bm_handle set, const uint64_t *handles, uint64_t count) {
    if (__builtin_expect(!set || !handles, 0)) {
        return;
    }
    __unsafe_unretained id<MTLResidencySet> rs = BM_BORROW(id<MTLResidencySet>, set);
    for (uint64_t i = 0; i < count; i++) {
        if (handles[i] != 0) {
            [rs removeAllocation:BM_BORROW(id<MTLAllocation>, handles[i])];
        }
    }
}

#pragma clang diagnostic pop

bm_handle bm_arg_table_new_opts(bm_handle device, uint32_t max_buffers, uint32_t max_textures, uint32_t max_samplers, uint32_t support_strides) {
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
            desc.supportAttributeStrides = support_strides != 0u;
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

bm_handle bm_arg_table_new(bm_handle device, uint32_t max_buffers, uint32_t max_textures, uint32_t max_samplers) {
    return bm_arg_table_new_opts(device, max_buffers, max_textures, max_samplers, 0u);
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_arg_table_set_address(bm_handle table, uint64_t gpu_address, uint32_t index) {
    if (__builtin_expect(!table, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ArgumentTable> tbl = BM_BORROW(id<MTL4ArgumentTable>, table);
    [tbl setAddress:(MTLGPUAddress)gpu_address atIndex:index];
}

void bm_arg_table_set_address_stride(bm_handle table, uint64_t gpu_address, uint64_t stride, uint32_t index) {
    if (__builtin_expect(!table, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ArgumentTable> tbl = BM_BORROW(id<MTL4ArgumentTable>, table);
    [tbl setAddress:(MTLGPUAddress)gpu_address attributeStride:(NSUInteger)stride atIndex:index];
}

void bm_arg_table_set_texture(bm_handle table, uint64_t resource_id, uint32_t index) {
    if (__builtin_expect(!table, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ArgumentTable> tbl = BM_BORROW(id<MTL4ArgumentTable>, table);
    MTLResourceID rid;
    rid._impl = resource_id;
    [tbl setTexture:rid atIndex:index];
}

void bm_arg_table_set_sampler(bm_handle table, uint64_t resource_id, uint32_t index) {
    if (__builtin_expect(!table, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ArgumentTable> tbl = BM_BORROW(id<MTL4ArgumentTable>, table);
    MTLResourceID rid;
    rid._impl = resource_id;
    [tbl setSamplerState:rid atIndex:index];
}

#pragma clang diagnostic pop

bm_handle bm_buffer_new(bm_handle device, uint64_t len_bytes, uint32_t storage_mode) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev) {
            bm_set_error(2, @"invalid device handle");
            return 0;
        }
        if (len_bytes == 0) {
            bm_set_error(17, @"buffer length must be greater than zero");
            return 0;
        }
        if (storage_mode != 0u && storage_mode != 2u) {
            bm_set_error(17, @"unsupported buffer storage mode");
            return 0;
        }
        MTLResourceOptions opts = storage_mode == 2u ? MTLResourceStorageModePrivate : MTLResourceStorageModeShared;
        id<MTLBuffer> buf = [dev newBufferWithLength:(NSUInteger)len_bytes options:opts];
        if (!buf) {
            bm_set_error(9, @"failed to allocate MTLBuffer");
            return 0;
        }
        return bm_retain_obj(buf);
    }
}

uint64_t bm_buffer_gpu_address(bm_handle buffer) {
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, buffer);
    return buf ? (uint64_t)buf.gpuAddress : 0;
}

uint64_t bm_buffer_length(bm_handle buffer) {
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, buffer);
    return buf ? (uint64_t)buf.length : 0;
}

uint64_t bm_buffer_contents(bm_handle buffer) {
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, buffer);
    if (!buf || buf.storageMode != MTLStorageModeShared) {
        return 0;
    }
    return (uint64_t)(uintptr_t)buf.contents;
}

int32_t bm_buffer_write(bm_handle buffer, uint64_t offset, const uint8_t *src, uint64_t len) {
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, buffer);
    if (__builtin_expect(!buf, 0)) {
        bm_set_error(2, @"invalid buffer handle");
        return 0;
    }
    if (__builtin_expect(buf.storageMode != MTLStorageModeShared, 0)) {
        bm_set_error(17, @"buffer is not CPU-accessible (use Shared storage)");
        return 0;
    }
    uint64_t buf_len = (uint64_t)buf.length;
    if (__builtin_expect(offset > buf_len || len > buf_len - offset, 0)) {
        bm_set_error(19, @"buffer write exceeds buffer bounds");
        return 0;
    }
    if (len == 0) {
        return 1;
    }
    if (__builtin_expect(!src, 0)) {
        bm_set_error(17, @"buffer write source is null");
        return 0;
    }
    memcpy((uint8_t *)buf.contents + offset, src, (size_t)len);
    return 1;
}

int32_t bm_buffer_read(bm_handle buffer, uint64_t offset, uint8_t *dst, uint64_t len) {
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, buffer);
    if (__builtin_expect(!buf, 0)) {
        bm_set_error(2, @"invalid buffer handle");
        return 0;
    }
    if (__builtin_expect(buf.storageMode != MTLStorageModeShared, 0)) {
        bm_set_error(17, @"buffer is not CPU-accessible (use Shared storage)");
        return 0;
    }
    uint64_t buf_len = (uint64_t)buf.length;
    if (__builtin_expect(offset > buf_len || len > buf_len - offset, 0)) {
        bm_set_error(19, @"buffer read exceeds buffer bounds");
        return 0;
    }
    if (len == 0) {
        return 1;
    }
    if (__builtin_expect(!dst, 0)) {
        bm_set_error(17, @"buffer read destination is null");
        return 0;
    }
    memcpy(dst, (const uint8_t *)buf.contents + offset, (size_t)len);
    return 1;
}

static uint8_t *bm_buffer_shared_range(bm_handle buffer, uint64_t start_elem, uint64_t count, uint64_t elem_size) {
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, buffer);
    if (__builtin_expect(!buf, 0)) {
        bm_set_error(2, @"invalid buffer handle");
        return NULL;
    }
    if (__builtin_expect(buf.storageMode != MTLStorageModeShared, 0)) {
        bm_set_error(17, @"buffer is not CPU-accessible (use Shared storage)");
        return NULL;
    }
    if (__builtin_expect(start_elem > UINT64_MAX / elem_size || count > UINT64_MAX / elem_size, 0)) {
        bm_set_error(19, @"buffer range overflow");
        return NULL;
    }
    uint64_t byte_off = start_elem * elem_size;
    uint64_t byte_len = count * elem_size;
    uint64_t buf_len = (uint64_t)buf.length;
    if (__builtin_expect(byte_off > buf_len || byte_len > buf_len - byte_off, 0)) {
        bm_set_error(19, @"buffer range exceeds bounds");
        return NULL;
    }
    return (uint8_t *)buf.contents + byte_off;
}

int32_t bm_buffer_write_f32(bm_handle buffer, uint64_t start_elem, const float *src, uint64_t count) {
    uint8_t *dst = bm_buffer_shared_range(buffer, start_elem, count, sizeof(float));
    if (__builtin_expect(!dst, 0)) {
        return 0;
    }
    if (count == 0) {
        return 1;
    }
    if (__builtin_expect(!src, 0)) {
        bm_set_error(17, @"buffer write source is null");
        return 0;
    }
    memcpy(dst, src, (size_t)(count * sizeof(float)));
    return 1;
}

int32_t bm_buffer_read_f32(bm_handle buffer, uint64_t start_elem, float *dst, uint64_t count) {
    uint8_t *src = bm_buffer_shared_range(buffer, start_elem, count, sizeof(float));
    if (__builtin_expect(!src, 0)) {
        return 0;
    }
    if (count == 0) {
        return 1;
    }
    if (__builtin_expect(!dst, 0)) {
        bm_set_error(17, @"buffer read destination is null");
        return 0;
    }
    memcpy(dst, src, (size_t)(count * sizeof(float)));
    return 1;
}

int32_t bm_buffer_write_u32(bm_handle buffer, uint64_t start_elem, const uint32_t *src, uint64_t count) {
    uint8_t *dst = bm_buffer_shared_range(buffer, start_elem, count, sizeof(uint32_t));
    if (__builtin_expect(!dst, 0)) {
        return 0;
    }
    if (count == 0) {
        return 1;
    }
    if (__builtin_expect(!src, 0)) {
        bm_set_error(17, @"buffer write source is null");
        return 0;
    }
    memcpy(dst, src, (size_t)(count * sizeof(uint32_t)));
    return 1;
}

int32_t bm_buffer_read_u32(bm_handle buffer, uint64_t start_elem, uint32_t *dst, uint64_t count) {
    uint8_t *src = bm_buffer_shared_range(buffer, start_elem, count, sizeof(uint32_t));
    if (__builtin_expect(!src, 0)) {
        return 0;
    }
    if (count == 0) {
        return 1;
    }
    if (__builtin_expect(!dst, 0)) {
        bm_set_error(17, @"buffer read destination is null");
        return 0;
    }
    memcpy(dst, src, (size_t)(count * sizeof(uint32_t)));
    return 1;
}

int32_t bm_buffer_write_i32(bm_handle buffer, uint64_t start_elem, const int32_t *src, uint64_t count) {
    uint8_t *dst = bm_buffer_shared_range(buffer, start_elem, count, sizeof(int32_t));
    if (__builtin_expect(!dst, 0)) {
        return 0;
    }
    if (count == 0) {
        return 1;
    }
    if (__builtin_expect(!src, 0)) {
        bm_set_error(17, @"buffer write source is null");
        return 0;
    }
    memcpy(dst, src, (size_t)(count * sizeof(int32_t)));
    return 1;
}

int32_t bm_buffer_read_i32(bm_handle buffer, uint64_t start_elem, int32_t *dst, uint64_t count) {
    uint8_t *src = bm_buffer_shared_range(buffer, start_elem, count, sizeof(int32_t));
    if (__builtin_expect(!src, 0)) {
        return 0;
    }
    if (count == 0) {
        return 1;
    }
    if (__builtin_expect(!dst, 0)) {
        bm_set_error(17, @"buffer read destination is null");
        return 0;
    }
    memcpy(dst, src, (size_t)(count * sizeof(int32_t)));
    return 1;
}

int32_t bm_buffer_write_u16(bm_handle buffer, uint64_t start_elem, const uint16_t *src, uint64_t count) {
    uint8_t *dst = bm_buffer_shared_range(buffer, start_elem, count, sizeof(uint16_t));
    if (__builtin_expect(!dst, 0)) {
        return 0;
    }
    if (count == 0) {
        return 1;
    }
    if (__builtin_expect(!src, 0)) {
        bm_set_error(17, @"buffer write source is null");
        return 0;
    }
    memcpy(dst, src, (size_t)(count * sizeof(uint16_t)));
    return 1;
}

int32_t bm_buffer_read_u16(bm_handle buffer, uint64_t start_elem, uint16_t *dst, uint64_t count) {
    uint8_t *src = bm_buffer_shared_range(buffer, start_elem, count, sizeof(uint16_t));
    if (__builtin_expect(!src, 0)) {
        return 0;
    }
    if (count == 0) {
        return 1;
    }
    if (__builtin_expect(!dst, 0)) {
        bm_set_error(17, @"buffer read destination is null");
        return 0;
    }
    memcpy(dst, src, (size_t)(count * sizeof(uint16_t)));
    return 1;
}

int32_t bm_buffer_fill_f32_linear(bm_handle buffer, uint64_t start_elem, uint64_t count, float base, float step) {
    uint8_t *raw = bm_buffer_shared_range(buffer, start_elem, count, sizeof(float));
    if (!raw) {
        return 0;
    }
    float *dst = (float *)raw;
    for (uint64_t i = 0; i < count; i++) {
        dst[i] = base + (float)i * step;
    }
    return 1;
}

int32_t bm_buffer_write_f32_at(bm_handle buffer, uint64_t index, float value) {
    uint8_t *raw = bm_buffer_shared_range(buffer, index, 1, sizeof(float));
    if (!raw) {
        return 0;
    }
    memcpy(raw, &value, sizeof(float));
    return 1;
}

int32_t bm_buffer_read_f32_at(bm_handle buffer, uint64_t index, float *out) {
    uint8_t *raw = bm_buffer_shared_range(buffer, index, 1, sizeof(float));
    if (!raw || !out) {
        return 0;
    }
    memcpy(out, raw, sizeof(float));
    return 1;
}

static uint32_t bm_pixel_bytes(uint32_t fmt) {
    switch (fmt) {
        case 10:
            return 1;
        case 30:
            return 2;
        case 70:
        case 80:
        case 252:
            return 4;
        case 115:
        case 255:
        case 260:
            return 8;
        case 125:
            return 16;
        default:
            return 0;
    }
}

static uint64_t bm_max_mip_levels(uint64_t w, uint64_t h, uint64_t d) {
    uint64_t m = w > h ? w : h;
    if (d > m) {
        m = d;
    }
    uint64_t levels = 1;
    while (m > 1) {
        m >>= 1;
        levels++;
    }
    return levels;
}

bm_handle bm_texture_new(bm_handle device, uint32_t pixel_format, uint32_t texture_type, uint64_t width, uint64_t height, uint64_t depth, uint64_t array_length, uint64_t mip_levels, uint32_t sample_count, uint32_t storage_mode, uint32_t usage) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev) {
            bm_set_error(2, @"invalid device handle");
            return 0;
        }
        if (pixel_format == 255u) {
            bm_set_error(17, @"Depth24UnormStencil8 is unsupported on Apple Silicon; use Depth32FloatStencil8");
            return 0;
        }
        if (bm_pixel_bytes(pixel_format) == 0) {
            bm_set_error(17, @"unsupported pixel format");
            return 0;
        }
        if (storage_mode != 0u && storage_mode != 2u) {
            bm_set_error(17, @"unsupported texture storage mode");
            return 0;
        }
        if (width == 0 || height == 0 || depth == 0) {
            bm_set_error(17, @"texture dimensions must be non-zero");
            return 0;
        }
        if (mip_levels == 0 || mip_levels > 32) {
            bm_set_error(17, @"invalid texture mipmap level count");
            return 0;
        }
        if (sample_count != 1u && sample_count != 2u && sample_count != 4u && sample_count != 8u && sample_count != 16u) {
            bm_set_error(17, @"unsupported texture sample count");
            return 0;
        }
        if (sample_count > 1u && (texture_type != 2u || depth != 1 || array_length != 1 || mip_levels != 1)) {
            bm_set_error(17, @"multisample textures must be single-mip 2D with depth 1 and array length 1");
            return 0;
        }
        if (usage == 0u) {
            bm_set_error(17, @"texture usage must be non-zero");
            return 0;
        }
        if (mip_levels > bm_max_mip_levels(width, height, depth)) {
            bm_set_error(17, @"texture mipmap level count exceeds maximum");
            return 0;
        }
        if (texture_type == 2u) {
            if (depth != 1 || array_length != 1) {
                bm_set_error(17, @"2D texture requires depth 1 and array length 1");
                return 0;
            }
        } else if (texture_type == 3u) {
            if (depth != 1 || array_length < 2 || array_length >= 2048) {
                bm_set_error(17, @"2D array texture requires depth 1 and array length in 2..2047");
                return 0;
            }
        } else if (texture_type == 5u) {
            if (width != height || depth != 1 || array_length != 1) {
                bm_set_error(17, @"cube texture requires square size, depth 1 and array length 1");
                return 0;
            }
        } else if (texture_type == 7u) {
            if (array_length != 1) {
                bm_set_error(17, @"3D texture requires array length 1");
                return 0;
            }
        } else {
            bm_set_error(17, @"unsupported texture type");
            return 0;
        }
        MTLTextureDescriptor *desc = [[MTLTextureDescriptor alloc] init];
        desc.textureType = sample_count > 1u ? MTLTextureType2DMultisample : (MTLTextureType)texture_type;
        desc.pixelFormat = (MTLPixelFormat)pixel_format;
        desc.width = (NSUInteger)width;
        desc.height = (NSUInteger)height;
        desc.depth = (NSUInteger)depth;
        desc.mipmapLevelCount = (NSUInteger)mip_levels;
        desc.sampleCount = (NSUInteger)sample_count;
        desc.arrayLength = (NSUInteger)array_length;
        desc.storageMode = storage_mode == 2u ? MTLStorageModePrivate : MTLStorageModeShared;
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
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    return tex ? tex.gpuResourceID._impl : 0;
}

uint64_t bm_texture_width(bm_handle texture) {
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    return tex ? (uint64_t)tex.width : 0;
}

uint64_t bm_texture_height(bm_handle texture) {
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    return tex ? (uint64_t)tex.height : 0;
}

uint64_t bm_texture_depth(bm_handle texture) {
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    return tex ? (uint64_t)tex.depth : 0;
}

uint64_t bm_texture_mip_levels(bm_handle texture) {
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    return tex ? (uint64_t)tex.mipmapLevelCount : 0;
}

uint64_t bm_texture_array_length(bm_handle texture) {
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    return tex ? (uint64_t)tex.arrayLength : 0;
}

int32_t bm_texture_upload_region(bm_handle texture, uint64_t x, uint64_t y, uint64_t z, uint64_t width, uint64_t height, uint64_t depth, uint64_t mip_level, uint64_t slice, const uint8_t *src, uint64_t src_len, uint64_t bytes_per_row, uint64_t bytes_per_image) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLTexture> tex = bm_borrow_obj(texture);
        if (!tex) {
            bm_set_error(2, @"invalid texture handle");
            return 0;
        }
        if (tex.storageMode != MTLStorageModeShared) {
            bm_set_error(17, @"texture upload requires Shared storage");
            return 0;
        }
        uint32_t bpp = bm_pixel_bytes((uint32_t)tex.pixelFormat);
        if (bpp == 0) {
            bm_set_error(17, @"unsupported texture format for upload");
            return 0;
        }
        if (mip_level >= tex.mipmapLevelCount) {
            bm_set_error(19, @"upload mip level out of range");
            return 0;
        }
        uint64_t mw = tex.width >> mip_level;
        uint64_t mh = tex.height >> mip_level;
        uint64_t md = tex.depth >> mip_level;
        if (mw == 0) {
            mw = 1;
        }
        if (mh == 0) {
            mh = 1;
        }
        if (md == 0) {
            md = 1;
        }
        if (width == 0 || height == 0 || depth == 0) {
            bm_set_error(17, @"upload region dimensions must be non-zero");
            return 0;
        }
        if (x > mw || width > mw - x || y > mh || height > mh - y || z > md || depth > md - z) {
            bm_set_error(19, @"upload region exceeds texture bounds");
            return 0;
        }
        MTLTextureType tt = tex.textureType;
        if (tt == MTLTextureType3D) {
            if (slice != 0) {
                bm_set_error(19, @"3D texture upload slice must be zero");
                return 0;
            }
        } else if (tt == MTLTextureTypeCube) {
            if (slice >= 6) {
                bm_set_error(19, @"cube texture upload slice out of range");
                return 0;
            }
            if (depth != 1) {
                bm_set_error(17, @"texture slice upload requires region depth 1");
                return 0;
            }
        } else if (tt == MTLTextureType2DArray) {
            if (slice >= tex.arrayLength) {
                bm_set_error(19, @"array texture upload slice out of range");
                return 0;
            }
            if (depth != 1) {
                bm_set_error(17, @"texture slice upload requires region depth 1");
                return 0;
            }
        } else if (tt == MTLTextureType2D) {
            if (slice != 0 || depth != 1) {
                bm_set_error(19, @"2D texture upload requires slice 0 and region depth 1");
                return 0;
            }
        } else {
            bm_set_error(17, @"unsupported texture type for upload");
            return 0;
        }
        if (!src) {
            bm_set_error(17, @"upload source is null");
            return 0;
        }
        if (width > UINT64_MAX / bpp) {
            bm_set_error(17, @"upload row size overflow");
            return 0;
        }
        uint64_t min_row = width * bpp;
        if (bytes_per_row < min_row) {
            bm_set_error(17, @"bytes_per_row is smaller than the upload region row");
            return 0;
        }
        if (height > UINT64_MAX / bytes_per_row) {
            bm_set_error(17, @"upload image size overflow");
            return 0;
        }
        uint64_t plane = bytes_per_row * height;
        MTLRegion region = MTLRegionMake3D((NSUInteger)x, (NSUInteger)y, (NSUInteger)z, (NSUInteger)width, (NSUInteger)height, (NSUInteger)depth);
        if (tt == MTLTextureType3D) {
            uint64_t bpi = bytes_per_image == 0 ? plane : bytes_per_image;
            if (bpi < plane) {
                bm_set_error(17, @"bytes_per_image is smaller than one region slice");
                return 0;
            }
            if (depth > 1 && bpi > (UINT64_MAX - plane) / (depth - 1)) {
                bm_set_error(17, @"3D upload size overflow");
                return 0;
            }
            uint64_t required = (depth - 1) * bpi + plane;
            if (src_len < required) {
                bm_set_error(17, @"source buffer is too small for 3D upload");
                return 0;
            }
            [tex replaceRegion:region mipmapLevel:(NSUInteger)mip_level slice:0 withBytes:src bytesPerRow:(NSUInteger)bytes_per_row bytesPerImage:(NSUInteger)bpi];
        } else if (tt == MTLTextureType2DArray || tt == MTLTextureTypeCube) {
            if (src_len < plane) {
                bm_set_error(17, @"source buffer is too small for texture upload");
                return 0;
            }
            [tex replaceRegion:region mipmapLevel:(NSUInteger)mip_level slice:(NSUInteger)slice withBytes:src bytesPerRow:(NSUInteger)bytes_per_row bytesPerImage:(NSUInteger)plane];
        } else {
            if (src_len < plane) {
                bm_set_error(17, @"source buffer is too small for texture upload");
                return 0;
            }
            [tex replaceRegion:region mipmapLevel:(NSUInteger)mip_level withBytes:src bytesPerRow:(NSUInteger)bytes_per_row];
        }
        return 1;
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
        if (tex.storageMode != MTLStorageModeShared) {
            bm_set_error(17, @"texture readback requires Shared storage");
            return 0;
        }
        if (tex.textureType != MTLTextureType2D) {
            bm_set_error(17, @"texture readback supports 2D textures only");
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

bm_handle bm_sampler_new(bm_handle device, uint32_t min_filter, uint32_t mag_filter, uint32_t mip_filter, uint32_t address_mode, uint32_t anisotropy) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev) {
            bm_set_error(2, @"invalid device handle");
            return 0;
        }
        if (min_filter > 1u || mag_filter > 1u || mip_filter > 2u || address_mode > 5u) {
            bm_set_error(20, @"invalid sampler filter or address mode");
            return 0;
        }
        if (anisotropy < 1u || anisotropy > 16u) {
            bm_set_error(20, @"sampler anisotropy must be in 1..16");
            return 0;
        }
        MTLSamplerDescriptor *desc = [[MTLSamplerDescriptor alloc] init];
        desc.minFilter = (MTLSamplerMinMagFilter)min_filter;
        desc.magFilter = (MTLSamplerMinMagFilter)mag_filter;
        desc.mipFilter = (MTLSamplerMipFilter)mip_filter;
        desc.sAddressMode = (MTLSamplerAddressMode)address_mode;
        desc.tAddressMode = (MTLSamplerAddressMode)address_mode;
        desc.rAddressMode = (MTLSamplerAddressMode)address_mode;
        desc.maxAnisotropy = (NSUInteger)anisotropy;
        id<MTLSamplerState> smp = [dev newSamplerStateWithDescriptor:desc];
        if (!smp) {
            bm_set_error(20, @"failed to create MTLSamplerState");
            return 0;
        }
        return bm_retain_obj(smp);
    }
}

uint64_t bm_sampler_resource_id(bm_handle sampler) {
    __unsafe_unretained id<MTLSamplerState> smp = BM_BORROW(id<MTLSamplerState>, sampler);
    return smp ? smp.gpuResourceID._impl : 0;
}

bm_handle bm_feedback_new(void) {
    @autoreleasepool {
        bm_clear_error();
        BMFeedbackState *st = [[BMFeedbackState alloc] init];
        return bm_retain_obj(st);
    }
}

double bm_feedback_gpu_time_ms(bm_handle feedback) {
    BMFeedbackState *st = bm_borrow_obj(feedback);
    if (!st) {
        return 0.0;
    }
    @synchronized(st) {
        return st->gpu_time_ms;
    }
}

double bm_feedback_gpu_start_time_s(bm_handle feedback) {
    BMFeedbackState *st = bm_borrow_obj(feedback);
    if (!st) {
        return 0.0;
    }
    @synchronized(st) {
        return st->gpu_start_time_s;
    }
}

double bm_feedback_gpu_end_time_s(bm_handle feedback) {
    BMFeedbackState *st = bm_borrow_obj(feedback);
    if (!st) {
        return 0.0;
    }
    @synchronized(st) {
        return st->gpu_end_time_s;
    }
}

uint32_t bm_feedback_has_result(bm_handle feedback) {
    __unsafe_unretained BMFeedbackState *st = BM_BORROW(BMFeedbackState *, feedback);
    if (!st) {
        return 0;
    }
    @synchronized(st) {
        return st->has_result;
    }
}

int32_t bm_feedback_error_code(bm_handle feedback) {
    __unsafe_unretained BMFeedbackState *st = BM_BORROW(BMFeedbackState *, feedback);
    if (!st) {
        return 0;
    }
    @synchronized(st) {
        return st->error_code;
    }
}

uint64_t bm_feedback_error_copy(bm_handle feedback, uint8_t *out, uint64_t cap) {
    __unsafe_unretained BMFeedbackState *st = BM_BORROW(BMFeedbackState *, feedback);
    if (!st) {
        return 0;
    }
    @synchronized(st) {
        return bm_copy_bytes(st->error_msg, strlen(st->error_msg), out, cap);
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
    __unsafe_unretained id<MTLSharedEvent> ev = BM_BORROW(id<MTLSharedEvent>, event);
    return ev ? ev.signaledValue : 0;
}

int32_t bm_event_wait(bm_handle event, uint64_t value, uint64_t timeout_ms) {
    __unsafe_unretained id<MTLSharedEvent> ev = BM_BORROW(id<MTLSharedEvent>, event);
    if (__builtin_expect(!ev, 0)) {
        return 0;
    }
    if (ev.signaledValue >= value) {
        return 1;
    }
    return [ev waitUntilSignaledValue:value timeoutMS:timeout_ms] ? 1 : 0;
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
            NSString *name = bm_ns_string(fn_name, fn_len);
            id<MTLFunction> fn = [lib newFunctionWithName:name];
            if (!fn || fn.functionType != MTLFunctionTypeKernel) {
                bm_set_error(15, [@"compute function not found or not a kernel: " stringByAppendingString:name]);
                return 0;
            }
            MTL4LibraryFunctionDescriptor *fn_desc = [[MTL4LibraryFunctionDescriptor alloc] init];
            fn_desc.library = lib;
            fn_desc.name = name;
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

static void bm_apply_blend_mode(MTL4RenderPipelineColorAttachmentDescriptor *att, uint32_t blend_mode) API_AVAILABLE(macos(26.0));
static void bm_apply_blend_mode(MTL4RenderPipelineColorAttachmentDescriptor *att, uint32_t blend_mode) {
    if (blend_mode == 0u) {
        att.blendingState = MTL4BlendStateDisabled;
        return;
    }
    att.blendingState = MTL4BlendStateEnabled;
    att.rgbBlendOperation = MTLBlendOperationAdd;
    att.alphaBlendOperation = MTLBlendOperationAdd;
    if (blend_mode == 1u) {
        att.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
        att.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        att.sourceAlphaBlendFactor = MTLBlendFactorOne;
        att.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    } else if (blend_mode == 2u) {
        att.sourceRGBBlendFactor = MTLBlendFactorOne;
        att.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        att.sourceAlphaBlendFactor = MTLBlendFactorOne;
        att.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    } else {
        att.sourceRGBBlendFactor = MTLBlendFactorOne;
        att.destinationRGBBlendFactor = MTLBlendFactorOne;
        att.sourceAlphaBlendFactor = MTLBlendFactorOne;
        att.destinationAlphaBlendFactor = MTLBlendFactorOne;
    }
}

static bm_handle bm_create_render_pipeline(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, const bm_render_pipeline_desc *desc) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4Compiler> comp = bm_borrow_obj(compiler);
            id<MTLLibrary> lib = bm_borrow_obj(library);
            if (!comp || !lib || !desc) {
                bm_set_error(2, @"invalid compiler, library or pipeline descriptor");
                return 0;
            }
            if (desc->color_count == 0u || desc->color_count > BM_MAX_COLOR_ATTACHMENTS) {
                bm_set_error(17, @"render pipeline needs 1..4 color attachments");
                return 0;
            }
            if (desc->sample_count == 0u || desc->sample_count > 16u || (desc->sample_count & (desc->sample_count - 1u)) != 0u) {
                bm_set_error(17, @"render pipeline sample count must be a power of two");
                return 0;
            }
            if (desc->blend_mode > 3u) {
                bm_set_error(17, @"invalid blend mode");
                return 0;
            }
            if (desc->vertex_attr_count > BM_MAX_VERTEX_ATTRIBUTES) {
                bm_set_error(17, @"too many vertex attributes");
                return 0;
            }
            for (uint32_t i = 0; i < desc->vertex_attr_count; i++) {
                if (desc->vertex_locations[i] > 30u) {
                    bm_set_error(17, @"vertex attribute location must be <= 30");
                    return 0;
                }
            }
            NSString *vs_str = bm_ns_string(vs_name, vs_len);
            id<MTLFunction> vs_fn = [lib newFunctionWithName:vs_str];
            if (!vs_fn || vs_fn.functionType != MTLFunctionTypeVertex) {
                bm_set_error(16, [@"vertex function not found or not a vertex shader: " stringByAppendingString:vs_str]);
                return 0;
            }
            NSString *fs_str = bm_ns_string(fs_name, fs_len);
            id<MTLFunction> fs_fn = [lib newFunctionWithName:fs_str];
            if (!fs_fn || fs_fn.functionType != MTLFunctionTypeFragment) {
                bm_set_error(16, [@"fragment function not found or not a fragment shader: " stringByAppendingString:fs_str]);
                return 0;
            }
            MTL4LibraryFunctionDescriptor *vs_desc = [[MTL4LibraryFunctionDescriptor alloc] init];
            vs_desc.library = lib;
            vs_desc.name = vs_str;
            MTL4LibraryFunctionDescriptor *fs_desc = [[MTL4LibraryFunctionDescriptor alloc] init];
            fs_desc.library = lib;
            fs_desc.name = fs_str;
            MTL4RenderPipelineDescriptor *pipe_desc = [[MTL4RenderPipelineDescriptor alloc] init];
            pipe_desc.vertexFunctionDescriptor = vs_desc;
            pipe_desc.fragmentFunctionDescriptor = fs_desc;
            pipe_desc.rasterSampleCount = (NSUInteger)desc->sample_count;
            for (uint32_t i = 0; i < desc->color_count; i++) {
                pipe_desc.colorAttachments[i].pixelFormat = (MTLPixelFormat)desc->color_formats[i];
                bm_apply_blend_mode(pipe_desc.colorAttachments[i], desc->blend_mode);
            }
            if (desc->vertex_attr_count > 0u) {
                MTLVertexDescriptor *vd = [MTLVertexDescriptor vertexDescriptor];
                for (uint32_t i = 0; i < desc->vertex_attr_count; i++) {
                    NSUInteger loc = (NSUInteger)desc->vertex_locations[i];
                    uint32_t bidx = desc->vertex_buffer_indices[i];
                    if (bidx > 30u) {
                        bm_set_error(17, @"vertex buffer index must be <= 30");
                        return 0;
                    }
                    vd.attributes[loc].format = (MTLVertexFormat)desc->vertex_formats[i];
                    vd.attributes[loc].offset = (NSUInteger)desc->vertex_offsets[i];
                    vd.attributes[loc].bufferIndex = (NSUInteger)bidx;
                }
                if (desc->vertex_layout_count > 0u) {
                    if (desc->vertex_layout_count > BM_MAX_VERTEX_LAYOUTS) {
                        bm_set_error(17, @"too many vertex buffer layouts");
                        return 0;
                    }
                    for (uint32_t i = 0; i < desc->vertex_layout_count; i++) {
                        uint32_t slot = desc->vertex_layout_slots[i];
                        uint32_t step = desc->vertex_layout_step_fns[i];
                        if (slot > 30u || step > 2u) {
                            bm_set_error(17, @"invalid vertex buffer layout slot or step function");
                            return 0;
                        }
                        uint32_t raw_stride = desc->vertex_layout_strides[i];
                        vd.layouts[slot].stride = raw_stride == UINT32_MAX ? MTLBufferLayoutStrideDynamic : (NSUInteger)raw_stride;
                        vd.layouts[slot].stepFunction = (MTLVertexStepFunction)step;
                        uint32_t rate = desc->vertex_layout_step_rates[i];
                        vd.layouts[slot].stepRate = (step == 0u) ? 0u : (NSUInteger)(rate == 0u ? 1u : rate);
                    }
                } else {
                    vd.layouts[0].stride = desc->vertex_stride == UINT32_MAX ? MTLBufferLayoutStrideDynamic : (NSUInteger)desc->vertex_stride;
                    vd.layouts[0].stepFunction = MTLVertexStepFunctionPerVertex;
                    vd.layouts[0].stepRate = 1;
                }
                pipe_desc.vertexDescriptor = vd;
            }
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

bm_handle bm_render_pipeline_new(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, uint32_t pixel_format) {
    bm_render_pipeline_desc desc;
    memset(&desc, 0, sizeof(desc));
    desc.color_formats[0] = pixel_format;
    desc.color_count = 1u;
    desc.sample_count = 1u;
    desc.blend_mode = 1u;
    return bm_create_render_pipeline(compiler, library, vs_name, vs_len, fs_name, fs_len, &desc);
}

bm_handle bm_render_pipeline_new_desc(bm_handle compiler, bm_handle library, const uint8_t *vs_name, uint64_t vs_len, const uint8_t *fs_name, uint64_t fs_len, const bm_render_pipeline_desc *desc) {
    return bm_create_render_pipeline(compiler, library, vs_name, vs_len, fs_name, fs_len, desc);
}

bm_handle bm_depth_stencil_new(bm_handle device, uint32_t compare_func, uint32_t depth_write) {
    @autoreleasepool {
        bm_clear_error();
        id<MTLDevice> dev = bm_borrow_obj(device);
        if (!dev) {
            bm_set_error(2, @"invalid device handle");
            return 0;
        }
        if (compare_func > 7u || depth_write > 1u) {
            bm_set_error(17, @"invalid depth stencil descriptor");
            return 0;
        }
        MTLDepthStencilDescriptor *desc = [[MTLDepthStencilDescriptor alloc] init];
        desc.depthCompareFunction = (MTLCompareFunction)compare_func;
        desc.depthWriteEnabled = depth_write != 0u;
        id<MTLDepthStencilState> state = [dev newDepthStencilStateWithDescriptor:desc];
        if (!state) {
            bm_set_error(21, @"failed to create MTLDepthStencilState");
            return 0;
        }
        return bm_retain_obj(state);
    }
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

bm_handle bm_compute_encoder_begin(bm_handle cmd_buf) {
    if (__builtin_expect(!cmd_buf, 0)) {
        return 0;
    }
    __unsafe_unretained id<MTL4CommandBuffer> cb = BM_BORROW(id<MTL4CommandBuffer>, cmd_buf);
    return (bm_handle)(uintptr_t)(__bridge_retained void *)[cb computeCommandEncoder];
}

void bm_compute_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline) {
    if (__builtin_expect(!encoder || !pipeline, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    __unsafe_unretained id<MTLComputePipelineState> pso = BM_BORROW(id<MTLComputePipelineState>, pipeline);
    [enc setComputePipelineState:pso];
}

void bm_compute_encoder_set_arg_table(bm_handle encoder, bm_handle table) {
    if (__builtin_expect(!encoder || !table, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    __unsafe_unretained id<MTL4ArgumentTable> tbl = BM_BORROW(id<MTL4ArgumentTable>, table);
    [enc setArgumentTable:tbl];
}

void bm_compute_encoder_set_threadgroup_memory(bm_handle encoder, uint64_t length, uint64_t index) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    [enc setThreadgroupMemoryLength:(NSUInteger)length atIndex:(NSUInteger)index];
}

void bm_compute_encoder_dispatch_threads(bm_handle encoder, uint64_t gx, uint64_t gy, uint64_t gz, uint64_t tx, uint64_t ty, uint64_t tz) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    [enc dispatchThreads:MTLSizeMake((NSUInteger)gx, (NSUInteger)gy, (NSUInteger)gz)
   threadsPerThreadgroup:MTLSizeMake((NSUInteger)tx, (NSUInteger)ty, (NSUInteger)tz)];
}

void bm_compute_encoder_dispatch_threadgroups(bm_handle encoder, uint64_t gx, uint64_t gy, uint64_t gz, uint64_t tx, uint64_t ty, uint64_t tz) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    [enc dispatchThreadgroups:MTLSizeMake((NSUInteger)gx, (NSUInteger)gy, (NSUInteger)gz)
        threadsPerThreadgroup:MTLSizeMake((NSUInteger)tx, (NSUInteger)ty, (NSUInteger)tz)];
}

void bm_compute_encoder_dispatch_threadgroups_indirect(bm_handle encoder, uint64_t indirect_gpu_addr, uint64_t tx, uint64_t ty, uint64_t tz) {
    if (__builtin_expect(!encoder || !indirect_gpu_addr, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    [enc dispatchThreadgroupsWithIndirectBuffer:(MTLGPUAddress)indirect_gpu_addr
                          threadsPerThreadgroup:MTLSizeMake((NSUInteger)tx, (NSUInteger)ty, (NSUInteger)tz)];
}

void bm_compute_encoder_dispatch_threads_indirect(bm_handle encoder, uint64_t indirect_gpu_addr) {
    if (__builtin_expect(!encoder || !indirect_gpu_addr, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    [enc dispatchThreadsWithIndirectBuffer:(MTLGPUAddress)indirect_gpu_addr];
}

void bm_compute_encoder_copy_buffer(bm_handle encoder, bm_handle src, uint64_t src_offset, bm_handle dst, uint64_t dst_offset, uint64_t size) {
    if (__builtin_expect(!encoder || !src || !dst, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    __unsafe_unretained id<MTLBuffer> sb = BM_BORROW(id<MTLBuffer>, src);
    __unsafe_unretained id<MTLBuffer> db = BM_BORROW(id<MTLBuffer>, dst);
    [enc copyFromBuffer:sb sourceOffset:(NSUInteger)src_offset toBuffer:db destinationOffset:(NSUInteger)dst_offset size:(NSUInteger)size];
}

void bm_compute_encoder_fill_buffer(bm_handle encoder, bm_handle buffer, uint64_t offset, uint64_t size, uint8_t value) {
    if (__builtin_expect(!encoder || !buffer || size == 0, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, buffer);
    if (offset < buf.length && size <= buf.length - offset) {
        [enc fillBuffer:buf range:NSMakeRange((NSUInteger)offset, (NSUInteger)size) value:value];
    }
}

void bm_compute_encoder_generate_mipmaps(bm_handle encoder, bm_handle texture) {
    if (__builtin_expect(!encoder || !texture, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    if (tex.mipmapLevelCount > 1) {
        [enc generateMipmapsForTexture:tex];
    }
}

void bm_compute_encoder_copy_buffer_to_texture(bm_handle encoder, bm_handle buffer, uint64_t buffer_offset, uint64_t bytes_per_row, uint64_t bytes_per_image, uint64_t width, uint64_t height, uint64_t depth, bm_handle texture, uint64_t slice, uint64_t level, uint64_t origin_x, uint64_t origin_y, uint64_t origin_z) {
    if (__builtin_expect(!encoder || !buffer || !texture, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, buffer);
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    MTLSize source_size = MTLSizeMake((NSUInteger)width, (NSUInteger)height, (NSUInteger)depth);
    MTLOrigin origin = MTLOriginMake((NSUInteger)origin_x, (NSUInteger)origin_y, (NSUInteger)origin_z);
    [enc copyFromBuffer:buf
           sourceOffset:(NSUInteger)buffer_offset
      sourceBytesPerRow:(NSUInteger)bytes_per_row
    sourceBytesPerImage:(NSUInteger)bytes_per_image
             sourceSize:source_size
              toTexture:tex
       destinationSlice:(NSUInteger)slice
       destinationLevel:(NSUInteger)level
      destinationOrigin:origin];
}

void bm_compute_encoder_copy_texture_to_buffer(bm_handle encoder, bm_handle texture, uint64_t slice, uint64_t level, uint64_t origin_x, uint64_t origin_y, uint64_t origin_z, uint64_t width, uint64_t height, uint64_t depth, bm_handle dst_buffer, uint64_t dst_offset, uint64_t bytes_per_row, uint64_t bytes_per_image) {
    if (__builtin_expect(!encoder || !texture || !dst_buffer, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    __unsafe_unretained id<MTLTexture> tex = BM_BORROW(id<MTLTexture>, texture);
    __unsafe_unretained id<MTLBuffer> buf = BM_BORROW(id<MTLBuffer>, dst_buffer);
    MTLOrigin origin = MTLOriginMake((NSUInteger)origin_x, (NSUInteger)origin_y, (NSUInteger)origin_z);
    MTLSize size = MTLSizeMake((NSUInteger)width, (NSUInteger)height, (NSUInteger)depth);
    [enc copyFromTexture:tex
             sourceSlice:(NSUInteger)slice
             sourceLevel:(NSUInteger)level
            sourceOrigin:origin
              sourceSize:size
                toBuffer:buf
       destinationOffset:(NSUInteger)dst_offset
  destinationBytesPerRow:(NSUInteger)bytes_per_row
destinationBytesPerImage:(NSUInteger)bytes_per_image];
}

void bm_compute_encoder_copy_texture(bm_handle encoder, bm_handle src, bm_handle dst) {
    if (__builtin_expect(!encoder || !src || !dst, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    __unsafe_unretained id<MTLTexture> s = BM_BORROW(id<MTLTexture>, src);
    __unsafe_unretained id<MTLTexture> d = BM_BORROW(id<MTLTexture>, dst);
    [enc copyFromTexture:s toTexture:d];
}

void bm_compute_encoder_barrier(bm_handle encoder, uint64_t after_stages, uint64_t before_stages, uint64_t visibility_options) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    [enc barrierAfterEncoderStages:(MTLStages)after_stages
               beforeEncoderStages:(MTLStages)before_stages
                 visibilityOptions:(MTL4VisibilityOptions)visibility_options];
}

void bm_compute_encoder_end(bm_handle encoder) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4ComputeCommandEncoder> enc = BM_BORROW(id<MTL4ComputeCommandEncoder>, encoder);
    [enc endEncoding];
}

void bm_compute_encoder_end_release(bm_handle encoder) {
    if (__builtin_expect(encoder == 0, 0)) {
        return;
    }
    id<MTL4ComputeCommandEncoder> enc = (__bridge_transfer id<MTL4ComputeCommandEncoder>)(void *)(uintptr_t)encoder;
    [enc endEncoding];
}

#pragma clang diagnostic pop

bm_handle bm_render_encoder_begin(bm_handle cmd_buf, const bm_render_pass_desc *desc) {
    @autoreleasepool {
        bm_clear_error();
        if (@available(macOS 26.0, *)) {
            id<MTL4CommandBuffer> cb = bm_borrow_obj(cmd_buf);
            if (!cb || !desc) {
                bm_set_error(2, @"invalid command buffer or render pass descriptor");
                return 0;
            }
            if (desc->color_count == 0u || desc->color_count > BM_MAX_COLOR_ATTACHMENTS) {
                bm_set_error(17, @"render pass needs 1..4 color attachments");
                return 0;
            }
            MTL4RenderPassDescriptor *rp = [[MTL4RenderPassDescriptor alloc] init];
            for (uint32_t i = 0; i < desc->color_count; i++) {
                id<MTLTexture> tex = bm_borrow_obj(desc->color_textures[i]);
                if (!tex) {
                    bm_set_error(2, @"invalid color attachment texture");
                    return 0;
                }
                rp.colorAttachments[i].texture = tex;
                rp.colorAttachments[i].loadAction = (MTLLoadAction)desc->color_loads[i];
                rp.colorAttachments[i].storeAction = (MTLStoreAction)desc->color_stores[i];
                rp.colorAttachments[i].clearColor = MTLClearColorMake(desc->clear_r[i], desc->clear_g[i], desc->clear_b[i], desc->clear_a[i]);
                if (desc->resolve_textures[i] != 0u) {
                    id<MTLTexture> rtex = bm_borrow_obj(desc->resolve_textures[i]);
                    if (!rtex) {
                        bm_set_error(2, @"invalid resolve attachment texture");
                        return 0;
                    }
                    rp.colorAttachments[i].resolveTexture = rtex;
                }
            }
            if (desc->depth_texture != 0u) {
                id<MTLTexture> dtex = bm_borrow_obj(desc->depth_texture);
                if (!dtex) {
                    bm_set_error(2, @"invalid depth attachment texture");
                    return 0;
                }
                rp.depthAttachment.texture = dtex;
                rp.depthAttachment.loadAction = (MTLLoadAction)desc->depth_load;
                rp.depthAttachment.storeAction = (MTLStoreAction)desc->depth_store;
                rp.depthAttachment.clearDepth = desc->clear_depth;
            }
            if (desc->stencil_texture != 0u) {
                id<MTLTexture> stex = bm_borrow_obj(desc->stencil_texture);
                if (!stex) {
                    bm_set_error(2, @"invalid stencil attachment texture");
                    return 0;
                }
                rp.stencilAttachment.texture = stex;
                rp.stencilAttachment.loadAction = (MTLLoadAction)desc->stencil_load;
                rp.stencilAttachment.storeAction = (MTLStoreAction)desc->stencil_store;
                rp.stencilAttachment.clearStencil = desc->clear_stencil;
            }
            if (desc->imageblock_sample_length > 0u) {
                rp.imageblockSampleLength = (NSUInteger)desc->imageblock_sample_length;
            }
            id<MTL4RenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
            if (!enc) {
                bm_set_error(6, @"failed to create render command encoder");
                return 0;
            }
            return bm_retain_obj(enc);
        }
        bm_set_error(4, @"Metal 4 requires macOS 26.0+");
        return 0;
    }
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

void bm_render_encoder_set_pipeline(bm_handle encoder, bm_handle pipeline) {
    if (__builtin_expect(!encoder || !pipeline, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    __unsafe_unretained id<MTLRenderPipelineState> pso = BM_BORROW(id<MTLRenderPipelineState>, pipeline);
    [enc setRenderPipelineState:pso];
}

void bm_render_encoder_set_viewport(bm_handle encoder, const bm_viewport *vp) {
    if (__builtin_expect(!encoder || !vp, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    MTLViewport mvp = {vp->origin_x, vp->origin_y, vp->width, vp->height, vp->z_near, vp->z_far};
    [enc setViewport:mvp];
}

void bm_render_encoder_set_vertex_arg_table(bm_handle encoder, bm_handle table) {
    if (__builtin_expect(!encoder || !table, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    __unsafe_unretained id<MTL4ArgumentTable> tbl = BM_BORROW(id<MTL4ArgumentTable>, table);
    [enc setArgumentTable:tbl atStages:MTLRenderStageVertex];
}

void bm_render_encoder_set_fragment_arg_table(bm_handle encoder, bm_handle table) {
    if (__builtin_expect(!encoder || !table, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    __unsafe_unretained id<MTL4ArgumentTable> tbl = BM_BORROW(id<MTL4ArgumentTable>, table);
    [enc setArgumentTable:tbl atStages:MTLRenderStageFragment];
}

void bm_render_encoder_draw(bm_handle encoder, uint32_t primitive_type, uint64_t vertex_start, uint64_t vertex_count, uint64_t instance_count) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc drawPrimitives:(MTLPrimitiveType)primitive_type
            vertexStart:(NSUInteger)vertex_start
            vertexCount:(NSUInteger)vertex_count
          instanceCount:(NSUInteger)instance_count];
}

void bm_render_encoder_draw_with_base(bm_handle encoder, uint32_t primitive_type, uint64_t vertex_start, uint64_t vertex_count, uint64_t instance_count, uint64_t base_instance) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc drawPrimitives:(MTLPrimitiveType)primitive_type
            vertexStart:(NSUInteger)vertex_start
            vertexCount:(NSUInteger)vertex_count
          instanceCount:(NSUInteger)instance_count
           baseInstance:(NSUInteger)base_instance];
}

void bm_render_encoder_draw_indexed(bm_handle encoder, uint32_t primitive_type, uint64_t index_count, uint32_t index_type, uint64_t index_buffer_address, uint64_t index_buffer_length, uint64_t instance_count) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc drawIndexedPrimitives:(MTLPrimitiveType)primitive_type
                    indexCount:(NSUInteger)index_count
                     indexType:(MTLIndexType)index_type
                   indexBuffer:(MTLGPUAddress)index_buffer_address
             indexBufferLength:(NSUInteger)index_buffer_length
                 instanceCount:(NSUInteger)instance_count];
}

void bm_render_encoder_draw_indexed_with_base(bm_handle encoder, uint32_t primitive_type, uint64_t index_count, uint32_t index_type, uint64_t index_buffer_address, uint64_t index_buffer_length, uint64_t instance_count, int64_t base_vertex, uint64_t base_instance) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc drawIndexedPrimitives:(MTLPrimitiveType)primitive_type
                    indexCount:(NSUInteger)index_count
                     indexType:(MTLIndexType)index_type
                   indexBuffer:(MTLGPUAddress)index_buffer_address
             indexBufferLength:(NSUInteger)index_buffer_length
                 instanceCount:(NSUInteger)instance_count
                    baseVertex:(NSInteger)base_vertex
                  baseInstance:(NSUInteger)base_instance];
}

void bm_render_encoder_draw_indirect(bm_handle encoder, uint32_t primitive_type, uint64_t indirect_gpu_addr) {
    if (__builtin_expect(!encoder || !indirect_gpu_addr, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc drawPrimitives:(MTLPrimitiveType)primitive_type
         indirectBuffer:(MTLGPUAddress)indirect_gpu_addr];
}

void bm_render_encoder_draw_indexed_indirect(bm_handle encoder, uint32_t primitive_type, uint32_t index_type, uint64_t index_buffer_address, uint64_t index_buffer_length, uint64_t indirect_gpu_addr) {
    if (__builtin_expect(!encoder || !indirect_gpu_addr, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc drawIndexedPrimitives:(MTLPrimitiveType)primitive_type
                     indexType:(MTLIndexType)index_type
                   indexBuffer:(MTLGPUAddress)index_buffer_address
             indexBufferLength:(NSUInteger)index_buffer_length
                indirectBuffer:(MTLGPUAddress)indirect_gpu_addr];
}

void bm_render_encoder_draw_mesh_indirect(bm_handle encoder, uint64_t indirect_gpu_addr, uint64_t ox, uint64_t oy, uint64_t oz, uint64_t mx, uint64_t my, uint64_t mz) {
    if (__builtin_expect(!encoder || !indirect_gpu_addr, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc drawMeshThreadgroupsWithIndirectBuffer:(MTLGPUAddress)indirect_gpu_addr
                    threadsPerObjectThreadgroup:MTLSizeMake((NSUInteger)ox, (NSUInteger)oy, (NSUInteger)oz)
                      threadsPerMeshThreadgroup:MTLSizeMake((NSUInteger)mx, (NSUInteger)my, (NSUInteger)mz)];
}

void bm_render_encoder_set_object_threadgroup_memory(bm_handle encoder, uint64_t length, uint64_t index) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc setObjectThreadgroupMemoryLength:(NSUInteger)length atIndex:(NSUInteger)index];
}

void bm_render_encoder_set_tile_threadgroup_memory(bm_handle encoder, uint64_t length, uint64_t offset, uint64_t index) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc setThreadgroupMemoryLength:(NSUInteger)length offset:(NSUInteger)offset atIndex:(NSUInteger)index];
}

void bm_render_encoder_set_depth_stencil_state(bm_handle encoder, bm_handle state) {
    if (__builtin_expect(!encoder || !state, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    __unsafe_unretained id<MTLDepthStencilState> st = BM_BORROW(id<MTLDepthStencilState>, state);
    [enc setDepthStencilState:st];
}

void bm_render_encoder_set_scissor(bm_handle encoder, uint64_t x, uint64_t y, uint64_t width, uint64_t height) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    MTLScissorRect rect = {(NSUInteger)x, (NSUInteger)y, (NSUInteger)width, (NSUInteger)height};
    [enc setScissorRect:rect];
}

void bm_render_encoder_set_cull_mode(bm_handle encoder, uint32_t mode) {
    if (__builtin_expect(!encoder || mode > 2u, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc setCullMode:(MTLCullMode)mode];
}

void bm_render_encoder_set_front_facing(bm_handle encoder, uint32_t winding) {
    if (__builtin_expect(!encoder || winding > 1u, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc setFrontFacingWinding:(MTLWinding)winding];
}

void bm_render_encoder_set_fill_mode(bm_handle encoder, uint32_t mode) {
    if (__builtin_expect(!encoder || mode > 1u, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc setTriangleFillMode:(MTLTriangleFillMode)mode];
}

void bm_render_encoder_set_depth_bias(bm_handle encoder, float depth_bias, float slope_scale, float clamp) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc setDepthBias:depth_bias slopeScale:slope_scale clamp:clamp];
}

void bm_render_encoder_set_stencil_reference(bm_handle encoder, uint32_t value) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc setStencilReferenceValue:value];
}

void bm_render_encoder_barrier(bm_handle encoder, uint64_t after_stages, uint64_t before_stages, uint64_t visibility_options) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc barrierAfterEncoderStages:(MTLStages)after_stages
               beforeEncoderStages:(MTLStages)before_stages
                 visibilityOptions:(MTL4VisibilityOptions)visibility_options];
}

void bm_render_encoder_end(bm_handle encoder) {
    if (__builtin_expect(!encoder, 0)) {
        return;
    }
    __unsafe_unretained id<MTL4RenderCommandEncoder> enc = BM_BORROW(id<MTL4RenderCommandEncoder>, encoder);
    [enc endEncoding];
}

void bm_render_encoder_end_release(bm_handle encoder) {
    if (__builtin_expect(encoder == 0, 0)) {
        return;
    }
    id<MTL4RenderCommandEncoder> enc = (__bridge_transfer id<MTL4RenderCommandEncoder>)(void *)(uintptr_t)encoder;
    [enc endEncoding];
}

#pragma clang diagnostic pop
