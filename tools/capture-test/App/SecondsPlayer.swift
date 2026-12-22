import AVFoundation

/// 1秒ごとに高さの変わる小さな音を30秒鳴らす。収録された動画の音から、何秒目が録音されたかを読み取るため。
@MainActor
final class SecondsPlayer {
    static let shared = SecondsPlayer()
    private var player: AVAudioPlayer?

    /// 鳴っている間に呼ばれたら何もしない（収録の状態が変わっても鳴らし続ける）。
    func start() {
        if player?.isPlaying == true { return }
        guard let url = Bundle.main.url(forResource: "seconds", withExtension: "m4a") else {
            fatalError("seconds.m4a がアプリに入っていない")
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            self.player = player
            EventLog.shared.add(player.play() ? "音を鳴らし始めた（30秒）" : "音を鳴らせなかった")
        } catch {
            EventLog.shared.add("音を鳴らせなかった（\(error.localizedDescription)）")
        }
    }
}
