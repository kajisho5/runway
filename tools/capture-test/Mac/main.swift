// Mac で、守った動画が画面の取り込みから消えるかを確かめる検証用アプリ（iPhone の A・B・C・E に対応）。
//   swiftc -swift-version 5 -o capture-test-mac Mac/main.swift
//   ./capture-test-mac App/test.mp4 [--no-protect]
// 標準入力から hide / unhide / mini / demini / front / quit を受け取る。
import AppKit
import AVFoundation

let arguments = CommandLine.arguments
let protects = !arguments.contains("--no-protect")
let movie = URL(fileURLWithPath: arguments[1])

func log(_ text: String) {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss.SSS"
    print("\(formatter.string(from: .now)) \(text)")
    fflush(stdout)
}

extension AVSampleBufferDisplayLayer {
    func enqueueNow(_ buffer: CVPixelBuffer) {
        let timing = CMSampleTimingInfo(
            duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
        guard let format = try? CMVideoFormatDescription(imageBuffer: buffer),
              let sample = try? CMSampleBuffer(imageBuffer: buffer, formatDescription: format, sampleTiming: timing),
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true) else { return }
        CFDictionarySetValue(
            unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self),
            Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
            Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        sampleBufferRenderer.enqueue(sample)
    }
}

func opaqueBlack() -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, 64, 36, kCVPixelFormatType_32BGRA,
                        [kCVPixelBufferIOSurfacePropertiesKey: [CFString: Any]() as CFDictionary] as CFDictionary, &buffer)
    guard let buffer else { fatalError("黒いコマを作れない") }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    guard let base = CVPixelBufferGetBaseAddress(buffer) else { fatalError("黒いコマに書き込めない") }
    for y in 0..<36 {
        let row = base.advanced(by: y * CVPixelBufferGetBytesPerRow(buffer)).assumingMemoryBound(to: UInt32.self)
        for x in 0..<64 { row[x] = 0xFF00_0000 }
    }
    return buffer
}

@MainActor
final class ProtectedLayer {
    let name: String
    let rebuilds: Bool
    let gravity: AVLayerVideoGravity
    let install: (AVSampleBufferDisplayLayer) -> Void
    private(set) var layer: AVSampleBufferDisplayLayer
    private var last: CVPixelBuffer?
    private var lastLog = Date.distantPast

    init(name: String, rebuilds: Bool, gravity: AVLayerVideoGravity, frame: CGRect,
         install: @escaping (AVSampleBufferDisplayLayer) -> Void) {
        self.name = name; self.rebuilds = rebuilds; self.gravity = gravity; self.install = install
        layer = Self.make(gravity)
        layer.frame = frame
        install(layer)
    }

    private static func make(_ gravity: AVLayerVideoGravity) -> AVSampleBufferDisplayLayer {
        let layer = AVSampleBufferDisplayLayer()
        layer.videoGravity = gravity
        layer.preventsCapture = protects
        return layer
    }

    func rebuild(_ reason: String) {
        guard rebuilds else { return }
        let old = layer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer = Self.make(gravity)
        layer.frame = old.frame
        if let last { layer.enqueueNow(last) }
        install(layer)
        old.removeFromSuperlayer()
        CATransaction.commit()
        log("\(name) 作り直し（\(reason)）")
    }

    func show(_ buffer: CVPixelBuffer) {
        last = buffer
        let renderer = layer.sampleBufferRenderer
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
            if Date.now.timeIntervalSince(lastLog) > 1 {
                lastLog = .now
                log("\(name) 表示の再開が必要（\(renderer.status == .failed ? "失敗" : "中断")）")
            }
            if rebuilds { rebuild("再開"); return }
            renderer.flush()
        }
        layer.enqueueNow(buffer)
    }
}

