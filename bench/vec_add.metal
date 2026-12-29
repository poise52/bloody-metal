// Shared Metal 4 compute kernel benchmarked across Blood, Obj-C, Swift, and Rust.
#include <metal_stdlib>
using namespace metal;

kernel void vec_add(
    device const float *a [[buffer(0)]],
    device const float *b [[buffer(1)]],
    device float *out [[buffer(2)]],
    uint gid [[thread_position_in_grid]]) {
    out[gid] = a[gid] + b[gid];
}
