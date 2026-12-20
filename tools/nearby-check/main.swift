import AppKit
import AVFoundation

// Offline check of "Listen for Songs Nearby": plays a sound file into the real NearbyMonitor in real time,
// in place of the microphone (no microphone, no permission, no sound out loud), and checks what it does:
// a quiet room names no song; the song is heard within seconds, at the right position; the lyrics are
// found; the song ending takes it down; it is found again; a player on this Mac holds the microphone off.
// It makes real lookups (the song lookup and lrclib), so it needs the network.

/// A sound file as 16 kHz mono, fed to a ring as if heard right now.
final class FileEar: SoundSource, @unchecked Sendable {
    enum Scene { case room, song }
    private let ring = SoundRing()
    private let song: [Float]
    private let lock = NSLock()
    private var scene = Scene.room
    private var cursor = 0
    private var timer: DispatchSourceTimer?
    private(set) var starts = 0
    /// The room's noise (peak; the song plays at 0.08 of full scale). `NEARBY_NOISE=0.05` is a loud room.
    static let roomNoise = Float(ProcessInfo.processInfo.environment["NEARBY_NOISE"] ?? "") ?? 0.002

    let needsPermission = false
    var lastSoundAt: Date? { ring.lastSoundAt }
    func latest(seconds: TimeInterval) -> SoundClip? { ring.latest(seconds: seconds) }
    func level(seconds: TimeInterval) -> Float? { ring.level(seconds: seconds) }

    init(song: [Float]) { self.song = song }

    /// Seconds of the file played since the scene became `.song`.
    var played: TimeInterval {
        lock.lock(); defer { lock.unlock() }
        return Double(cursor) / SoundClip.sampleRate
    }

    func set(_ scene: Scene) {
        lock.lock(); defer { lock.unlock() }
        self.scene = scene
        cursor = 0
    }

    func start() -> Bool {
        stop()
        starts += 1
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "file-ear"))
        var next = Date()
        let chunk = Int(SoundClip.sampleRate / 10)
        timer.schedule(deadline: .now(), repeating: .milliseconds(20))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            // 100 ms at a time, as many as are due: real time, whatever the timer's jitter.
            while next.addingTimeInterval(0.1) <= Date() {
                var samples = [Float](repeating: 0, count: chunk)
                self.lock.lock()
                for i in 0..<chunk {
                    var s = Float.random(in: -1...1) * FileEar.roomNoise      // the room
                    if self.scene == .song, self.cursor < self.song.count {
                        s += self.song[self.cursor] * 0.08                    // a speaker across it
                        self.cursor += 1
                    }
                    samples[i] = s
                }
                self.lock.unlock()
                samples.withUnsafeBufferPointer { self.ring.append($0, start: next) }
                next = next.addingTimeInterval(0.1)
            }
        }
        timer.resume()
        self.timer = timer
        return true
    }

    func stop() {
        timer?.cancel()
        timer = nil
        ring.clear()
    }
}

func load(_ path: String) throws -> [Float] {
    let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
    let source = file.processingFormat
    let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: SoundClip.sampleRate, channels: 1, interleaved: false)!
    let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: input)
    let converter = AVAudioConverter(from: source, to: target)!
    let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(Double(file.length) * SoundClip.sampleRate / source.sampleRate) + 4096)!
    var given = false
    var error: NSError?
    converter.convert(to: out, error: &error) { _, status in
        if given { status.pointee = .endOfStream; return nil }
        given = true
        status.pointee = .haveData
        return input
    }
    return Array(UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength)))
}

@MainActor
final class Check {
    var failures = 0
    let began = Date()

    func say(_ text: String) { print(String(format: "%6.1fs  %@", Date().timeIntervalSince(began), text)) }

    func expect(_ ok: Bool, _ what: String) {
        say((ok ? "PASS  " : "FAIL  ") + what)
        if !ok { failures += 1 }
    }

    /// Waits until `done` is true, at most `seconds`. True if it became true.
    func wait(_ seconds: TimeInterval, until done: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if done() { return true }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return done()
    }