@MainActor
final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var loops: [NSObjectProtocol] = []
    private var protected: [ProtectedLayer] = []
    private var timer: Timer?
    /// B と E のコマを取り出すプレーヤー。レイヤーが持ってくれないので、ここで持っておく。
    private var source: AVPlayer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 60, y: 120, width: 860, height: 480),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "写らない動画テスト（Mac）"
        window.delegate = self
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 860, height: 480))
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(red: 0.07, green: 0.08, blue: 0.09, alpha: 1).cgColor
        window.contentView = root
        guard let base = root.layer else { fatalError("レイヤーが無い") }

        // 上段左 A、上段右 B、下段左 C、下段右 E
        let size = CGSize(width: 384, height: 216)
        let places: [String: CGPoint] = ["A": CGPoint(x: 24, y: 252), "B": CGPoint(x: 440, y: 252),
                                         "C": CGPoint(x: 24, y: 12), "E": CGPoint(x: 440, y: 12)]
        for (name, point) in places {
            let label = CATextLayer()
            label.string = name
            label.fontSize = 14
            label.contentsScale = 2
            label.frame = CGRect(x: point.x - 18, y: point.y + size.height - 18, width: 18, height: 18)
            base.addSublayer(label)
        }

        let plain = AVPlayerLayer(player: makePlayer())
        plain.frame = CGRect(origin: places["A"]!, size: size)
        base.addSublayer(plain)

        let masked = AVPlayerLayer(player: makePlayer())
        masked.frame = CGRect(origin: places["C"]!, size: size)
        base.addSublayer(masked)
        let shield = ProtectedLayer(name: "C", rebuilds: false, gravity: .resize,
                                    frame: CGRect(origin: .zero, size: size)) { masked.mask = $0 }
        let black = opaqueBlack()

        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        let player = makePlayer()
        player.currentItem?.add(output)
        source = player
        let direct = ["B", "E"].map { name in
            ProtectedLayer(name: name, rebuilds: name == "E", gravity: .resizeAspect,
                           frame: CGRect(origin: places[name]!, size: size)) { base.addSublayer($0) }
        }
        protected = direct + [shield]
        var count = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { _ in
            MainActor.assumeIsolated {
                let time = output.itemTime(forHostTime: CACurrentMediaTime())
                if output.hasNewPixelBuffer(forItemTime: time),
                   let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) {
                    direct.forEach { $0.show(buffer) }
                }
                if count % 15 == 0 { shield.show(black) }
                count += 1
            }
        }

        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        observe(center, NSApplication.didUnhideNotification, "隠すのをやめた")
        observe(center, NSWindow.didDeminiaturizeNotification, "しまうのをやめた")
        observe(center, NSApplication.didBecomeActiveNotification, "前に出た")
        observe(workspace, NSWorkspace.screensDidWakeNotification, "画面がついた")
        observe(workspace, NSWorkspace.didWakeNotification, "スリープから戻った")
        for (name, text) in [(NSWorkspace.screensDidSleepNotification, "画面が消えた")] {
            loops.append(workspace.addObserver(forName: name, object: nil, queue: .main) { _ in log(text) })
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        log("起動 macOS \(ProcessInfo.processInfo.operatingSystemVersionString) protects=\(protects)")
        readCommands()
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ text: String) {
        loops.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                log(text)
                self?.protected.forEach { $0.rebuild(text) }
            }
        })
    }

    private func makePlayer() -> AVPlayer {
        let player = AVPlayer(url: movie)
        player.isMuted = true
        player.actionAtItemEnd = .none
        loops.append(NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem, queue: .main
        ) { [weak player] _ in player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) })
        player.play()
        return player
    }

    private func readCommands() {
        Thread.detachNewThread {
            while let line = readLine() {
                DispatchQueue.main.async { MainActor.assumeIsolated { self.run(line) } }
            }
        }
    }

    private func run(_ command: String) {
        log("命令 \(command)")
        switch command {
        case "hide": NSApp.hide(nil)
        case "unhide": NSApp.unhide(nil)
        case "mini": window.miniaturize(nil)
        case "demini": window.deminiaturize(nil)
        case "front": NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil)
        case "quit": NSApp.terminate(nil)
        default: log("知らない命令")
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let delegate = Delegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}
