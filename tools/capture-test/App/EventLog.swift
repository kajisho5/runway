import UIKit

/// 起きたことを画面に出す記録。スクリーンショットに一緒に写るので、あとから順番を追える。
@MainActor
final class EventLog: ObservableObject {
    static let shared = EventLog()

    @Published private(set) var lines: [String] = []
    @Published private(set) var flushes: [String: Int] = [:]
    @Published private(set) var rebuilds: [String: Int] = [:]
    private var lastFlushLine: [String: Date] = [:]

    private init() {
        lines = ["\(Self.time()) 起動 iOS \(UIDevice.current.systemVersion) \(Self.model)"]
    }

    func add(_ text: String) {
        lines.append("\(Self.time()) \(text)")
        lines = Array(lines.suffix(11))
    }

    /// 毎コマ続けて起きることがあるので、行に出すのは同じ動画につき1秒に1回まで。
    func flushed(_ name: String, detail: String) {
        flushes[name, default: 0] += 1
        if let last = lastFlushLine[name], Date.now.timeIntervalSince(last) < 1 { return }
        lastFlushLine[name] = .now
        add("\(name) 表示の再開が必要（\(detail)）")
    }

    func rebuilt(_ name: String, reason: String) {
        rebuilds[name, default: 0] += 1
        add("\(name) 作り直し（\(reason)）")
    }

    private static func time() -> String {
        Date.now.formatted(.verbatim(
            "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits).\(secondFraction: .fractional(2))",
            timeZone: .current, calendar: .current
        ))
    }

    private static let model: String = {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()
}
