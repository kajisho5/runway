#if targetEnvironment(simulator)
import AVFoundation
import Combine
import Foundation

/// 原因を調べる間だけ使う、CI からの操作の受け口（シミュレーターのみ）。
/// Documents/cmd に書かれた命令を実行し、起きたことを Documents/log.txt に残す。
@MainActor
final class Experiment: ObservableObject {
    static let shared = Experiment()
    static let command = Notification.Name("CaptureTestCommand")

    /// flush のあとの直し方：none（何もしない）／reapply（preventsCapture を付け直す）／recreate（レイヤーを作り直す）
    static let recovery: String = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-recover"), index + 1 < arguments.count else { return "none" }
        return arguments[index + 1]
    }()

    @Published var stopped = false
    private let folder = URL.documentsDirectory
    private var timer: Timer?

    func start() {
        guard timer == nil else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        log("起動 recover=\(Self.recovery)")
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    func log(_ text: String) {
        let line = "\(Date.now.formatted(.iso8601.time(includingFractionalSeconds: true))) \(text)\n"
        let url = folder.appending(path: "log.txt")
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    private func poll() {
        let url = folder.appending(path: "cmd")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        try? FileManager.default.removeItem(at: url)
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        log("命令 \(name)")
        switch name {
        case "stop": stopped = true
        case "resume": stopped = false
        default: NotificationCenter.default.post(name: Self.command, object: name)
        }
    }
}
#endif
