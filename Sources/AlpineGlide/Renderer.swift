import Foundation
import Metal
import MetalPerformanceShaders
import QuartzCore
import simd
import SkiInput

struct Uniforms {
    var viewProj = float4x4(), shadowNear = float4x4(), shadowFar = float4x4()
    var cam = F4(), right = F4(), up = F4(), fwd = F4(), sunDir = F4(), sunCol = F4(), zenith = F4(), horizon = F4()
    var fog = F4(), misc = F4(), origin = F4(), track = F4(), res = F4(), ski0 = F4(), ski1 = F4(), skiDown = F4(), skiPrev0 = F4(), skiPrev1 = F4(), hill = F4(), ta0 = F4(), ta1 = F4(), tb0 = F4(), tb1 = F4(), form = F4(), marks = F4(), pieces = (F4(), F4(), F4(), F4(), F4(), F4(), F4(), F4()), peak = F4(), second = F4()
}

final class Renderer {
    let device: MTLDevice, queue: MTLCommandQueue
    var renderScale = 0.65
    private(set) var gpuMS = 0.0

    private let lib: MTLLibrary
    private var pipes: [String: MTLRenderPipelineState] = [:]
    private let trackPipe: MTLComputePipelineState, noisePipe: MTLComputePipelineState, heightPipe: MTLComputePipelineState, reliefPipe: MTLComputePipelineState
    private let depthWrite: MTLDepthStencilState, shadowDepth: MTLDepthStencilState
    private let lightTrees: [(buf: MTLBuffer, n: Int)]
    private let meshes: [(buf: MTLBuffer, n: Int)]            // tree, tree, pole, ski
    private let patch: Grid, far: Grid, mount: Grid
    private var tracks: MTLTexture!, noise: MTLTexture!, heights: MTLTexture!, relief: MTLTexture!, ring: F4?, carved = false, prevTrack: SIMD2<Double>?, prevSki: [F4]?, prevOrigin = SIMD2<Double>(0, 0)
    private let shNear: MTLTexture, shFar: MTLTexture
    private var t: [String: MTLTexture] = [:], size = SIMD2(0, 0)
    private let blurA: MPSImageGaussianBlur, blurB: MPSImageGaussianBlur
    private let gate = DispatchSemaphore(value: 2)
    private let hdr = MTLPixelFormat.rgba16Float

    private struct Grid {
        var n: SIMD2<UInt32>, idx: MTLBuffer, count: Int
        init(_ d: MTLDevice, _ w: Int, _ h: Int) {
            var a = [UInt32](); a.reserveCapacity((w - 1) * (h - 1) * 6)
            for y in 0..<h - 1 { for x in 0..<w - 1 {
                let i = UInt32(y * w + x), W = UInt32(w); a += [i, i + 1, i + W, i + 1, i + W + 1, i + W]
            } }
            n = SIMD2(UInt32(w), UInt32(h)); count = a.count
            idx = d.makeBuffer(bytes: a, length: a.count * 4, options: .storageModeShared)!
        }
    }

