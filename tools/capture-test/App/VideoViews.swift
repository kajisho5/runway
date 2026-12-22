import AVFoundation
import SwiftUI
import UIKit

/// 動画の出し方。A が対策なしで、B〜F が画面の取り込みから守る方法。
///
/// 実機での結果（2026-12-23、iPhone・iOS 27.4。iPad と Mac は未確認）
/// - A：写る。
/// - B・C：はじめは写らない。別のアプリから戻ると表示がいったん失敗し、flush して再開したあとは写る。
/// - D・E・F：スクリーンショットにも画面収録にも写らない。別のアプリから戻ったあとも同じ。
///
/// アプリに使うなら F。D は iOS の更新で、E は作り直しの漏れで効かなくなるおそれがあるので、重ねておく。
/// 音は隠せないので、収録を検知したら止め、見る人が再生を押すまで再開しない。
/// Dynamic Island の収録パネルが開いている間は、収録が一時停止して isSceneCaptured も false に戻る。
enum DisplayMethod: String, CaseIterable, Identifiable {
    case plain = "A"
    case direct = "B"
    case mask = "C"
    case secure = "D"
    case rebuilt = "E"
    case double = "F"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plain: "対策なし"
        case .direct: "公開機能"
        case .mask: "公開機能のマスク"
        case .secure: "パスワード欄方式"
        case .rebuilt: "B＋作り直し"
        case .double: "DとEの二重"
        }
    }
}

enum TestOptions {
    /// シミュレーターは preventsCapture を付けたレイヤーを描かない。画面の並びを CI で確かめるときだけ外す。
    static let protects = !ProcessInfo.processInfo.arguments.contains("-noProtect")
}

/// 同梱の架空の動画をくり返し再生する。
@MainActor
final class LoopingPlayer {
    let player: AVPlayer
    let item: AVPlayerItem
    private var endObserver: NSObjectProtocol?

    init() {
        guard let url = Bundle.main.url(forResource: "test", withExtension: "mp4") else {
            fatalError("test.mp4 がアプリに入っていない")
        }
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .none
        self.item = item
        self.player = player
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak player] _ in
            player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    deinit {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    func setPlaying(_ isPlaying: Bool) {
        if isPlaying { player.play() } else { player.pause() }
    }
}

/// 4つの出し方に共通の土台。
class TestVideoView: UIView {
    func setPlaying(_ isPlaying: Bool) {}
}

// MARK: - A 対策なし

final class PlainVideoView: TestVideoView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private let loop = LoopingPlayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        guard let playerLayer = layer as? AVPlayerLayer else { fatalError("AVPlayerLayer ではない") }
        playerLayer.player = loop.player
        playerLayer.videoGravity = .resizeAspect
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("使わない") }

    override func setPlaying(_ isPlaying: Bool) { loop.setPlaying(isPlaying) }
}

// MARK: - 公開機能を使う方式の共通部品

/// preventsCapture を付けたレイヤーを1枚持ち、コマを渡して表示する。
@MainActor
final class ProtectedLayer {
    let name: String
    /// true なら、守りが外れるおそれのある場面でレイヤーを新しく作り直す。
    private let rebuilds: Bool
    private let gravity: AVLayerVideoGravity
    private let install: (AVSampleBufferDisplayLayer) -> Void
    private(set) var layer: AVSampleBufferDisplayLayer
    private var lastBuffer: CVPixelBuffer?
    private var observer: NSObjectProtocol?

    init(
        name: String, rebuilds: Bool, gravity: AVLayerVideoGravity,
        install: @escaping (AVSampleBufferDisplayLayer) -> Void
    ) {
        self.name = name
        self.rebuilds = rebuilds
        self.gravity = gravity
        self.install = install
        layer = Self.makeLayer(gravity)
        guard rebuilds else { return }
        observer = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild(reason: "戻った") }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    func attach() { install(layer) }

