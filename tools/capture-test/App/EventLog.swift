import UIKit

/// 起きたことを画面に出す記録。スクリーンショットに一緒に写るので、あとから順番を追える。
@MainActor
final class EventLog: ObservableObject {
    static let shared = EventLog()

    @Published private(set) var lines: [String] = []
    @Published private(set) var flushes: [String: Int] = [:]
    @Published private(set) var rebuilds: [String: Int] = [:]
    /// 画面の部品とは別に、通知をここで1つだけ受け取る。1回の撮影で iOS が何回出しているかを数えるため。
    @Published private(set) var screenshotTimes: [Date] = []
    private var lastFlushLine: [String: Date] = [:]
    private var observers: [NSObjectProtocol] = []

    private init() {
        lines = ["\(Self.time()) 起動 iOS \(UIDevice.current.systemVersion) \(Self.model)"]
        observe(UIApplication.userDidTakeScreenshotNotification) { log in
            log.screenshotTimes.append(.now)
            log.add("スクリーンショットの通知")
        }
        observe(UIScreen.didConnectNotification) { $0.add("外部の画面がつながった") }
        observe(UIScreen.didDisconnectNotification) { $0.add("外部の画面が外れた") }
    }

    private func observe(_ name: Notification.Name, _ handle: @escaping @MainActor (EventLog) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                handle(self)
            }
        })
    }

    /// 直前の通知との間隔（秒）。
    var screenshotSummary: String {
        guard screenshotTimes.count > 1 else { return "\(screenshotTimes.count)回" }
        let gap = screenshotTimes[screenshotTimes.count - 1].timeIntervalSince(screenshotTimes[screenshotTimes.count - 2])
        return "\(screenshotTimes.count)回（直前との間隔 \(gap.formatted(.number.precision(.fractionLength(4))))秒）"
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
