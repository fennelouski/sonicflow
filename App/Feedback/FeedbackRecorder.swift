import AppKit
import AVFoundation
import Observation

/// Records what the person says from the Mac's default input, and plays recordings back. The microphone is only
/// open between Record and Stop.
@Observable
final class FeedbackRecorder: NSObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    static let limit: TimeInterval = 10 * 60

    private(set) var isRecording = false
    private(set) var seconds: TimeInterval = 0
    /// How loud it has been, 0 to 1, twelve and a half times a second, newest last. Kept after Stop until the next recording.
    private(set) var levels: [Double] = []
    /// When the newest level came in, so the line can move smoothly between them, and when recording stopped.
    @ObservationIgnored private(set) var lastLevel = Date.distantPast
    private(set) var stopped: Date?
    /// The file playing now.
    private(set) var playing: URL?
    var problem: String?
    /// macOS has been told no, so only System Settings can change it.
    private(set) var isDenied = false

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var finished: ((URL) -> Void)?

    /// Asks for the microphone the first time, then records into `url`. `done` gets the file when it stops.
    @MainActor
    func start(into url: URL, done: @escaping (URL) -> Void) async {
        guard !isRecording else { return }
        stopPlaying()
        problem = nil
        isDenied = !(await AVCaptureDevice.requestAccess(for: .audio))
        guard !isDenied else {
            problem = "Allow the microphone for SonicFlow in System Settings to record."
            return
        }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000]
        do {
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.delegate = self
            r.isMeteringEnabled = true
            guard r.record(forDuration: Self.limit) else {
                problem = "Couldn't start recording. Check the input in System Settings > Sound."
                return
            }
            recorder = r
            finished = done
            seconds = 0; levels = []; stopped = nil; isRecording = true
            startTimer()
        } catch { problem = "Couldn't start recording: \(error.localizedDescription)" }
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in self?.tick() }
    }

    func stop() {
        guard let r = recorder else { return }
        r.stop()
        finish(r.url)
    }

    private func finish(_ url: URL) {
        guard isRecording else { return }
        timer?.invalidate(); timer = nil
        recorder = nil
        stopped = Date()
        isRecording = false
        let done = finished
        finished = nil
        done?(url)
    }

    private func tick() {
        guard let r = recorder else { return }
        r.updateMeters()
        seconds = r.currentTime
        // -50 dB and below reads as silence.
        levels.append(max(0, min(1, (Double(r.averagePower(forChannel: 0)) + 50) / 50)))
        lastLevel = Date()
    }

    /// The recording's shape in `count` bars.
    func shape(_ count: Int) -> [Double] {
        guard !levels.isEmpty else { return Array(repeating: 0.1, count: count) }
        return (0..<count).map { levels[$0 * levels.count / count] }
    }

    func togglePlaying(_ url: URL) {
        if playing == url { stopPlaying(); return }
        stopPlaying()
        guard let p = try? AVAudioPlayer(contentsOf: url) else { problem = "Couldn't play that recording."; return }
        p.delegate = self
        player = p
        playing = url
        p.play()
    }

    func stopPlaying() { player?.stop(); player = nil; playing = nil }

    // The time limit, or an input that went away, ends a recording without Stop.
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let url = recorder.url
        DispatchQueue.main.async { if self.recorder === recorder { self.finish(url) } }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { if self.player === player { self.stopPlaying() } }
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
    }

    static func time(_ s: TimeInterval) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }
}