    /// 新しいレイヤーに最後のコマを入れてから差し替える。古いレイヤーは同じタイミングで外す。
    func rebuild(reason: String) {
        guard rebuilds else { return }
        let old = layer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer = Self.makeLayer(gravity)
        layer.frame = old.frame
        if let lastBuffer { layer.enqueueNow(lastBuffer) }
        install(layer)
        old.removeFromSuperlayer()
        CATransaction.commit()
        EventLog.shared.rebuilt(name, reason: reason)
    }

    func show(_ buffer: CVPixelBuffer) {
        lastBuffer = buffer
        let renderer = layer.sampleBufferRenderer
        // 裏に回ったあとなどは、いちど空にしないと次のコマを受け付けない
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding {
            EventLog.shared.flushed(name, detail: renderer.status == .failed ? "失敗" : "中断")
            if rebuilds {
                rebuild(reason: "再開")
                return
            }
            renderer.flush()
        }
        layer.enqueueNow(buffer)
    }

    private static func makeLayer(_ gravity: AVLayerVideoGravity) -> AVSampleBufferDisplayLayer {
        let layer = AVSampleBufferDisplayLayer()
        layer.videoGravity = gravity
        layer.preventsCapture = TestOptions.protects
        return layer
    }
}

// MARK: - B・E 公開機能（preventsCapture）で直接表示

/// 動画を1コマずつ取り出し、preventsCapture を付けたレイヤーに渡して表示する。
/// E は、アプリに戻ったとき・収録の状態が変わったとき・表示の再開が必要なときに、レイヤーを作り直す。
final class DirectVideoView: TestVideoView {
    private let loop = LoopingPlayer()
    private let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
    ])
    private var displayLink: CADisplayLink?
    private var protected: ProtectedLayer?

    init(name: String, rebuilds: Bool) {
        super.init(frame: .zero)
        let protected = ProtectedLayer(name: name, rebuilds: rebuilds, gravity: .resizeAspect) { [weak self] in
            self?.layer.addSublayer($0)
        }
        self.protected = protected
        protected.attach()
        loop.item.add(output)
        registerForTraitChanges([UITraitSceneCaptureState.self]) { (view: DirectVideoView, _: UITraitCollection) in
            view.protected?.rebuild(reason: "収録の変化")
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("使わない") }

    override func setPlaying(_ isPlaying: Bool) { loop.setPlaying(isPlaying) }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        protected?.layer.frame = bounds
        CATransaction.commit()
    }

    /// 画面に出ている間だけ動かす（CADisplayLink は相手を持ち続けるので、外れたら必ず止める）。
    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        guard window != nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(showNextFrame(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func showNextFrame(_ link: CADisplayLink) {
        let time = output.itemTime(forHostTime: link.targetTimestamp)
        guard output.hasNewPixelBuffer(forItemTime: time),
              let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) else { return }
        protected?.show(buffer)
    }
}

// MARK: - C 公開機能をマスクに使う

/// ふつうの動画を、preventsCapture を付けた黒いレイヤーで切り抜く。取り込みで黒いレイヤーが消えると、動画も一緒に消える。
final class MaskedVideoView: TestVideoView {
    private let video = PlainVideoView(frame: .zero)
    private let blackFrame = CVPixelBuffer.opaqueBlack(width: 64, height: 36)
    private var protected: ProtectedLayer?
    private var timer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(video)
        let protected = ProtectedLayer(name: "C", rebuilds: false, gravity: .resize) { [weak self] in
            self?.layer.mask = $0
        }
        self.protected = protected
        protected.attach()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("使わない") }

    override func setPlaying(_ isPlaying: Bool) { video.setPlaying(isPlaying) }

    override func layoutSubviews() {
        super.layoutSubviews()
        video.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        protected?.layer.frame = bounds
        CATransaction.commit()
        protected?.show(blackFrame)
    }

    /// 黒いコマが失われると画面からも動画が消えるので、出ている間は積み直す。
    override func didMoveToWindow() {
        super.didMoveToWindow()
        timer?.invalidate()
        timer = nil
        guard window != nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.protected?.show(self.blackFrame)
            }
        }
    }
}