    init() throws {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { throw NSError(domain: "No Metal GPU", code: 1) }
        device = d; queue = q
        let url = Bundle.main.url(forResource: "Shaders", withExtension: "metal") ?? Bundle.module.url(forResource: "Shaders", withExtension: "metal")!
        let library = try d.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)
        lib = library
        noisePipe = try d.makeComputePipelineState(function: library.makeFunction(name: "noiseFill")!)
        heightPipe = try d.makeComputePipelineState(function: library.makeFunction(name: "ringHeight")!); reliefPipe = try d.makeComputePipelineState(function: library.makeFunction(name: "ringRelief")!)
        trackPipe = try d.makeComputePipelineState(function: library.makeFunction(name: "trackUpdate")!)
        func ds(_ f: MTLCompareFunction) -> MTLDepthStencilState {
            let s = MTLDepthStencilDescriptor(); s.depthCompareFunction = f; s.isDepthWriteEnabled = true; return d.makeDepthStencilState(descriptor: s)!
        }
        depthWrite = ds(.greater); shadowDepth = ds(.less)
        let models: [[Vert]] = [MeshBuilder.tree(seed: 5), MeshBuilder.tree(seed: 23), MeshBuilder.pole(), MeshBuilder.ski(), MeshBuilder.gate("START"), MeshBuilder.gate("FINISH"), MeshBuilder.skiPole()] + Rail.Kind.allCases.flatMap { k in [false, true].map { MeshBuilder.rail(k, small: $0) } } + [MeshBuilder.railRamp(), MeshBuilder.chair(fine: false), MeshBuilder.liftTower(), MeshBuilder.cable(), MeshBuilder.liftStation(), MeshBuilder.rider(), MeshBuilder.riderHead(), MeshBuilder.rider(greeter: true), MeshBuilder.upperArm(), MeshBuilder.forearm(peace: false), MeshBuilder.forearm(peace: true), MeshBuilder.riderHead(fine: true), MeshBuilder.gondola(), MeshBuilder.chair(fine: true), MeshBuilder.chairBar(), MeshBuilder.rider(standing: true), MeshBuilder.gondola(door: true), MeshBuilder.liftHut(), MeshBuilder.wing(), MeshBuilder.ring(), MeshBuilder.board(), MeshBuilder.penguin(), MeshBuilder.flipper(), MeshBuilder.webbedFoot()]
        func load(_ m: [[Vert]]) -> [(buf: MTLBuffer, n: Int)] { m.map {
            (d.makeBuffer(bytes: $0, length: $0.count * MemoryLayout<Vert>.stride, options: .storageModeShared)!, $0.count)
        } }
        meshes = load(models); lightTrees = load([5, 23].map { MeshBuilder.tree(seed: $0, light: true) })
        patch = Grid(d, 340, 340); far = Grid(d, 385, 589); mount = Grid(d, 901, 190)
        func tex(_ f: MTLPixelFormat, _ w: Int, _ h: Int, _ u: MTLTextureUsage) -> MTLTexture {
            let x = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
            x.usage = u; x.storageMode = .private; return d.makeTexture(descriptor: x)!
        }
        tracks = tex(.r16Float, 2048, 2048, [.shaderRead, .shaderWrite])
        noise = tex(.rg16Unorm, 1024, 1024, [.shaderRead, .shaderWrite])
        heights = tex(.r16Unorm, 2048, 2048, [.shaderRead, .shaderWrite]); relief = tex(.rgba8Unorm, 2048, 2048, [.shaderRead, .shaderWrite])
        shNear = tex(.depth32Float, 2048, 2048, [.renderTarget, .shaderRead]); shFar = tex(.depth32Float, 3072, 3072, [.renderTarget, .shaderRead])
        blurA = MPSImageGaussianBlur(device: d, sigma: 3.5); blurB = MPSImageGaussianBlur(device: d, sigma: 18)
        blurA.edgeMode = .clamp; blurB.edgeMode = .clamp

