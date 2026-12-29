// Direct Swift Metal 4 compute microbenchmark aligned with Blood, Obj-C, and Rust.
import Darwin
import Foundation
import Metal

let count1K = 1024
let tg1K = 64
let iters1K = 1000
let count1M = 1_048_576
let tg1M = 256
let iters1M = 500
let warmup = 20
let frames = 3
let heapSlots = 2000

@inline(__always)
func nowNs() -> UInt64 {
    var ts = timespec()
    clock_gettime(CLOCK_UPTIME_RAW, &ts)
    return UInt64(ts.tv_sec) * 1_000_000_000 + UInt64(ts.tv_nsec)
}

func pct(_ vals: inout [Double], _ p: Double) -> Double {
    vals.sort()
    let idx = Int(Double(vals.count - 1) * p)
    return vals[idx]
}

func fail(_ msg: String) -> Never {
    fputs("swift bench error: \(msg)\n", stderr)
    exit(1)
}

autoreleasepool {
    let args = CommandLine.arguments
    var cold = false
    let libPath: String
    if args.count == 2 {
        libPath = args[1]
    } else if args.count == 3 && args[1] == "--cold" {
        cold = true
        libPath = args[2]
    } else {
        fputs("usage: \(args[0]) [--cold] <vec_add.metallib>\n", stderr)
        exit(2)
    }

    guard let dev = MTLCreateSystemDefaultDevice() else { fail("no Metal device") }
    guard let queue = dev.makeMTL4CommandQueue() else { fail("makeMTL4CommandQueue") }

    var allocs: [MTL4CommandAllocator] = []
    var cbs: [MTL4CommandBuffer] = []
    var slotSeq: [UInt64] = Array(repeating: 0, count: frames)
    for _ in 0..<frames {
        guard let a = dev.makeCommandAllocator(), let cb = dev.makeCommandBuffer() else {
            fail("allocator/cb")
        }
        allocs.append(a)
        cbs.append(cb)
    }

    guard let event = dev.makeSharedEvent() else { fail("makeSharedEvent") }

    let rdesc = MTLResidencySetDescriptor()
    rdesc.initialCapacity = 8
    let rset: MTLResidencySet
    do {
        rset = try dev.makeResidencySet(descriptor: rdesc)
    } catch {
        fail("makeResidencySet: \(error)")
    }

    let bytes = count1M * MemoryLayout<Float>.stride
    guard
        let bufA = dev.makeBuffer(length: bytes, options: .storageModeShared),
        let bufB = dev.makeBuffer(length: bytes, options: .storageModeShared),
        let bufOut = dev.makeBuffer(length: bytes, options: .storageModeShared)
    else { fail("makeBuffer") }

    let pa = bufA.contents().bindMemory(to: Float.self, capacity: count1M)
    let pb = bufB.contents().bindMemory(to: Float.self, capacity: count1M)
    let po = bufOut.contents().bindMemory(to: Float.self, capacity: count1M)
    for i in 0..<count1M {
        pa[i] = Float(i) + 1.0
        pb[i] = 0.5
    }
    po[count1K - 1] = 0.0
    po[count1M - 1] = 0.0

    rset.addAllocation(bufA)
    rset.addAllocation(bufB)
    rset.addAllocation(bufOut)
    rset.commit()
    queue.addResidencySet(rset)

    let tdesc = MTL4ArgumentTableDescriptor()
    tdesc.maxBufferBindCount = 3
    let table: MTL4ArgumentTable
    let lib: MTLLibrary
    let compiler: MTL4Compiler
    let pso: MTLComputePipelineState
    do {
        table = try dev.makeArgumentTable(descriptor: tdesc)
        table.setAddress(bufA.gpuAddress, index: 0)
        table.setAddress(bufB.gpuAddress, index: 1)
        table.setAddress(bufOut.gpuAddress, index: 2)
        lib = try dev.makeLibrary(URL: URL(fileURLWithPath: libPath))
        compiler = try dev.makeCompiler(descriptor: MTL4CompilerDescriptor())
        let fdesc = MTL4LibraryFunctionDescriptor()
        fdesc.library = lib
        fdesc.name = "vec_add"
        let pdesc = MTL4ComputePipelineDescriptor()
        pdesc.computeFunctionDescriptor = fdesc
        pso = try compiler.makeComputePipelineState(descriptor: pdesc, compilerTaskOptions: nil)
    } catch {
        fail("pipeline setup: \(error)")
    }

    var seq: UInt64 = 0

    if cold {
        let a = allocs[0]
        let cb = cbs[0]
        a.reset()
        cb.beginCommandBuffer(allocator: a)
        guard let enc = cb.makeComputeCommandEncoder() else { fail("computeEncoder") }
        enc.setComputePipelineState(pso)
        enc.setArgumentTable(table)
        enc.dispatchThreads(
            threadsPerGrid: MTLSize(width: count1M, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tg1M, height: 1, depth: 1))
        enc.endEncoding()
        cb.endCommandBuffer()
        queue.commit([cb])
        seq = 1
        queue.signalEvent(event, value: seq)
        _ = event.wait(untilSignaledValue: seq, timeoutMS: 10000)
        let last = po[count1M - 1]
        queue.removeResidencySet(rset)
        if last != 1_048_576.5 { fail("cold correctness mismatch") }
        exit(0)
    }

    let hdesc = MTL4CounterHeapDescriptor()
    hdesc.type = .timestamp
    hdesc.count = heapSlots
    let heap: MTL4CounterHeap
    do {
        heap = try dev.makeCounterHeap(descriptor: hdesc)
    } catch {
        fail("makeCounterHeap: \(error)")
    }
    let freq = Double(dev.queryTimestampFrequency())
    if freq <= 0.0 { fail("invalid timestamp frequency") }

    var cpu1K = [Double](repeating: 0.0, count: iters1K)
    var gpu1K = [Double](repeating: 0.0, count: iters1K)
    var cpu1M = [Double](repeating: 0.0, count: iters1M)
    var gpu1M = [Double](repeating: 0.0, count: iters1M)

    for _ in 0..<warmup {
        let f = Int(seq % UInt64(frames))
        if slotSeq[f] > 0 { _ = event.wait(untilSignaledValue: slotSeq[f], timeoutMS: 10000) }
        allocs[f].reset()
        cbs[f].beginCommandBuffer(allocator: allocs[f])
        guard let enc = cbs[f].makeComputeCommandEncoder() else { fail("computeEncoder") }
        enc.setComputePipelineState(pso)
        enc.setArgumentTable(table)
        enc.dispatchThreads(
            threadsPerGrid: MTLSize(width: count1K, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tg1K, height: 1, depth: 1))
        enc.endEncoding()
        cbs[f].endCommandBuffer()
        queue.commit([cbs[f]])
        seq += 1
        queue.signalEvent(event, value: seq)
        slotSeq[f] = seq
    }
    _ = event.wait(untilSignaledValue: seq, timeoutMS: 10000)
    heap.invalidateCounterRange(0..<heapSlots)

    for i in 0..<iters1K {
        let f = Int(seq % UInt64(frames))
        if slotSeq[f] > 0 { _ = event.wait(untilSignaledValue: slotSeq[f], timeoutMS: 10000) }
        allocs[f].reset()
        cbs[f].beginCommandBuffer(allocator: allocs[f])
        let t0 = nowNs()
        guard let enc = cbs[f].makeComputeCommandEncoder() else { fail("computeEncoder") }
        enc.writeTimestamp(granularity: .precise, counterHeap: heap, index: i * 2)
        enc.setComputePipelineState(pso)
        enc.setArgumentTable(table)
        enc.dispatchThreads(
            threadsPerGrid: MTLSize(width: count1K, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tg1K, height: 1, depth: 1))
        enc.writeTimestamp(granularity: .precise, counterHeap: heap, index: i * 2 + 1)
        enc.endEncoding()
        cbs[f].endCommandBuffer()
        queue.commit([cbs[f]])
        seq += 1
        queue.signalEvent(event, value: seq)
        let t1 = nowNs()
        slotSeq[f] = seq
        cpu1K[i] = Double(t1 - t0) / 1000.0
    }
    _ = event.wait(untilSignaledValue: seq, timeoutMS: 10000)
    let out1K = po[count1K - 1]
    guard let d1K = try? heap.resolveCounterRange(0..<(iters1K * 2)) else { fail("resolve 1k") }
    d1K.withUnsafeBytes { raw in
        let ts = raw.bindMemory(to: UInt64.self)
        for i in 0..<iters1K {
            let a = ts[i * 2]
            let b = ts[i * 2 + 1]
            gpu1K[i] = b >= a ? Double(b - a) * 1_000_000.0 / freq : 0.0
        }
    }

    heap.invalidateCounterRange(0..<heapSlots)
    for _ in 0..<warmup {
        let f = Int(seq % UInt64(frames))
        if slotSeq[f] > 0 { _ = event.wait(untilSignaledValue: slotSeq[f], timeoutMS: 10000) }
        allocs[f].reset()
        cbs[f].beginCommandBuffer(allocator: allocs[f])
        guard let enc = cbs[f].makeComputeCommandEncoder() else { fail("computeEncoder") }
        enc.setComputePipelineState(pso)
        enc.setArgumentTable(table)
        enc.dispatchThreads(
            threadsPerGrid: MTLSize(width: count1M, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tg1M, height: 1, depth: 1))
        enc.endEncoding()
        cbs[f].endCommandBuffer()
        queue.commit([cbs[f]])
        seq += 1
        queue.signalEvent(event, value: seq)
        slotSeq[f] = seq
    }
    _ = event.wait(untilSignaledValue: seq, timeoutMS: 10000)

    for i in 0..<iters1M {
        let f = Int(seq % UInt64(frames))
        if slotSeq[f] > 0 { _ = event.wait(untilSignaledValue: slotSeq[f], timeoutMS: 10000) }
        allocs[f].reset()
        cbs[f].beginCommandBuffer(allocator: allocs[f])
        let t0 = nowNs()
        guard let enc = cbs[f].makeComputeCommandEncoder() else { fail("computeEncoder") }
        enc.writeTimestamp(granularity: .precise, counterHeap: heap, index: i * 2)
        enc.setComputePipelineState(pso)
        enc.setArgumentTable(table)
        enc.dispatchThreads(
            threadsPerGrid: MTLSize(width: count1M, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: tg1M, height: 1, depth: 1))
        enc.writeTimestamp(granularity: .precise, counterHeap: heap, index: i * 2 + 1)
        enc.endEncoding()
        cbs[f].endCommandBuffer()
        queue.commit([cbs[f]])
        seq += 1
        queue.signalEvent(event, value: seq)
        let t1 = nowNs()
        slotSeq[f] = seq
        cpu1M[i] = Double(t1 - t0) / 1000.0
    }
    _ = event.wait(untilSignaledValue: seq, timeoutMS: 10000)
    let out1M = po[count1M - 1]
    guard let d1M = try? heap.resolveCounterRange(0..<(iters1M * 2)) else { fail("resolve 1m") }
    d1M.withUnsafeBytes { raw in
        let ts = raw.bindMemory(to: UInt64.self)
        for i in 0..<iters1M {
            let a = ts[i * 2]
            let b = ts[i * 2 + 1]
            gpu1M[i] = b >= a ? Double(b - a) * 1_000_000.0 / freq : 0.0
        }
    }

    queue.removeResidencySet(rset)

    if out1K != 1024.5 || out1M != 1_048_576.5 {
        fputs("swift bench mismatch: out1k=\(out1K) out1m=\(out1M)\n", stderr)
        exit(1)
    }

    print(String(
        format: "swift %.3f %.3f %.3f %.3f %.3f %.3f %.1f %.1f",
        pct(&cpu1K, 0.50),
        pct(&cpu1K, 0.95),
        pct(&gpu1K, 0.50),
        pct(&cpu1M, 0.50),
        pct(&cpu1M, 0.95),
        pct(&gpu1M, 0.50),
        out1K,
        out1M))
}