// MARK: - D・F パスワード欄方式

/// パスワード入力欄の中身がスクリーンショットに写らない性質を借りる。
/// Apple が用意した使い方ではないので、OS の更新で効かなくなることがある。
final class SecureFieldVideoView: TestVideoView {
    private let video: TestVideoView
    private let field: UITextField
    private let canvas: UIView?

    init(video: TestVideoView) {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 160, height: 40))
        field.isSecureTextEntry = TestOptions.protects
        var canvas = Self.findCanvas(in: field)
        if canvas == nil {
            field.text = " "
            field.layoutIfNeeded()
            canvas = Self.findCanvas(in: field)
        }
        self.video = video
        self.field = field
        self.canvas = canvas
        super.init(frame: .zero)

        guard let canvas else {
            let label = UILabel(frame: bounds)
            label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            label.text = "このiOSでは使えません"
            label.textColor = .white
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.backgroundColor = .darkGray
            addSubview(label)
            return
        }
        canvas.removeFromSuperview()
        canvas.subviews.forEach { $0.removeFromSuperview() }
        canvas.isUserInteractionEnabled = false
        addSubview(canvas)
        canvas.addSubview(video)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("使わない") }

    override func setPlaying(_ isPlaying: Bool) { video.setPlaying(isPlaying) }

    override func layoutSubviews() {
        super.layoutSubviews()
        canvas?.frame = bounds
        video.frame = bounds
    }

    private static func findCanvas(in view: UIView) -> UIView? {
        for child in view.subviews {
            if String(describing: type(of: child)).contains("CanvasView") { return child }
            if let found = findCanvas(in: child) { return found }
        }
        return nil
    }
}

// MARK: - 1コマをすぐに表示する

extension AVSampleBufferDisplayLayer {
    func enqueueNow(_ buffer: CVPixelBuffer) {
        let timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        guard let format = try? CMVideoFormatDescription(imageBuffer: buffer),
              let sample = try? CMSampleBuffer(imageBuffer: buffer, formatDescription: format, sampleTiming: timing)
        else { return }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let first = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                first,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }
        sampleBufferRenderer.enqueue(sample)
    }
}

extension CVPixelBuffer {
    static func opaqueBlack(width: Int, height: Int) -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [CFString: Any]() as CFDictionary]
        let result = CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        guard result == kCVReturnSuccess, let buffer else { fatalError("黒いコマを作れない（\(result)）") }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { fatalError("黒いコマに書き込めない") }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<height {
            let row = base.advanced(by: y * bytesPerRow).assumingMemoryBound(to: UInt32.self)
            for x in 0..<width { row[x] = 0xFF00_0000 }  // BGRA の並びで、黒・不透明
        }
        return buffer
    }
}

// MARK: - SwiftUI から使う

struct TestVideo: UIViewRepresentable {
    let method: DisplayMethod
    let isPlaying: Bool

    func makeUIView(context: Context) -> TestVideoView {
        switch method {
        case .plain: PlainVideoView(frame: .zero)
        case .direct: DirectVideoView(name: "B", rebuilds: false)
        case .mask: MaskedVideoView(frame: .zero)
        case .secure: SecureFieldVideoView(video: PlainVideoView(frame: .zero))
        case .rebuilt: DirectVideoView(name: "E", rebuilds: true)
        case .double: SecureFieldVideoView(video: DirectVideoView(name: "F", rebuilds: true))
        }
    }

    func updateUIView(_ view: TestVideoView, context: Context) {
        view.setPlaying(isPlaying)
    }

    static func dismantleUIView(_ view: TestVideoView, coordinator: ()) {
        view.setPlaying(false)
    }
}
