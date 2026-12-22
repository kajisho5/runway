import AVFoundation
import SwiftUI
import UIKit

/// 動画の出し方。A が対策なしで、B〜D が画面の取り込みから守る方法。
enum DisplayMethod: String, CaseIterable, Identifiable {
    case plain = "A"
    case direct = "B"
    case mask = "C"
    case secure = "D"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .plain: "対策なし"
        case .direct: "公開機能で直接表示"
        case .mask: "公開機能をマスクに使う"
        case .secure: "パスワード欄方式"
        }
    }
}

enum TestOptions {
    /// シミュレーターは preventsCapture を付けたレイヤーを描かない。画面の並びを CI で確かめるときだけ外す。
    static let protects = !ProcessInfo.processInfo.arguments.contains("-noProtect")

    /// `-only B` のように起動すると、その方法だけを表示する（CI の撮影用）。
    static var only: DisplayMethod? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-only"), index + 1 < arguments.count else { return nil }
        return DisplayMethod(rawValue: arguments[index + 1])
    }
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

// MARK: - B 公開機能（preventsCapture）で直接表示

/// 動画を1コマずつ取り出し、preventsCapture を付けたレイヤーに渡して表示する。
final class DirectVideoView: TestVideoView {
    override class var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    private let loop = LoopingPlayer()
    private let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
    ])
    private var displayLink: CADisplayLink?

    private var displayLayer: AVSampleBufferDisplayLayer {
        guard let layer = layer as? AVSampleBufferDisplayLayer else { fatalError("AVSampleBufferDisplayLayer ではない") }
        return layer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        displayLayer.videoGravity = .resizeAspect
        displayLayer.preventsCapture = TestOptions.protects
        loop.item.add(output)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("使わない") }

    override func setPlaying(_ isPlaying: Bool) { loop.setPlaying(isPlaying) }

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
        displayLayer.show(buffer)
    }
}

// MARK: - C 公開機能をマスクに使う

/// ふつうの動画を、preventsCapture を付けた黒いレイヤーで切り抜く。取り込みで黒いレイヤーが消えると、動画も一緒に消える。
final class MaskedVideoView: TestVideoView {
    private let video = PlainVideoView(frame: .zero)
    private let shield = AVSampleBufferDisplayLayer()
    private let blackFrame = CVPixelBuffer.opaqueBlack(width: 64, height: 36)
    private var timer: Timer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(video)
        shield.videoGravity = .resize
        shield.preventsCapture = TestOptions.protects
        layer.mask = shield
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("使わない") }

    override func setPlaying(_ isPlaying: Bool) { video.setPlaying(isPlaying) }

    override func layoutSubviews() {
        super.layoutSubviews()
        video.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shield.frame = bounds
        CATransaction.commit()
        shield.show(blackFrame)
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
                self.shield.show(self.blackFrame)
            }
        }
    }
}

// MARK: - D パスワード欄方式

/// パスワード入力欄の中身がスクリーンショットに写らない性質を借りる。
/// Apple が用意した使い方ではないので、OS の更新で効かなくなることがある。
final class SecureFieldVideoView: TestVideoView {
    private let video = PlainVideoView(frame: .zero)
    private let field: UITextField
    private let canvas: UIView?

    override init(frame: CGRect) {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 160, height: 40))
        field.isSecureTextEntry = TestOptions.protects
        var canvas = Self.findCanvas(in: field)
        if canvas == nil {
            field.text = " "
            field.layoutIfNeeded()
            canvas = Self.findCanvas(in: field)
        }
        self.field = field
        self.canvas = canvas
        super.init(frame: frame)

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
    func show(_ buffer: CVPixelBuffer) {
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
        let renderer = sampleBufferRenderer
        // 裏に回ったあとなどは、いちど空にしないと次のコマを受け付けない
        if renderer.status == .failed || renderer.requiresFlushToResumeDecoding { renderer.flush() }
        renderer.enqueue(sample)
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
        case .direct: DirectVideoView(frame: .zero)
        case .mask: MaskedVideoView(frame: .zero)
        case .secure: SecureFieldVideoView(frame: .zero)
        }
    }

    func updateUIView(_ view: TestVideoView, context: Context) {
        view.setPlaying(isPlaying)
    }

    static func dismantleUIView(_ view: TestVideoView, coordinator: ()) {
        view.setPlaying(false)
    }
}