        func pipe(_ name: String, _ v: String, _ f: String?, _ c: [MTLPixelFormat], depth: Bool = false, blend: Bool = false) throws {
            let p = MTLRenderPipelineDescriptor(); p.vertexFunction = library.makeFunction(name: v)
            if let f { let c = MTLFunctionConstantValues(); if name == "trees" { var on = true; c.setConstantValue(&on, type: .bool, index: 0) }; p.fragmentFunction = try library.makeFunction(name: f, constantValues: c) }
            for (i, k) in c.enumerated() { p.colorAttachments[i].pixelFormat = k }
            if depth { p.depthAttachmentPixelFormat = .depth32Float }
            if blend {
                let a = p.colorAttachments[0]!; a.isBlendingEnabled = true
                a.sourceRGBBlendFactor = .one; a.destinationRGBBlendFactor = .oneMinusSourceAlpha
                a.sourceAlphaBlendFactor = .zero; a.destinationAlphaBlendFactor = .one
            }
            pipes[name] = try d.makeRenderPipelineState(descriptor: p)
        }
        let gb: [MTLPixelFormat] = [.rgba8Unorm, .rgba16Float]
        try pipe("mesh", "meshV", "meshF", gb, depth: true)
        try pipe("trees", "meshV", "meshF", gb, depth: true)
        try pipe("patch", "patchV", "markF", gb, depth: true)
        try pipe("far", "farV", "markF", gb, depth: true)
        try pipe("mount", "mountV", "markF", gb, depth: true)
        try pipe("meshSh", "meshShadowV", nil, [], depth: true)
        try pipe("patchSh", "patchShadowV", nil, [], depth: true)
        try pipe("snow", "fsV", "snowF", gb)
        try pipe("ao", "fsV", "aoF", [.r8Unorm]); try pipe("aoBlur", "fsV", "aoBlurF", [.r8Unorm])
        try pipe("light", "fsV", "lightF", [hdr]); try pipe("ssr", "fsV", "ssrF", [hdr])
        try pipe("spray", "sprayV", "partF", [hdr], blend: true); try pipe("fall", "fallV", "partF", [hdr], blend: true)
        try pipe("bright", "fsV", "brightF", [hdr]); try pipe("tone", "fsV", "toneF", [.rgba8Unorm])
        try pipe("fxaa", "fsV", "fxaaF", [.bgra8Unorm])
    }

    private func resize(_ w: Int, _ h: Int) {
        guard size != SIMD2(w, h) else { return }
        size = SIMD2(w, h)
        func make(_ n: String, _ f: MTLPixelFormat, _ k: Int, _ extra: MTLTextureUsage = []) {
            let x = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: max(w / k, 1), height: max(h / k, 1), mipmapped: false)
            x.usage = [.renderTarget, .shaderRead, extra]; x.storageMode = .private; t[n] = device.makeTexture(descriptor: x)!
        }
        make("depth", .depth32Float, 1); make("ga", .rgba8Unorm, 1); make("gb", .rgba16Float, 1)
        make("ao0", .r8Unorm, 2); make("ao1", .r8Unorm, 2); make("lit", hdr, 1); make("hdr", hdr, 1); make("ldr", .rgba8Unorm, 1)
        make("br", hdr, 4); make("b1", hdr, 4, .shaderWrite); make("b2", hdr, 4, .shaderWrite)
    }

    private(set) var best = 1e9
    var skip: Set<String> = []        // for --bench: parts to leave out
    func draw(_ w: World, to target: MTLTexture, prepare: ((MTLCommandBuffer) -> Void)? = nil, wait: Bool = false) {
        gate.wait()
        resize(Int(Double(target.width) * renderScale), Int(Double(target.height) * renderScale))
        let cb = queue.makeCommandBuffer()!
        cb.addCompletedHandler { [weak self, gate] b in
            gate.signal(); if b.error != nil { print("GPU error:", b.error!) }
            let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
            if let s = self, ms > 0 { s.best = min(s.best, ms) }
            DispatchQueue.main.async { if let s = self { s.gpuMS += (ms - s.gpuMS) * (s.gpuMS == 0 ? 1 : 0.08) } }
        }
        var u = uniforms(w)
        let instances = w.scenery() + [(w.board ? [] : (0..<2).map { Inst(m: w.skiMat[$0], color: w.skiColors[$0]) }) + w.rivalInsts(2)] + w.gates() + [w.poleMat.enumerated().map { Inst(m: $0.element, color: F4(w.skiColors[$0.offset].xyz, 1)) }] + w.rails() + w.chairs + w.sportParts + [(w.board ? [Inst(m: w.skiMat[0], color: w.skiColors[0])] : []) + w.rivalInsts(1)] + w.drawPenguins()
        let ib = instances.map { a in device.makeBuffer(bytes: a.isEmpty ? [Inst(m: .init(), color: .zero)] : a, length: max(a.count, 1) * MemoryLayout<Inst>.stride, options: .storageModeShared)! }
        let UL = MemoryLayout<Uniforms>.stride
        // Trees are the heaviest thing here, so draw only those that can be seen or can cast a shadow in view.
        func trees(_ i: Int, _ keep: (F3) -> Bool) -> (MTLBuffer, Int)? {
            let a = instances[i].filter { keep($0.m.columns.3.xyz) }
            return a.isEmpty ? nil : (device.makeBuffer(bytes: a, length: a.count * MemoryLayout<Inst>.stride, options: .storageModeShared)!, a.count)
        }
        let reach = 11.0 as Float, tanX = w.tanY * Float(target.width) / Float(target.height), sx = sqrt(1 + tanX * tanX)
        func seen(_ p: F3) -> Float? {      // distance ahead, or nil outside the view
            let d = p - w.eye, z = dot(d, w.fwd); return z > -reach && abs(dot(d, w.right)) < z * tanX + reach * sx ? z : nil
        }
        let closeTrees = (0..<2).map { trees($0) { seen($0).map { $0 < 42 } ?? false } }, farTrees = (0..<2).map { trees($0) { seen($0).map { $0 >= 42 } ?? false } }
        let shadeTrees = (0..<2).map { trees($0) { p in let q = u.shadowFar * F4(p, 1); return abs(q.x) < 1.15 && abs(q.y) < 1.15 } }

        // Ski tracks.
        let dst = tracks
        let ce = cb.makeComputeCommandEncoder()!
        if !carved { ce.setComputePipelineState(noisePipe); ce.setTexture(noise, index: 0); ce.dispatchThreads(MTLSize(width: 1024, height: 1024, depth: 1), threadsPerThreadgroup: MTLSize(width: 32, height: 16, depth: 1)) }
        if ring != u.peak {      // new mountains, once for each place
            let all = MTLSize(width: 2048, height: 2048, depth: 1), group = MTLSize(width: 32, height: 16, depth: 1); ring = u.peak
            ce.setComputePipelineState(heightPipe); ce.setTexture(heights, index: 0); ce.setBytes(&u.peak, length: 16, index: 0); ce.dispatchThreads(all, threadsPerThreadgroup: group)
            ce.setComputePipelineState(reliefPipe); ce.setTexture(relief, index: 1); ce.dispatchThreads(all, threadsPerThreadgroup: group)
        }
        ce.setComputePipelineState(trackPipe); ce.setTexture(dst, index: 0); ce.setBytes(&u, length: UL, index: 0)
        func carve(_ a: SIMD2<Float>, _ b: SIMD2<Float>) {      // a rectangle of ground, in metres. It may run off the edge of the texture, which repeats.
            let k = 2048 / 24 as Float; var from = SIMD2<Int32>(Int32((a.x * k).rounded(.down)) - 1, Int32((a.y * k).rounded(.down)) - 1)
            let w = min(Int(((b.x - a.x) * k).rounded(.up)) + 3, 2048), h = min(Int(((b.y - a.y) * k).rounded(.up)) + 3, 2048)
            ce.setBytes(&from, length: 8, index: 1); ce.dispatchThreads(MTLSize(width: w, height: h, depth: 1), threadsPerThreadgroup: MTLSize(width: 32, height: 16, depth: 1))
        }
        let now = SIMD2(u.track.x, u.track.y), old = SIMD2(u.track.z, u.track.w), half = SIMD2<Float>(repeating: 12), step = now - old
        if carved && abs(step.x) < 12 && abs(step.y) < 12 {
            // Ground that has just come into range starts out smooth.
            if step.x != 0 { let e = step.x > 0 ? old.x + 12 : now.x - 12; carve(SIMD2(e, now.y - 12), SIMD2(e + abs(step.x), now.y + 12)) }
            if step.y != 0 { let e = step.y > 0 ? old.y + 12 : now.y - 12; carve(SIMD2(now.x - 12, e), SIMD2(now.x + 12, e + abs(step.y))) }
            let feet = [u.ski0, u.ski1, u.skiPrev0, u.skiPrev1].enumerated().filter { u.skiDown[$0.offset % 2] >= 0.5 }.map { SIMD2($0.element.x, $0.element.y) }
            if let f = feet.first {
                let lo = feet.reduce(f) { simd_min($0, $1) } - 1.3, hi = feet.reduce(f) { simd_max($0, $1) } + 1.3
                carve(simd_max(lo, now - half), simd_min(hi, now + half))
            }
        } else { carve(now - half, now + half); carved = true }
        ce.endEncoding()

        func grid(_ e: MTLRenderCommandEncoder, _ g: Grid) {
            var n = g.n; e.setVertexBytes(&n, length: 8, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: g.count, indexType: .uint32, indexBuffer: g.idx, indexBufferOffset: 0)
        }
        func mesh(_ e: MTLRenderCommandEncoder, _ i: Int) {
            guard !instances[i].isEmpty else { return }
            e.setVertexBuffer(meshes[i].buf, offset: 0, index: 0); e.setVertexBuffer(ib[i], offset: 0, index: 1)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: meshes[i].n, instanceCount: instances[i].count)
        }
        func forest(_ e: MTLRenderCommandEncoder, _ list: [(MTLBuffer, Int)?], _ models: [(buf: MTLBuffer, n: Int)]) {
            for i in 0..<2 { if let (b, n) = list[i] {
                e.setVertexBuffer(models[i].buf, offset: 0, index: 0); e.setVertexBuffer(b, offset: 0, index: 1)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: models[i].n, instanceCount: n)
            } }
        }
        // Shadows: a tight map for skis and grooves, a wide one for the forest.
        for (tex, near) in [(shNear, true), (shFar, false)] where !skip.contains(near ? "near" : "wide") {
            let p = MTLRenderPassDescriptor(); p.depthAttachment.texture = tex; p.depthAttachment.loadAction = .clear
            p.depthAttachment.clearDepth = 1; p.depthAttachment.storeAction = .store
            let e = cb.makeRenderCommandEncoder(descriptor: p)!
            e.setDepthStencilState(shadowDepth); e.setDepthClipMode(.clamp); e.setDepthBias(1, slopeScale: 1.5, clamp: 0.002)
            var m = near ? u.shadowNear : u.shadowFar
            if near {
                e.setRenderPipelineState(pipes["patchSh"]!); e.setVertexBytes(&u, length: UL, index: 2); e.setVertexTexture(dst, index: 0); grid(e, patch)
            }
            e.setRenderPipelineState(pipes["meshSh"]!); e.setVertexBytes(&m, length: 64, index: 2)
            for i in near ? [3] + Array(6..<meshes.count) : Array(2..<meshes.count) { mesh(e, i) }
            if !near { forest(e, shadeTrees, lightTrees) }
            e.endEncoding()
        }
        // G-buffer.
        let gp = MTLRenderPassDescriptor()
        for (i, n) in ["ga", "gb"].enumerated() { gp.colorAttachments[i].texture = t[n]; gp.colorAttachments[i].loadAction = .clear; gp.colorAttachments[i].storeAction = .store }
        gp.depthAttachment.texture = t["depth"]; gp.depthAttachment.loadAction = .clear; gp.depthAttachment.clearDepth = 0; gp.depthAttachment.storeAction = .store
        let e = cb.makeRenderCommandEncoder(descriptor: gp)!
        e.setDepthStencilState(depthWrite); e.setVertexBytes(&u, length: UL, index: 2); e.setFragmentBytes(&u, length: UL, index: 0)
        e.setVertexTexture(dst, index: 0); e.setVertexTexture(heights, index: 1); e.setFragmentTexture(dst, index: 0)
        e.setRenderPipelineState(pipes["mesh"]!); mesh(e, 3); if !skip.contains("trees") { e.setRenderPipelineState(pipes["trees"]!); forest(e, closeTrees, meshes); forest(e, farTrees, lightTrees); e.setRenderPipelineState(pipes["mesh"]!) }; for i in [2] + Array(4..<meshes.count) { mesh(e, i) }
        for (n, g) in [("patch", patch), ("far", far), ("mount", mount)] where !skip.contains(n) { e.setRenderPipelineState(pipes[n]!); grid(e, g) }
        e.endEncoding()
        // Colours the snow, once for each pixel that shows it.
        let sp = MTLRenderPassDescriptor(); for (i, n) in ["ga", "gb"].enumerated() { sp.colorAttachments[i].texture = t[n]; sp.colorAttachments[i].loadAction = .load; sp.colorAttachments[i].storeAction = .store }
        let se = cb.makeRenderCommandEncoder(descriptor: sp)!
        se.setRenderPipelineState(pipes["snow"]!); se.setVertexBytes(&u, length: UL, index: 2); se.setFragmentBytes(&u, length: UL, index: 0); se.setFragmentTexture(dst, index: 0); se.setFragmentTexture(t["depth"], index: 1); se.setFragmentTexture(noise, index: 2); se.setFragmentTexture(heights, index: 3); se.setFragmentTexture(relief, index: 4)
        if !skip.contains("snow") { se.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }; se.endEncoding()

        func pass(_ name: String, _ out: MTLTexture, _ inputs: [MTLTexture?]) {
            if skip.contains(name) { return }
            let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = out; p.colorAttachments[0].loadAction = .dontCare; p.colorAttachments[0].storeAction = .store
            let e = cb.makeRenderCommandEncoder(descriptor: p)!
            e.setRenderPipelineState(pipes[name]!); e.setVertexBytes(&u, length: UL, index: 2); e.setFragmentBytes(&u, length: UL, index: 0)
            for (i, x) in inputs.enumerated() { e.setFragmentTexture(x, index: i) }
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
        }
        pass("ao", t["ao0"]!, [t["depth"], t["gb"]])
        pass("aoBlur", t["ao1"]!, [t["depth"], t["ao0"]])
        pass("light", t["lit"]!, [t["depth"], t["ga"], t["gb"], t["ao1"], shNear, shFar])
        pass("ssr", t["hdr"]!, [t["depth"], t["ga"], t["gb"], t["lit"], t["ao1"]])

        let pp = MTLRenderPassDescriptor(); pp.colorAttachments[0].texture = t["hdr"]; pp.colorAttachments[0].loadAction = .load; pp.colorAttachments[0].storeAction = .store
        let pe = cb.makeRenderCommandEncoder(descriptor: pp)!
        pe.setVertexBytes(&u, length: UL, index: 2); pe.setFragmentBytes(&u, length: UL, index: 0); pe.setFragmentTexture(t["depth"], index: 0)
        if !w.parts.isEmpty {
            pe.setRenderPipelineState(pipes["spray"]!)
            pe.setVertexBuffer(device.makeBuffer(bytes: w.parts, length: w.parts.count * MemoryLayout<Part>.stride, options: .storageModeShared)!, offset: 0, index: 0)
            pe.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: w.parts.count)
        }
        if u.misc.x > 0.01 { pe.setRenderPipelineState(pipes["fall"]!); pe.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 6000) }
        pe.endEncoding()

        pass("bright", t["br"]!, [t["hdr"]])
        blurA.encode(commandBuffer: cb, sourceTexture: t["br"]!, destinationTexture: t["b1"]!)
        blurB.encode(commandBuffer: cb, sourceTexture: t["br"]!, destinationTexture: t["b2"]!)
        pass("tone", t["ldr"]!, [t["hdr"], t["b1"], t["b2"]])
        pass("fxaa", target, [t["ldr"]])
        prepare?(cb); cb.commit(); if wait { cb.waitUntilCompleted() }
    }

    private func uniforms(_ w: World) -> Uniforms {
        var u = Uniforms(); let m = w.mood, near: Float = 0.08, aspect = Float(size.x) / Float(size.y), tx = w.tanY * aspect
        u.viewProj = perspective(tanX: tx, tanY: w.tanY, near: near) * viewMatrix(eye: w.eye, right: w.right, up: w.up, fwd: w.fwd)
        let patchC = w.focus + F3(0, 0, -2.0)
        u.shadowNear = shadowMatrix(center: patchC, sun: m.sun, extent: 7, depth: 14, size: 2048)
        u.shadowFar = shadowMatrix(center: w.focus + (w.ride == nil ? F3(0, -12, -52) : F3(0, 8, 32)), sun: m.sun, extent: 85, depth: 160, size: 3072)
        u.cam = F4(w.eye, w.time); u.right = F4(w.right, tx); u.up = F4(w.up, w.tanY); u.fwd = F4(w.fwd, near)
        u.sunDir = F4(m.sun, m.night); u.sunCol = F4(m.sunCol, m.exposure); u.zenith = F4(m.zenith, m.cloud); u.horizon = F4(m.horizon, m.aurora)
        u.fog = F4(m.fog, m.fogDensity); u.misc = F4(m.snowfall, m.lamp, Float(Snow.slope), Float(w.motion.speed))
        // Snap the detailed patch to its own grid so the snow does not shimmer.
        let cell = 12 / Float(patch.n.x - 1)
        u.origin = F4(Float(w.origin.x), Float(w.origin.y), (patchC.x / cell).rounded() * cell, (patchC.z / cell).rounded() * cell)
        let now = SIMD2(w.motion.x, w.motion.z), old = prevTrack ?? SIMD2(1e6, 1e6), o = w.origin; prevTrack = now
        u.track = F4(Float(now.x - o.x), Float(now.y - o.y), Float(old.x - o.x), Float(old.y - o.y))
        u.res = F4(Float(size.x), Float(size.y), 1 / Float(size.x), 1 / Float(size.y))
        u.ski0 = w.skiGPU[0]; u.ski1 = w.skiGPU[1]; u.skiDown = w.skiDown
        let sh = F4(Float(prevOrigin.x - o.x), Float(prevOrigin.y - o.y), 0, 0), ps = prevSki ?? w.skiGPU
        u.skiPrev0 = ps[0] + sh; u.skiPrev1 = ps[1] + sh; prevSki = w.skiGPU; prevOrigin = o
        let now0 = Snow.shape, then = Snow.next ?? .open
        func sway(_ t: TrailShape) -> F4 { F4(Float(t.amp1), Float(t.len1), Float(t.amp2), Float(t.len2)) }
        u.ta0 = sway(now0); u.ta1 = sway(then)
        u.tb0 = F4(Float(now0.width), Float(now0.length), Float(now0.phase), Float(Snow.start)); u.tb1 = F4(Float(then.width), Snow.next == nil && !now0.isOpen ? 0 : Float(then.length), Float(then.phase), 0)
        u.form = F4(Float(Snow.jump?.lip ?? 0), Float(Snow.steps), w.sport == nil ? 260 : 560, w.trees)
        u.marks = F4(0, 0, Snow.lanes ? 1 : 0, Float(Snow.rampEvery))
        if let j = Snow.jump {
            u.marks.x = Float(j.kAt); u.marks.y = Float(j.sizeAt); let p = j.pieces.map { F4(Float($0.s), Float($0.drop), Float($0.slope), Float($0.bend)) }
            u.pieces = (p[0], p[1], p[2], p[3], p[4], p[5], p[6], p[7])
        }
        u.hill = F4(Float(Snow.curve), Float(Snow.bump), Float(Snow.patches ? -Snow.mogul : Snow.mogul), Float(Snow.ramp)); u.peak = w.peak; u.second = w.skiColors[1]; u.skiDown.z = w.wasted
        return u
    }
}