    func run(path: String, fileStartsAt: TimeInterval?, title: String?) async {
        let samples: [Float]
        do { samples = try load(path) } catch { print("can't read \(path): \(error)"); exit(2) }
        let length = Double(samples.count) / SoundClip.sampleRate
        say("file: \(String(format: "%.1f", length)) s")
        guard length >= 25 else { print("the file must be at least 25 s long"); exit(2) }

        let ear = FileEar(song: samples)
        let monitor = NearbyMonitor(ear: ear)
        var changes = 0
        monitor.onChange = { changes += 1 }

        // 1. A room with no song.
        monitor.setEnabled(true)
        expect(monitor.status == .listening, "switched on: listening")
        _ = await wait(9) { monitor.snapshot.track != nil }
        expect(monitor.snapshot.track == nil, "a quiet room names no song")

        // 2. The song starts.
        ear.set(.song)
        let songStarted = Date()
        let heard = await wait(22) { monitor.snapshot.track != nil }
        let took = Date().timeIntervalSince(songStarted)
        expect(heard, "the song is heard (\(String(format: "%.1f", took)) s after it started)")
        guard heard, let track = monitor.snapshot.track else { finish(); return }
        say("      \(track.name) / \(track.artist) [\(track.id)] album: \(track.album)")
        expect(took < 15, "…within 15 s")
        expect(track.isHeard && track.isSong && monitor.snapshot.isPlaying, "it is a playing, heard song")
        if let title { expect(track.name.lowercased().contains(title.lowercased()), "it is \"\(title)\"") }

        // The position: the lookup's offset plus the time since the clip, against the file's own clock.
        func drift() -> TimeInterval? {
            guard let fileStartsAt else { return nil }
            return monitor.snapshot.position(at: Date()) - (fileStartsAt + ear.played)
        }
        if let d = drift() { expect(abs(d) < 0.3, "position is right (off by \(String(format: "%+.2f", d)) s)") }
        else { say("      position now \(String(format: "%.2f", monitor.snapshot.position(at: Date()))) s; file played \(String(format: "%.2f", ear.played)) s") }

        // 3. Its lyrics.
        let service = LyricsService()
        switch await service.lyrics(for: track) {
        case .success(let lyrics?):
            expect(!lyrics.isEmpty, "synced lyrics found (\(lyrics.lines.count) lines)")
            if let i = lyrics.currentIndex(at: monitor.snapshot.position(at: Date())) { say("      now singing: \(lyrics.lines[i].text)") }
        case .success(nil): expect(false, "synced lyrics found (lrclib has none for this song)")
        case .failure(let error): expect(false, "synced lyrics found (\(error))")
        }
        var art: URL?
        monitor.fetchArtworkURL(for: track) { art = $0 }
        expect(art != nil, "cover art for Match album artwork")

        // 4. Following: the next check keeps the same track and the position.
        let before = changes
        _ = await wait(13) { false }
        expect(monitor.snapshot.track == track, "still following after a check")
        if let d = drift() { expect(abs(d) < 0.3, "position still right (off by \(String(format: "%+.2f", d)) s)") }
        say("      changes while following: \(changes - before)")

        // 5. The song ends (the file runs out, the room is quiet again).
        _ = await wait(max(0, length - ear.played) + 0.2) { false }
        let ended = Date()
        let lost = await wait(40) { monitor.snapshot.track == nil }
        expect(lost, "the lyrics come down when the song stops (\(String(format: "%.1f", Date().timeIntervalSince(ended))) s after)")
        expect(!monitor.snapshot.isPlaying, "…and nothing is playing")

        // 6. It starts again.
        ear.set(.song)
        let again = Date()
        let back = await wait(22) { monitor.snapshot.track != nil }
        expect(back, "heard again (\(String(format: "%.1f", Date().timeIntervalSince(again))) s)")
        if let d = drift() { expect(abs(d) < 0.3, "position right again (off by \(String(format: "%+.2f", d)) s)") }

        // 7. A player on this Mac starts: the microphone closes, the heard song goes. Then it stops.
        let startsBefore = ear.starts
        monitor.setHeld(true)
        expect(monitor.snapshot.track == nil && monitor.status == .held, "held while a player on this Mac plays")
        expect(ear.lastSoundAt == nil, "…with the microphone closed")
        monitor.setHeld(false)
        expect(ear.starts == startsBefore + 1 && monitor.status == .listening, "listening again once it stops")
        let third = await wait(22) { monitor.snapshot.track != nil }
        expect(third, "…and the song is heard again")

        // 8. Lyrics hidden, then the switch off.
        monitor.setActive(false)
        expect(monitor.snapshot.track == nil && ear.lastSoundAt == nil, "Show Lyrics off: the microphone is closed")
        monitor.setActive(true)
        monitor.setEnabled(false)
        expect(monitor.status == .off && monitor.snapshot.track == nil && ear.lastSoundAt == nil, "switched off: closed, nothing showing")
        _ = await wait(3) { false }
        expect(monitor.snapshot.track == nil, "…and it stays off")
        finish()
    }

