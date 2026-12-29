// Direct Objective-C ARC Metal 4 compute microbenchmark aligned with Blood, Swift, and Rust.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

enum {
    COUNT_1K = 1024,
    TG_1K = 64,
    ITERS_1K = 1000,
    COUNT_1M = 1048576,
    TG_1M = 256,
    ITERS_1M = 500,
    WARMUP = 20,
    FRAMES = 3,
    HEAP_SLOTS = 2000,
};

static inline uint64_t now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_UPTIME_RAW, &ts);
    return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

static int cmp_double(const void *a, const void *b) {
    double x = *(const double *)a;
    double y = *(const double *)b;
    return (x > y) - (x < y);
}

static double pct(double *vals, size_t n, double p) {
    qsort(vals, n, sizeof(double), cmp_double);
    size_t idx = (size_t)((double)(n - 1) * p);
    return vals[idx];
}

static void fail(const char *msg, NSError *err) {
    if (err) {
        fprintf(stderr, "objc bench error: %s: %s\n", msg, err.localizedDescription.UTF8String);
    } else {
        fprintf(stderr, "objc bench error: %s\n", msg);
    }
    exit(1);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        int cold = 0;
        const char *lib_path = NULL;
        if (argc == 2) {
            lib_path = argv[1];
        } else if (argc == 3 && strcmp(argv[1], "--cold") == 0) {
            cold = 1;
            lib_path = argv[2];
        } else {
            fprintf(stderr, "usage: %s [--cold] <vec_add.metallib>\n", argv[0]);
            return 2;
        }

        NSError *err = nil;
        id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
        if (!dev) fail("no Metal device", nil);

        id<MTL4CommandQueue> queue = [dev newMTL4CommandQueue];
        if (!queue) fail("newMTL4CommandQueue", nil);

        id<MTL4CommandAllocator> allocs[FRAMES];
        id<MTL4CommandBuffer> cbs[FRAMES];
        uint64_t slot_seq[FRAMES] = {0, 0, 0};
        for (int i = 0; i < FRAMES; i++) {
            allocs[i] = [dev newCommandAllocator];
            cbs[i] = [dev newCommandBuffer];
            if (!allocs[i] || !cbs[i]) fail("allocator/cb", nil);
        }

        id<MTLSharedEvent> event = [dev newSharedEvent];
        if (!event) fail("newSharedEvent", nil);

        MTLResidencySetDescriptor *rdesc = [MTLResidencySetDescriptor new];
        rdesc.initialCapacity = 8;
        id<MTLResidencySet> rset = [dev newResidencySetWithDescriptor:rdesc error:&err];
        if (!rset) fail("newResidencySet", err);

        size_t bytes = (size_t)COUNT_1M * sizeof(float);
        id<MTLBuffer> buf_a = [dev newBufferWithLength:bytes options:MTLResourceStorageModeShared];
        id<MTLBuffer> buf_b = [dev newBufferWithLength:bytes options:MTLResourceStorageModeShared];
        id<MTLBuffer> buf_out = [dev newBufferWithLength:bytes options:MTLResourceStorageModeShared];
        if (!buf_a || !buf_b || !buf_out) fail("newBuffer", nil);

        float *pa = (float *)buf_a.contents;
        float *pb = (float *)buf_b.contents;
        float *po = (float *)buf_out.contents;
        for (size_t i = 0; i < COUNT_1M; i++) {
            pa[i] = (float)i + 1.0f;
            pb[i] = 0.5f;
        }
        po[COUNT_1K - 1] = 0.0f;
        po[COUNT_1M - 1] = 0.0f;

        [rset addAllocation:buf_a];
        [rset addAllocation:buf_b];
        [rset addAllocation:buf_out];
        [rset commit];
        [queue addResidencySet:rset];

        MTL4ArgumentTableDescriptor *tdesc = [MTL4ArgumentTableDescriptor new];
        tdesc.maxBufferBindCount = 3;
        id<MTL4ArgumentTable> table = [dev newArgumentTableWithDescriptor:tdesc error:&err];
        if (!table) fail("newArgumentTable", err);
        [table setAddress:buf_a.gpuAddress atIndex:0];
        [table setAddress:buf_b.gpuAddress atIndex:1];
        [table setAddress:buf_out.gpuAddress atIndex:2];

        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:lib_path]];
        id<MTLLibrary> lib = [dev newLibraryWithURL:url error:&err];
        if (!lib) fail("newLibraryWithURL", err);

        MTL4CompilerDescriptor *cdesc = [MTL4CompilerDescriptor new];
        id<MTL4Compiler> compiler = [dev newCompilerWithDescriptor:cdesc error:&err];
        if (!compiler) fail("newCompiler", err);

        MTL4LibraryFunctionDescriptor *fdesc = [MTL4LibraryFunctionDescriptor new];
        fdesc.library = lib;
        fdesc.name = @"vec_add";
        MTL4ComputePipelineDescriptor *pdesc = [MTL4ComputePipelineDescriptor new];
        pdesc.computeFunctionDescriptor = fdesc;
        id<MTLComputePipelineState> pso = [compiler newComputePipelineStateWithDescriptor:pdesc
                                                                      compilerTaskOptions:nil
                                                                                    error:&err];
        if (!pso) fail("newComputePipelineState", err);

        uint64_t seq = 0;

        if (cold) {
            id<MTL4CommandAllocator> a = allocs[0];
            id<MTL4CommandBuffer> cb = cbs[0];
            [a reset];
            [cb beginCommandBufferWithAllocator:a];
            id<MTL4ComputeCommandEncoder> enc = [cb computeCommandEncoder];
            [enc setComputePipelineState:pso];
            [enc setArgumentTable:table];
            [enc dispatchThreads:MTLSizeMake(COUNT_1M, 1, 1)
                threadsPerThreadgroup:MTLSizeMake(TG_1M, 1, 1)];
            [enc endEncoding];
            [cb endCommandBuffer];
            id<MTL4CommandBuffer> submit[1] = {cb};
            [queue commit:submit count:1];
            seq = 1;
            [queue signalEvent:event value:seq];
            [event waitUntilSignaledValue:seq timeoutMS:10000];
            float last = po[COUNT_1M - 1];
            [queue removeResidencySet:rset];
            if (last != 1048576.5f) fail("cold correctness mismatch", nil);
            return 0;
        }

        MTL4CounterHeapDescriptor *hdesc = [MTL4CounterHeapDescriptor new];
        hdesc.type = MTL4CounterHeapTypeTimestamp;
        hdesc.count = HEAP_SLOTS;
        id<MTL4CounterHeap> heap = [dev newCounterHeapWithDescriptor:hdesc error:&err];
        if (!heap) fail("newCounterHeap", err);
        double freq = (double)[dev queryTimestampFrequency];
        if (freq <= 0.0) fail("invalid timestamp frequency", nil);

        double cpu1k[ITERS_1K];
        double gpu1k[ITERS_1K];
        double cpu1m[ITERS_1M];
        double gpu1m[ITERS_1M];

        for (int i = 0; i < WARMUP; i++) {
            int f = (int)(seq % FRAMES);
            if (slot_seq[f] > 0) [event waitUntilSignaledValue:slot_seq[f] timeoutMS:10000];
            [allocs[f] reset];
            [cbs[f] beginCommandBufferWithAllocator:allocs[f]];
            id<MTL4ComputeCommandEncoder> enc = [cbs[f] computeCommandEncoder];
            [enc setComputePipelineState:pso];
            [enc setArgumentTable:table];
            [enc dispatchThreads:MTLSizeMake(COUNT_1K, 1, 1)
                threadsPerThreadgroup:MTLSizeMake(TG_1K, 1, 1)];
            [enc endEncoding];
            [cbs[f] endCommandBuffer];
            id<MTL4CommandBuffer> submit[1] = {cbs[f]};
            [queue commit:submit count:1];
            seq++;
            [queue signalEvent:event value:seq];
            slot_seq[f] = seq;
        }
        [event waitUntilSignaledValue:seq timeoutMS:10000];
        [heap invalidateCounterRange:NSMakeRange(0, HEAP_SLOTS)];

        for (int i = 0; i < ITERS_1K; i++) {
            int f = (int)(seq % FRAMES);
            if (slot_seq[f] > 0) [event waitUntilSignaledValue:slot_seq[f] timeoutMS:10000];
            [allocs[f] reset];
            [cbs[f] beginCommandBufferWithAllocator:allocs[f]];
            uint64_t t0 = now_ns();
            id<MTL4ComputeCommandEncoder> enc = [cbs[f] computeCommandEncoder];
            [enc writeTimestampWithGranularity:MTL4TimestampGranularityPrecise
                                      intoHeap:heap
                                       atIndex:(NSUInteger)(i * 2)];
            [enc setComputePipelineState:pso];
            [enc setArgumentTable:table];
            [enc dispatchThreads:MTLSizeMake(COUNT_1K, 1, 1)
                threadsPerThreadgroup:MTLSizeMake(TG_1K, 1, 1)];
            [enc writeTimestampWithGranularity:MTL4TimestampGranularityPrecise
                                      intoHeap:heap
                                       atIndex:(NSUInteger)(i * 2 + 1)];
            [enc endEncoding];
            [cbs[f] endCommandBuffer];
            id<MTL4CommandBuffer> submit[1] = {cbs[f]};
            [queue commit:submit count:1];
            seq++;
            [queue signalEvent:event value:seq];
            uint64_t t1 = now_ns();
            slot_seq[f] = seq;
            cpu1k[i] = (double)(t1 - t0) / 1000.0;
        }
        [event waitUntilSignaledValue:seq timeoutMS:10000];
        float out1k = po[COUNT_1K - 1];
        NSData *d1k = [heap resolveCounterRange:NSMakeRange(0, ITERS_1K * 2)];
        if (!d1k || d1k.length < (NSUInteger)(ITERS_1K * 2 * sizeof(uint64_t))) fail("resolve 1k", nil);
        const uint64_t *ts1k = (const uint64_t *)d1k.bytes;
        for (int i = 0; i < ITERS_1K; i++) {
            uint64_t a = ts1k[i * 2];
            uint64_t b = ts1k[i * 2 + 1];
            gpu1k[i] = b >= a ? (double)(b - a) * 1000000.0 / freq : 0.0;
        }

        [heap invalidateCounterRange:NSMakeRange(0, HEAP_SLOTS)];
        for (int i = 0; i < WARMUP; i++) {
            int f = (int)(seq % FRAMES);
            if (slot_seq[f] > 0) [event waitUntilSignaledValue:slot_seq[f] timeoutMS:10000];
            [allocs[f] reset];
            [cbs[f] beginCommandBufferWithAllocator:allocs[f]];
            id<MTL4ComputeCommandEncoder> enc = [cbs[f] computeCommandEncoder];
            [enc setComputePipelineState:pso];
            [enc setArgumentTable:table];
            [enc dispatchThreads:MTLSizeMake(COUNT_1M, 1, 1)
                threadsPerThreadgroup:MTLSizeMake(TG_1M, 1, 1)];
            [enc endEncoding];
            [cbs[f] endCommandBuffer];
            id<MTL4CommandBuffer> submit[1] = {cbs[f]};
            [queue commit:submit count:1];
            seq++;
            [queue signalEvent:event value:seq];
            slot_seq[f] = seq;
        }
        [event waitUntilSignaledValue:seq timeoutMS:10000];

        for (int i = 0; i < ITERS_1M; i++) {
            int f = (int)(seq % FRAMES);
            if (slot_seq[f] > 0) [event waitUntilSignaledValue:slot_seq[f] timeoutMS:10000];
            [allocs[f] reset];
            [cbs[f] beginCommandBufferWithAllocator:allocs[f]];
            uint64_t t0 = now_ns();
            id<MTL4ComputeCommandEncoder> enc = [cbs[f] computeCommandEncoder];
            [enc writeTimestampWithGranularity:MTL4TimestampGranularityPrecise
                                      intoHeap:heap
                                       atIndex:(NSUInteger)(i * 2)];
            [enc setComputePipelineState:pso];
            [enc setArgumentTable:table];
            [enc dispatchThreads:MTLSizeMake(COUNT_1M, 1, 1)
                threadsPerThreadgroup:MTLSizeMake(TG_1M, 1, 1)];
            [enc writeTimestampWithGranularity:MTL4TimestampGranularityPrecise
                                      intoHeap:heap
                                       atIndex:(NSUInteger)(i * 2 + 1)];
            [enc endEncoding];
            [cbs[f] endCommandBuffer];
            id<MTL4CommandBuffer> submit[1] = {cbs[f]};
            [queue commit:submit count:1];
            seq++;
            [queue signalEvent:event value:seq];
            uint64_t t1 = now_ns();
            slot_seq[f] = seq;
            cpu1m[i] = (double)(t1 - t0) / 1000.0;
        }
        [event waitUntilSignaledValue:seq timeoutMS:10000];
        float out1m = po[COUNT_1M - 1];
        NSData *d1m = [heap resolveCounterRange:NSMakeRange(0, ITERS_1M * 2)];
        if (!d1m || d1m.length < (NSUInteger)(ITERS_1M * 2 * sizeof(uint64_t))) fail("resolve 1m", nil);
        const uint64_t *ts1m = (const uint64_t *)d1m.bytes;
        for (int i = 0; i < ITERS_1M; i++) {
            uint64_t a = ts1m[i * 2];
            uint64_t b = ts1m[i * 2 + 1];
            gpu1m[i] = b >= a ? (double)(b - a) * 1000000.0 / freq : 0.0;
        }

        [queue removeResidencySet:rset];

        if (out1k != 1024.5f || out1m != 1048576.5f) {
            fprintf(stderr, "objc bench mismatch: out1k=%.1f out1m=%.1f\n", out1k, out1m);
            return 1;
        }

        printf("objc %.3f %.3f %.3f %.3f %.3f %.3f %.1f %.1f\n",
               pct(cpu1k, ITERS_1K, 0.50),
               pct(cpu1k, ITERS_1K, 0.95),
               pct(gpu1k, ITERS_1K, 0.50),
               pct(cpu1m, ITERS_1M, 0.50),
               pct(cpu1m, ITERS_1M, 0.95),
               pct(gpu1m, ITERS_1M, 0.50),
               out1k,
               out1m);
    }
    return 0;
}
