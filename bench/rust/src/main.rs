// Direct Rust objc2-metal 0.3.2 Metal 4 compute microbenchmark aligned with Blood, Obj-C, and Swift.
use std::ptr::NonNull;
use std::slice;
use std::time::Instant;

use objc2::rc::{autoreleasepool, Retained};
use objc2::runtime::ProtocolObject;
use objc2_foundation::{NSRange, NSString, NSURL};
use objc2_metal::{
    MTL4ArgumentTable, MTL4ArgumentTableDescriptor, MTL4CommandAllocator, MTL4CommandBuffer,
    MTL4CommandEncoder, MTL4CommandQueue, MTL4Compiler, MTL4CompilerDescriptor,
    MTL4ComputeCommandEncoder, MTL4ComputePipelineDescriptor, MTL4CounterHeap,
    MTL4CounterHeapDescriptor, MTL4CounterHeapType, MTL4LibraryFunctionDescriptor,
    MTL4TimestampGranularity, MTLAllocation, MTLBuffer, MTLCreateSystemDefaultDevice, MTLDevice,
    MTLEvent, MTLResidencySet, MTLResidencySetDescriptor, MTLResourceOptions, MTLSharedEvent,
    MTLSize,
};

const COUNT_1K: usize = 1024;
const TG_1K: usize = 64;
const ITERS_1K: usize = 1000;
const COUNT_1M: usize = 1_048_576;
const TG_1M: usize = 256;
const ITERS_1M: usize = 500;
const WARMUP: usize = 20;
const FRAMES: usize = 3;
const HEAP_SLOTS: usize = 2000;

fn pct(vals: &mut [f64], p: f64) -> f64 {
    vals.sort_by(|a, b| a.total_cmp(b));
    let idx = ((vals.len() - 1) as f64 * p) as usize;
    vals[idx]
}

fn fail(msg: &str) -> ! {
    eprintln!("rust bench error: {msg}");
    std::process::exit(1);
}

