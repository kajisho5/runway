import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.isSceneCaptured) private var isCaptured
    @StateObject private var tone = TonePlayer()
    @State private var only = TestOptions.only
    @State private var hasSound = false
    @State private var stopsWhileCaptured = false
    @State private var screenshotCount = 0
    @State private var showsWarning = false

    #if targetEnvironment(simulator)
    @StateObject private var experiment = Experiment.shared
    private var isStopped: Bool { (isCaptured && stopsWhileCaptured) || experiment.stopped }
    #else
    private var isStopped: Bool { isCaptured && stopsWhileCaptured }
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                Picker("表示する方法", selection: $only) {
                    Text("4つ").tag(DisplayMethod?.none)
                    ForEach(DisplayMethod.allCases) { Text($0.rawValue).tag(DisplayMethod?.some($0)) }
                }
                .pickerStyle(.segmented)
                stage
                status
                switches
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .background(Color(red: 0.07, green: 0.08, blue: 0.09))
        .overlay(alignment: .top) { warning }
        .preferredColorScheme(.dark)
        .tint(Color(red: 0.06, green: 0.56, blue: 0.54))
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.userDidTakeScreenshotNotification)) { _ in
            screenshotCount += 1
        }
        .task(id: screenshotCount) {
            guard screenshotCount > 0 else { return }
            showsWarning = true
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { showsWarning = false }
        }
        .onChange(of: hasSound && !isStopped) { _, isPlaying in
            tone.setPlaying(isPlaying)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("写らない動画テスト")
                .font(.title.bold())
            Text("4つとも動いて見えたら、スクリーンショットと画面収録を試してください。写真アプリで、どれが写ったかを見ます。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var stage: some View {
        if let only {
            tile(only)
        } else {
            Grid(horizontalSpacing: 12, verticalSpacing: 16) {
                GridRow {
                    tile(.plain)
                    tile(.direct)
                }
                GridRow {
                    tile(.mask)
                    tile(.secure)
                }
            }
        }
    }

    private func tile(_ method: DisplayMethod) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                TestVideo(method: method, isPlaying: !isStopped)
                    .id(method)
                if isStopped {
                    Color.black
                    Text("収録中は停止")
                        .font(.footnote)
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(method.rawValue).font(.headline)
                Text(method.title).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(method.rawValue)、\(method.title)")
    }

    private var status: some View {
        VStack(spacing: 0) {
            row("スクリーンショット", screenshotCount == 0 ? "まだ検知していません" : "\(screenshotCount)回検知")
            Divider()
            row("画面収録・ミラーリング", isCaptured ? "検知中" : "検知していません")
        }
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .padding(.vertical, 12)
    }

    private var switches: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("音を出す", isOn: $hasSound)
            if let problem = tone.problem {
                Text(problem).font(.footnote).foregroundStyle(.red)
            }
            Toggle("収録を検知したら、動画と音を止める", isOn: $stopsWhileCaptured)
        }
        .font(.subheadline)
    }

    @ViewBuilder private var warning: some View {
        if showsWarning {
            Text("スクリーンショットを検知しました（\(screenshotCount)回目）")
                .font(.subheadline.bold())
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color(red: 1, green: 0.79, blue: 0.24))
        }
    }
}
