import AppKit
import MetalKit
import SkiInput

/// Receives raw fingers and keys. Sits above the 3D view and draws the panels.
final class TrackpadView: NSView {
    unowned var app: App
    init(_ a: App) {
        app = a; super.init(frame: .zero)
        allowedTouchTypes = [.indirect]; wantsRestingTouches = true
        wantsLayer = true; layerContentsRedrawPolicy = .onSetNeedsDisplay
    }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func draw(_ r: NSRect) { app.hud.draw(bounds.size, app.world, app.guided, app.metrics) }

    private func send(_ e: NSEvent) {
        let on = e.touches(matching: .touching, in: self)
        // deviceSize is in points, 72 to the inch.
        if let s = on.first?.deviceSize, s.width > 0 { app.world.tracker.padSize = SIMD2(s.width, s.height) * 25.4 / 72 }
        let pad = app.world.tracker.padSize
        app.touched(on.map { t in
            Finger(id: app.fingerID(t.identity), pos: SIMD2(t.normalizedPosition.x, t.normalizedPosition.y) * pad)
        }, at: e.timestamp)
    }
    override func touchesBegan(with e: NSEvent) { send(e) }
    override func touchesMoved(with e: NSEvent) { send(e) }
    override func touchesEnded(with e: NSEvent) { send(e) }
    override func touchesCancelled(with e: NSEvent) { send(e) }
    // Swallow ordinary gestures so two-finger moves never scroll or zoom anything.
    override func scrollWheel(with e: NSEvent) {}
    override func magnify(with e: NSEvent) {}
    override func rotate(with e: NSEvent) {}
    override func swipe(with e: NSEvent) {}
    override func smartMagnify(with e: NSEvent) {}
    override func mouseDown(with e: NSEvent) {}
    override func rightMouseDown(with e: NSEvent) {}
    override func keyDown(with e: NSEvent) { if !e.isARepeat { app.key(e) } }
}

/// Fills the screen without macOS full screen, which would put the game on a Space that swipes can slide away.
final class GameWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
}

final class App: NSObject, NSApplicationDelegate, MTKViewDelegate, NSWindowDelegate {
    let world = World(), hud = HUD(); var guided = GuidedTest(jumps: App.controlsPassed), metrics = Metrics()
    private var renderer: Renderer!, window: NSWindow!, view: MTKView!, pad: TrackpadView!
    private var scaleCheck = CACurrentMediaTime() + 2, last = CACurrentMediaTime(), locked = false, saved = false
    private var idMap: [NSObject: Int] = [:], nextID = 1
    private var eventTimes: [Double] = [], pending: Double?, latencies: [Double] = [], allLatencies: [Double] = [], rates: [Double] = []
    private var log = "time,finger,x_mm,y_mm\n", logRows = 0

