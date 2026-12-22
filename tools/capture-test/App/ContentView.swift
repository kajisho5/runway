import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.isSceneCaptured) private var isCaptured
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var log = EventLog.shared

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
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .background(Color(red: 0.07, green: 0.08, blue: 0.09))
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: log.add("画面に出た")
            case .background: log.add("裏に回った")
            default: break
            }
        }
        // 今回は止めずに流し続ける。収録パネルが開いている間の音と映像がどうなるかを見るため。
        .onChange(of: isCaptured, initial: true) { wasCaptured, isCaptured in
            if isCaptured {
                log.add("収録を検知")
                SecondsPlayer.shared.start()
            } else if wasCaptured {
                log.add("収録が終わった、または一時停止")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("写らない動画テスト 3")
                .font(.title2.bold())
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(steps.enumerated()), id: \.offset) { Text("\($0.offset + 1). \($0.element)") }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }

    private var steps: [String] {
        if UIDevice.current.userInterfaceIdiom == .pad {
            [
                "画面収録を始めて、10秒たったら止める",
                "ホーム画面に戻って、もう一度このアプリを開く",
                "スクリーンショットを1枚撮る",
            ]
        } else {
            [
                "画面収録を始める",
                "5秒たったら、画面の一番上の黒いところを押す",
                "大きく開いたまま5秒待ち、下のほうを押して閉じる",
                "5秒たったら収録を止める",
                "画面の下から上へゆっくりなぞり、アプリが並んだ画面でスクリーンショット",
            ]
        }
    }

    private func tile(_ method: DisplayMethod) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            TestVideo(method: method, isPlaying: true)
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
            Text("スクリーンショットの通知：\(log.screenshotSummary)")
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
