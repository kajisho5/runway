import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.isSceneCaptured) private var isCaptured
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var log = EventLog.shared
    @State private var isStopped = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(DisplayMethod.allCases) { tile($0) }
                }
                record
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .background(Color(red: 0.07, green: 0.08, blue: 0.09))
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            log.add("スクリーンショットの通知")
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: log.add("画面に出た")
            case .background: log.add("裏に回った")
            default: break
            }
        }
        .onChange(of: isCaptured) { _, captured in
            log.add(captured ? "収録を検知" : "収録が終わった")
        }
        // 収録を検知しても3秒はそのまま流し、写るかどうかを見る。そのあと止める。
        .task(id: isCaptured) {
            guard isCaptured else {
                isStopped = false
                return
            }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled {
                isStopped = true
                log.add("動画を止めた")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("写らない動画テスト 2")
                .font(.title2.bold())
            VStack(alignment: .leading, spacing: 4) {
                Text("1. このままスクリーンショット")
                Text("2. 画面収録を6秒ほどして止め、もう1枚")
                Text("3. 写真アプリで収録を再生し、戻ってもう1枚")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }

    private func tile(_ method: DisplayMethod) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack {
                TestVideo(method: method, isPlaying: !isStopped)
                if isStopped {
                    Color.black
                    Text("収録中は停止")
                        .font(.caption)
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            Text(method.rawValue).font(.headline)
            Text(method.title).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(method.rawValue)、\(method.title)")
    }

    private var record: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("記録").font(.headline)
            Text("再開が必要：\(counts(log.flushes, ["B", "C", "E", "F"]))")
            Text("作り直し：\(counts(log.rebuilds, ["E", "F"]))")
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(log.lines.enumerated()), id: \.offset) { Text($0.element) }
            }
            .foregroundStyle(.secondary)
        }
        .font(.footnote.monospacedDigit())
    }

    private func counts(_ values: [String: Int], _ names: [String]) -> String {
        names.map { "\($0) \(values[$0, default: 0])回" }.joined(separator: "、")
    }
}