    func applicationDidFinishLaunching(_ n: Notification) {
        let menu = NSMenu(), item = NSMenuItem(), sub = NSMenu(); menu.addItem(item); item.submenu = sub
        sub.addItem(withTitle: "Quit Alpine Glide", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); NSApp.mainMenu = menu
        do { renderer = try Renderer() } catch {
            let a = NSAlert(); a.messageText = "Alpine Glide could not start its graphics"; a.informativeText = "\(error)"; a.runModal(); NSApp.terminate(nil); return
        }
        NSEvent.isMouseCoalescingEnabled = false          // deliver every trackpad sample
        let windowed = CommandLine.arguments.contains("--windowed")
        window = GameWindow(contentRect: windowed ? NSScreen.main!.visibleFrame : NSScreen.main!.frame,
                            styleMask: windowed ? [.titled, .closable, .miniaturizable, .resizable] : [.borderless], backing: .buffered, defer: false)
        window.title = "Alpine Glide"; window.delegate = self; window.isReleasedWhenClosed = false
        view = MTKView(frame: .zero, device: renderer.device); view.colorPixelFormat = .bgra8Unorm; view.preferredFramesPerSecond = NSScreen.main!.maximumFramesPerSecond
        (view.layer as? CAMetalLayer)?.maximumDrawableCount = 3
        pad = TrackpadView(self); window.contentView = NSView()
        for v in [view!, pad!] as [NSView] { v.frame = window.contentView!.bounds; v.autoresizingMask = [.width, .height]; window.contentView!.addSubview(v) }
        view.delegate = self
        window.makeKeyAndOrderFront(nil); window.makeFirstResponder(pad); NSApp.activate(ignoringOtherApps: true)
        if CommandLine.arguments.contains("--autostart") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.start() } }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { setLock(false) }
    func applicationWillResignActive(_ n: Notification) { pause() }

    private func setLock(_ on: Bool) {
        guard on != locked else { return }; locked = on
        shieldGestures(on)
        if on {
            // Touches go to whatever is under the pointer, so park it in the middle and freeze it.
            let f = window.frame, h = NSScreen.screens[0].frame.height
            CGWarpMouseCursorPosition(CGPoint(x: f.midX, y: h - f.midY)); CGAssociateMouseAndMouseCursorPosition(0); NSCursor.hide()
        } else { CGAssociateMouseAndMouseCursorPosition(1); NSCursor.unhide() }
    }
    /// Keeps system swipes (switch screens, Mission Control, Notification Center) from interrupting play.
    /// This belongs to the running app, so macOS undoes it by itself if the game quits or crashes.
    private func shieldGestures(_ on: Bool) {
        NSApp.presentationOptions = on ? [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication] : []
        // Stationary and on every Space: even if a swipe gets through, the game stays put on top.
        window.collectionBehavior = on ? [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle] : [.managed]
        window.level = on ? .screenSaver : .normal
        if on { window.makeKeyAndOrderFront(nil); window.makeFirstResponder(pad) }
    }
    private func start() { guard !hud.running, NSApp.isActive else { return }; hud.running = true; setLock(true) }
    private func pause() { hud.running = false; setLock(false); world.tracker.releaseAll() }

    func fingerID(_ o: NSObjectProtocol & NSCopying) -> Int {
        let k = o as! NSObject; if let i = idMap[k] { return i }
        if idMap.count > 500 { idMap.removeAll() }
        nextID += 1; idMap[k] = nextID; return nextID
    }
    func touched(_ f: [Finger], at time: Double) {
        guard hud.running else { return }
        world.tracker.update(f, at: time); eventTimes.append(time); if pending == nil { pending = time }
        if logRows < 60000 { for x in f { log += String(format: "%.4f,%d,%.3f,%.3f\n", time, x.id, x.pos.x, x.pos.y); logRows += 1 } }
    }
    func key(_ e: NSEvent) {
        if e.keyCode == 53 { pause(); return }
        switch e.charactersIgnoringModifiers?.lowercased() {
        case " ": start()
        case "c": world.firstPerson.toggle()
        case "t": world.nextMood()
        case "h": hud.showPanels.toggle()
        case "n": if hud.running { guided.skip() }
        case "j": guided = GuidedTest(jumps: true); saved = false
        case "r": guided = GuidedTest(); saved = false; allLatencies = []; rates = []; log = "time,finger,x_mm,y_mm\n"; logRows = 0
        default: break
        }
    }

    func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) {}
    func draw(in v: MTKView) {
        let now = CACurrentMediaTime(), dt = min(now - last, 0.05); last = now
        if dt > 0 { metrics.fps += (1 / dt - metrics.fps) * 0.05 }
        metrics.gpu = renderer.gpuMS
        // Trade a little sharpness for a steady frame rate, checked every second.
        if now - scaleCheck > 1 {
            scaleCheck = now
            if CommandLine.arguments.contains("--log") { print(String(format: "%.0f fps, GPU %.1f ms, scale %.2f, drawable %.0fx%.0f, playing %d, active %d, shield %lu, level %d, covers screen %d", metrics.fps, metrics.gpu, renderer.renderScale, view.drawableSize.width, view.drawableSize.height,
                hud.running ? 1 : 0, NSApp.isActive ? 1 : 0, NSApp.currentSystemPresentationOptions.rawValue, window.level.rawValue, window.frame == window.screen?.frame ? 1 : 0)); fflush(stdout) }
            let budget = 1000 / Double(view.preferredFramesPerSecond)
            // Act on missed frames, or on frames long enough to queue up and add touch lag. Lighter GPU load
            // than that is ignored, because the GPU just lowers its clock and the timing misleads.
            if metrics.fps < Double(view.preferredFramesPerSecond) * 0.94 || metrics.gpu > budget * 1.1 { renderer.renderScale = max(0.5, renderer.renderScale - 0.05) }
            else if metrics.gpu < budget * 0.6 { renderer.renderScale = min(0.85, renderer.renderScale + 0.05) }
        }
        eventTimes.removeAll { $0 < now - 1 }
        // Rate while fingers are moving; the trackpad goes quiet when they are still.
        if eventTimes.count > 20, let a = eventTimes.first, let b = eventTimes.last, b - a > 0.3 { metrics.hz = Double(eventTimes.count - 1) / (b - a); rates.append(metrics.hz) }
        let c = world.tracker.advance(to: now)
        world.step(c, dt: Float(dt)); if hud.running { guided.step(world.tracker, dt: dt) }
        if world.motion.landed != nil { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        if guided.done && !saved { saved = true; save() }
        guard v.drawableSize.width > 0, let d = v.currentDrawable else { return }
        if let p = pending {
            pending = nil
            d.addPresentedHandler { [weak self] x in
                let t = x.presentedTime; guard t > 0 else { return }
                DispatchQueue.main.async { self?.record(t - p) }
            }
        }
        renderer.draw(world, to: d.texture, prepare: { $0.present(d) })
        pad.needsDisplay = true
    }
    private func record(_ s: Double) {
        latencies.append(s); if latencies.count > 180 { latencies.removeFirst() }
        if allLatencies.count < 100000 { allLatencies.append(s) }
        let a = latencies.sorted(); metrics.latency = a[a.count / 2]; metrics.p95 = a[min(a.count - 1, a.count * 95 / 100)]
    }

    // The app lives in <project>/build, so results land next to the source.
    static let results = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("TestResults")
    /// Once the control test has been passed, open straight into jump practice.
    static var controlsPassed: Bool {
        struct R: Codable { var passed: Int, total: Int }
        guard let d = try? Data(contentsOf: results.appendingPathComponent("latest.json")), let r = try? JSONDecoder().decode(R.self, from: d) else { return false }
        return r.passed == r.total
    }

    private struct Report: Codable {
        var releases: [Release]
        var date: Date, passed: Int, total: Int, steps: [GuidedTest.Step], jitterMM: Double?
        var touchHz: Double?, latencyMedianMS: Double?, latencyP95MS: Double?, fps: Double, gpuMS: Double, padWidthMM: Double, padHeightMM: Double
    }
    private func save() {
        let l = allLatencies.sorted(), r = rates.sorted(), n = l.count
        let rep = Report(releases: world.tracker.releases, date: Date(), passed: guided.passed, total: guided.steps.count, steps: guided.steps, jitterMM: guided.jitterMM,
                         touchHz: r.isEmpty ? nil : r[r.count / 2], latencyMedianMS: n > 0 ? l[n / 2] * 1000 : nil, latencyP95MS: n > 0 ? l[min(n - 1, n * 95 / 100)] * 1000 : nil,
                         fps: metrics.fps, gpuMS: metrics.gpu, padWidthMM: world.tracker.padSize.x, padHeightMM: world.tracker.padSize.y)
        let dir = App.results
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]; enc.dateEncodingStrategy = .iso8601
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try enc.encode(rep).write(to: dir.appendingPathComponent(guided.isJumps ? "jumps.json" : "latest.json")); try log.write(to: dir.appendingPathComponent(guided.isJumps ? "jump-touches.csv" : "touches.csv"), atomically: true, encoding: .utf8)
        } catch { NSLog("Could not save results: \(error)") }
    }
}
