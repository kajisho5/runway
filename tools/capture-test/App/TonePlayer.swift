import AVFoundation
import SwiftUI

/// 画面収録に音が残るかを確かめるための音。
@MainActor
final class TonePlayer: ObservableObject {
    @Published private(set) var problem: String?
    private var player: AVAudioPlayer?

    func setPlaying(_ isPlaying: Bool) {
        guard isPlaying else {
            player?.pause()
            return
        }
        do {
            let player = try self.player ?? makePlayer()
            self.player = player
            problem = player.play() ? nil : "音を再生できませんでした"
        } catch {
            problem = "音を再生できませんでした（\(error.localizedDescription)）"
        }
    }

    private func makePlayer() throws -> AVAudioPlayer {
        guard let url = Bundle.main.url(forResource: "tone", withExtension: "m4a") else {
            fatalError("tone.m4a がアプリに入っていない")
        }
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try AVAudioSession.sharedInstance().setActive(true)
        let player = try AVAudioPlayer(contentsOf: url)
        player.numberOfLoops = -1
        return player
    }
}