fn main() {
    autoreleasepool(|_| {
        let args: Vec<String> = std::env::args().collect();
        let (cold, lib_path) = match args.as_slice() {
            [_, path] => (false, path.as_str()),
            [_, flag, path] if flag == "--cold" => (true, path.as_str()),
            _ => {
                eprintln!("usage: {} [--cold] <vec_add.metallib>", args[0]);
                std::process::exit(2);
            }
        };

        let dev = MTLCreateSystemDefaultDevice().unwrap_or_else(|| fail("no Metal device"));
        let queue = dev.newMTL4CommandQueue().unwrap_or_else(|| fail("newMTL4CommandQueue"));

        let mut allocs: Vec<Retained<ProtocolObject<dyn MTL4CommandAllocator>>> = Vec::with_capacity(FRAMES);
        let mut cbs: Vec<Retained<ProtocolObject<dyn MTL4CommandBuffer>>> = Vec::with_capacity(FRAMES);
        let mut slot_seq = [0u64; FRAMES];
        for _ in 0..FRAMES {
            allocs.push(dev.newCommandAllocator().unwrap_or_else(|| fail("newCommandAllocator")));
            cbs.push(dev.newCommandBuffer().unwrap_or_else(|| fail("newCommandBuffer")));
        }

        let event = dev.newSharedEvent().unwrap_or_else(|| fail("newSharedEvent"));
        let event_ref: &ProtocolObject<dyn MTLEvent> = ProtocolObject::from_ref(&*event);

        let rdesc = MTLResidencySetDescriptor::new();
        unsafe { rdesc.setInitialCapacity(8) };
        let rset = dev
            .newResidencySetWithDescriptor_error(&rdesc)
            .unwrap_or_else(|e| fail(&format!("newResidencySet: {e:?}")));

        let bytes = COUNT_1M * std::mem::size_of::<f32>();
        let buf_a = dev
            .newBufferWithLength_options(bytes, MTLResourceOptions::StorageModeShared)
            .unwrap_or_else(|| fail("buf_a"));
        let buf_b = dev
            .newBufferWithLength_options(bytes, MTLResourceOptions::StorageModeShared)
            .unwrap_or_else(|| fail("buf_b"));
        let buf_out = dev
            .newBufferWithLength_options(bytes, MTLResourceOptions::StorageModeShared)
            .unwrap_or_else(|| fail("buf_out"));

        let (pa, pb, po) = unsafe {
            (
                slice::from_raw_parts_mut(buf_a.contents().as_ptr().cast::<f32>(), COUNT_1M),
                slice::from_raw_parts_mut(buf_b.contents().as_ptr().cast::<f32>(), COUNT_1M),
                slice::from_raw_parts_mut(buf_out.contents().as_ptr().cast::<f32>(), COUNT_1M),
            )
        };
        for i in 0..COUNT_1M {
            pa[i] = i as f32 + 1.0;
            pb[i] = 0.5;
        }
        po[COUNT_1K - 1] = 0.0;
        po[COUNT_1M - 1] = 0.0;

        rset.addAllocation(ProtocolObject::<dyn MTLAllocation>::from_ref(&*buf_a));
        rset.addAllocation(ProtocolObject::<dyn MTLAllocation>::from_ref(&*buf_b));
        rset.addAllocation(ProtocolObject::<dyn MTLAllocation>::from_ref(&*buf_out));
        rset.commit();
        queue.addResidencySet(&rset);

        let tdesc = MTL4ArgumentTableDescriptor::new();
        tdesc.setMaxBufferBindCount(3);
        let table = dev
            .newArgumentTableWithDescriptor_error(&tdesc)
            .unwrap_or_else(|e| fail(&format!("newArgumentTable: {e:?}")));
        unsafe {
            table.setAddress_atIndex(buf_a.gpuAddress(), 0);
            table.setAddress_atIndex(buf_b.gpuAddress(), 1);
            table.setAddress_atIndex(buf_out.gpuAddress(), 2);
        }

        let url = NSURL::fileURLWithPath(&NSString::from_str(lib_path));
        let lib = dev
            .newLibraryWithURL_error(&url)
            .unwrap_or_else(|e| fail(&format!("newLibraryWithURL: {e:?}")));
        let cdesc = MTL4CompilerDescriptor::new();
        let compiler = dev
            .newCompilerWithDescriptor_error(&cdesc)
            .unwrap_or_else(|e| fail(&format!("newCompiler: {e:?}")));
        let fdesc = MTL4LibraryFunctionDescriptor::new();
        fdesc.setLibrary(Some(&lib));
        fdesc.setName(Some(&NSString::from_str("vec_add")));
        let pdesc = MTL4ComputePipelineDescriptor::new();
        pdesc.setComputeFunctionDescriptor(Some(&fdesc));
        let pso = compiler
            .newComputePipelineStateWithDescriptor_compilerTaskOptions_error(&pdesc, None)
            .unwrap_or_else(|e| fail(&format!("newComputePipelineState: {e:?}")));

        let mut seq: u64 = 0;

        if cold {
            allocs[0].reset();
            cbs[0].beginCommandBufferWithAllocator(&allocs[0]);
            let enc = cbs[0].computeCommandEncoder().unwrap_or_else(|| fail("computeEncoder"));
            enc.setComputePipelineState(&pso);
            enc.setArgumentTable(Some(&table));
            enc.dispatchThreads_threadsPerThreadgroup(
                MTLSize { width: COUNT_1M, height: 1, depth: 1 },
                MTLSize { width: TG_1M, height: 1, depth: 1 },
            );
            enc.endEncoding();
            cbs[0].endCommandBuffer();
            let cb_ptr = NonNull::from(&*cbs[0]);
            unsafe {
                queue.commit_count(NonNull::from(&cb_ptr), 1);
            }
            seq = 1;
            queue.signalEvent_value(event_ref, seq);
            event.waitUntilSignaledValue_timeoutMS(seq, 10_000);
            let last = po[COUNT_1M - 1];
            queue.removeResidencySet(&rset);
            if last != 1_048_576.5 {
                fail("cold correctness mismatch");
            }
            return;
        }

        let hdesc = MTL4CounterHeapDescriptor::new();
        hdesc.setType(MTL4CounterHeapType::Timestamp);
        unsafe { hdesc.setCount(HEAP_SLOTS) };
        let heap = dev
            .newCounterHeapWithDescriptor_error(&hdesc)
            .unwrap_or_else(|e| fail(&format!("newCounterHeap: {e:?}")));
        let freq = dev.queryTimestampFrequency() as f64;
        if freq <= 0.0 {
            fail("invalid timestamp frequency");
        }

        let mut cpu1k = vec![0.0f64; ITERS_1K];
        let mut gpu1k = vec![0.0f64; ITERS_1K];
        let mut cpu1m = vec![0.0f64; ITERS_1M];
        let mut gpu1m = vec![0.0f64; ITERS_1M];

        for _ in 0..WARMUP {
            let f = (seq as usize) % FRAMES;
            if slot_seq[f] > 0 {
                event.waitUntilSignaledValue_timeoutMS(slot_seq[f], 10_000);
            }
            allocs[f].reset();
            cbs[f].beginCommandBufferWithAllocator(&allocs[f]);
            let enc = cbs[f].computeCommandEncoder().unwrap_or_else(|| fail("computeEncoder"));
            enc.setComputePipelineState(&pso);
            enc.setArgumentTable(Some(&table));
            enc.dispatchThreads_threadsPerThreadgroup(
                MTLSize { width: COUNT_1K, height: 1, depth: 1 },
                MTLSize { width: TG_1K, height: 1, depth: 1 },
            );
            enc.endEncoding();
            cbs[f].endCommandBuffer();
            let cb_ptr = NonNull::from(&*cbs[f]);
            unsafe {
                queue.commit_count(NonNull::from(&cb_ptr), 1);
            }
            seq += 1;
            queue.signalEvent_value(event_ref, seq);
            slot_seq[f] = seq;
        }
        event.waitUntilSignaledValue_timeoutMS(seq, 10_000);
        unsafe {
            heap.invalidateCounterRange(NSRange::new(0, HEAP_SLOTS));
        }

        for (i, cpu_slot) in cpu1k.iter_mut().enumerate() {
            let f = (seq as usize) % FRAMES;
            if slot_seq[f] > 0 {
                event.waitUntilSignaledValue_timeoutMS(slot_seq[f], 10_000);
            }
            allocs[f].reset();
            cbs[f].beginCommandBufferWithAllocator(&allocs[f]);
            let t0 = Instant::now();
            let enc = cbs[f].computeCommandEncoder().unwrap_or_else(|| fail("computeEncoder"));
            unsafe {
                enc.writeTimestampWithGranularity_intoHeap_atIndex(
                    MTL4TimestampGranularity::Precise,
                    &heap,
                    i * 2,
                );
            }
            enc.setComputePipelineState(&pso);
            enc.setArgumentTable(Some(&table));
            enc.dispatchThreads_threadsPerThreadgroup(
                MTLSize { width: COUNT_1K, height: 1, depth: 1 },
                MTLSize { width: TG_1K, height: 1, depth: 1 },
            );
            unsafe {
                enc.writeTimestampWithGranularity_intoHeap_atIndex(
                    MTL4TimestampGranularity::Precise,
                    &heap,
                    i * 2 + 1,
                );
            }
            enc.endEncoding();
            cbs[f].endCommandBuffer();
            let cb_ptr = NonNull::from(&*cbs[f]);
            unsafe {
                queue.commit_count(NonNull::from(&cb_ptr), 1);
            }
            seq += 1;
            queue.signalEvent_value(event_ref, seq);
            *cpu_slot = t0.elapsed().as_nanos() as f64 / 1000.0;
            slot_seq[f] = seq;
        }
        event.waitUntilSignaledValue_timeoutMS(seq, 10_000);
        let out1k = po[COUNT_1K - 1];
        let d1k = unsafe { heap.resolveCounterRange(NSRange::new(0, ITERS_1K * 2)) }
            .unwrap_or_else(|| fail("resolve 1k"));
        let ts1k = unsafe {
            slice::from_raw_parts(d1k.as_bytes_unchecked().as_ptr().cast::<u64>(), ITERS_1K * 2)
        };
        for i in 0..ITERS_1K {
            let a = ts1k[i * 2];
            let b = ts1k[i * 2 + 1];
            gpu1k[i] = if b >= a { (b - a) as f64 * 1_000_000.0 / freq } else { 0.0 };
        }

        unsafe {
            heap.invalidateCounterRange(NSRange::new(0, HEAP_SLOTS));
        }
        for _ in 0..WARMUP {
            let f = (seq as usize) % FRAMES;
            if slot_seq[f] > 0 {
                event.waitUntilSignaledValue_timeoutMS(slot_seq[f], 10_000);
            }
            allocs[f].reset();
            cbs[f].beginCommandBufferWithAllocator(&allocs[f]);
            let enc = cbs[f].computeCommandEncoder().unwrap_or_else(|| fail("computeEncoder"));
            enc.setComputePipelineState(&pso);
            enc.setArgumentTable(Some(&table));
            enc.dispatchThreads_threadsPerThreadgroup(
                MTLSize { width: COUNT_1M, height: 1, depth: 1 },
                MTLSize { width: TG_1M, height: 1, depth: 1 },
            );
            enc.endEncoding();
            cbs[f].endCommandBuffer();
            let cb_ptr = NonNull::from(&*cbs[f]);
            unsafe {
                queue.commit_count(NonNull::from(&cb_ptr), 1);
            }
            seq += 1;
            queue.signalEvent_value(event_ref, seq);
            slot_seq[f] = seq;
        }
        event.waitUntilSignaledValue_timeoutMS(seq, 10_000);

        for (i, cpu_slot) in cpu1m.iter_mut().enumerate() {
            let f = (seq as usize) % FRAMES;
            if slot_seq[f] > 0 {
                event.waitUntilSignaledValue_timeoutMS(slot_seq[f], 10_000);
            }
            allocs[f].reset();
            cbs[f].beginCommandBufferWithAllocator(&allocs[f]);
            let t0 = Instant::now();
            let enc = cbs[f].computeCommandEncoder().unwrap_or_else(|| fail("computeEncoder"));
            unsafe {
                enc.writeTimestampWithGranularity_intoHeap_atIndex(
                    MTL4TimestampGranularity::Precise,
                    &heap,
                    i * 2,
                );
            }
            enc.setComputePipelineState(&pso);
            enc.setArgumentTable(Some(&table));
            enc.dispatchThreads_threadsPerThreadgroup(
                MTLSize { width: COUNT_1M, height: 1, depth: 1 },
                MTLSize { width: TG_1M, height: 1, depth: 1 },
            );
            unsafe {
                enc.writeTimestampWithGranularity_intoHeap_atIndex(
                    MTL4TimestampGranularity::Precise,
                    &heap,
                    i * 2 + 1,
                );
            }
            enc.endEncoding();
            cbs[f].endCommandBuffer();
            let cb_ptr = NonNull::from(&*cbs[f]);
            unsafe {
                queue.commit_count(NonNull::from(&cb_ptr), 1);
            }
            seq += 1;
            queue.signalEvent_value(event_ref, seq);
            *cpu_slot = t0.elapsed().as_nanos() as f64 / 1000.0;
            slot_seq[f] = seq;
        }
        event.waitUntilSignaledValue_timeoutMS(seq, 10_000);
        let out1m = po[COUNT_1M - 1];
        let d1m = unsafe { heap.resolveCounterRange(NSRange::new(0, ITERS_1M * 2)) }
            .unwrap_or_else(|| fail("resolve 1m"));
        let ts1m = unsafe {
            slice::from_raw_parts(d1m.as_bytes_unchecked().as_ptr().cast::<u64>(), ITERS_1M * 2)
        };
        for i in 0..ITERS_1M {
            let a = ts1m[i * 2];
            let b = ts1m[i * 2 + 1];
            gpu1m[i] = if b >= a { (b - a) as f64 * 1_000_000.0 / freq } else { 0.0 };
        }

        queue.removeResidencySet(&rset);

        if out1k != 1024.5 || out1m != 1_048_576.5 {
            eprintln!("rust bench mismatch: out1k={out1k:.1} out1m={out1m:.1}");
            std::process::exit(1);
        }

        println!(
            "rust {:.3} {:.3} {:.3} {:.3} {:.3} {:.3} {:.1} {:.1}",
            pct(&mut cpu1k, 0.50),
            pct(&mut cpu1k, 0.95),
            pct(&mut gpu1k, 0.50),
            pct(&mut cpu1m, 0.50),
            pct(&mut cpu1m, 0.95),
            pct(&mut gpu1m, 0.50),
            out1k,
            out1m
        );
    });
}
