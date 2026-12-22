import SwiftUI

/// 動画がスクリーンショットと画面収録に写るかを、出し方ごとに見比べるための検証用アプリ。
/// 製品ではないので、結果が分かったら消してよい。
@main
struct CaptureTestApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                #if targetEnvironment(simulator)
                .onAppear { Experiment.shared.start() }
                #endif
        }
    }
}