    func finish() {
        print(failures == 0 ? "\nALL PASS" : "\n\(failures) FAILED")
        exit(failures == 0 ? 0 : 1)
    }
}

/// `--microphone`: opens the real microphone for a few seconds and checks what arrives (that it arrives,
/// without gaps, placed at the right time). Nothing is kept, nothing is looked up. It needs the Microphone
/// permission of whatever runs it (the terminal), and doesn't ask for it.
@MainActor
func checkMicrophone() async {
    let check = Check()
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
        print("this terminal isn't allowed the microphone; nothing checked")
        exit(2)
    }
    let ear = MicrophoneEar()
    check.expect(MicrophoneEar.microphone() != nil, "a microphone to listen with: \(MicrophoneEar.microphone()?.localizedName ?? "none")")
    check.expect(ear.start(), "it opens")
    let arrived = await check.wait(5) { ear.lastSoundAt != nil }
    check.expect(arrived, "sound arrives")
    _ = await check.wait(7) { ear.latest(seconds: 6) != nil }
    if let clip = ear.latest(seconds: 6) {
        let endsAgo = Date().timeIntervalSince(clip.start.addingTimeInterval(6))
        check.expect(clip.samples.count == 96_000, "6 s is 96,000 samples at 16 kHz")
        check.expect(endsAgo > -0.05 && endsAgo < 0.5, "the newest sound is \(String(format: "%.0f", endsAgo * 1000)) ms old")
        check.say("      level \(String(format: "%.5f", clip.level)) (\(String(format: "%.0f", 20 * log10(max(clip.level, 1e-9)))) dBFS)")
        check.expect(clip.level > 0 && clip.level < 1, "it isn't digital silence or clipping")
        check.expect(SongRecogniser.signature(of: clip.samples).flatMap(SongLookup.fingerprint(fromSignature:)) != nil, "it fingerprints")
    } else {
        check.expect(false, "6 s of sound without a gap within 12 s")
    }
    _ = await check.wait(3) { false }
    check.expect(ear.ring.restarts == 1, "no gaps in 10 s (the sound started over \(ear.ring.restarts) time(s))")
    ear.stop()
    _ = await check.wait(1) { ear.lastSoundAt == nil }
    check.expect(ear.lastSoundAt == nil, "closed")
    // Closed and opened again at once, as after sleep or a stall.
    check.expect(ear.start(), "it opens again")
    let again = await check.wait(5) { ear.latest(seconds: 2) != nil }
    check.expect(again, "sound arrives again")
    ear.stop()
    check.expect(ear.lastSoundAt == nil && ear.latest(seconds: 1) == nil, "closed again, nothing kept")
    check.finish()
}

let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    print("usage: nearby-check <sound file> [seconds into the song where the file starts] [title]\n       nearby-check --microphone")
    exit(2)
}
if arguments[1] == "--microphone" {
    Task { @MainActor in await checkMicrophone() }
    RunLoop.main.run()
}
Task { @MainActor in
    await Check().run(path: arguments[1], fileStartsAt: arguments.count > 2 ? Double(arguments[2]) : nil,
                      title: arguments.count > 3 ? arguments[3] : nil)
}
RunLoop.main.run()
