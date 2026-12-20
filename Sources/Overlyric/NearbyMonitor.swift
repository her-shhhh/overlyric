import AppKit
import AVFoundation
import ShazamKit
import OverlyricCore

/// "Listen for Songs Nearby": a song playing anywhere the Mac can hear it (a speaker, a TV, a phone, a
/// café) gets its lyrics, with no player on this Mac involved. The microphone's last few seconds are
/// fingerprinted on the Mac (Apple's ShazamKit) and the fingerprint is looked up; the answer names the song
/// and where in it the clip began, so the position is that offset plus the time since. The sound itself
/// never leaves the Mac, and nothing is recorded to disk.
/// Off until switched on: it needs the microphone, and macOS shows its orange dot while it listens.
/// `ListeningPlan` paces it: quick while a song may have just started, slow in a room that has none, a check
/// every ten seconds or so while following one (to stay in time, catch the next song, notice the end).
@MainActor
final class NearbyMonitor {
    enum Status: Equatable {
        case off
        /// macOS hasn't been asked yet, or the answer was no.
        case needsMicrophone
        /// No microphone that can listen without changing how the Mac sounds (see `MicrophoneEar.microphone`).
        case noMicrophone
        /// A player on this Mac is playing: its own lyrics are more exact, so the microphone is off.
        case held
        case listening
        /// The lookup can't be reached right now; it keeps trying.
        case unreachable
    }

    private(set) var snapshot = PlaybackSnapshot.empty
    var onChange: (() -> Void)?

    private let ear: SoundSource
    private let recogniser = SongRecogniser()
    private var enabled = false
    private var active = true
    private var held = false
    private var running = false
    private var askingPermission = false
    private var microphoneMissing = false
    private var generation = 0
    private var plan = ListeningPlan()
    private var song: HeardSong?
    /// How loud the followed song was when last recognised, and how loud the last unrecognised sound was.
    private var songLevel: Float = 0
    private var unrecognisedLevel: Float?
    private var lastRestart = Date.distantPast
    private var wakeObserver: NSObjectProtocol?

    init(ear: SoundSource = MicrophoneEar()) {
        self.ear = ear
    }

    var isEnabled: Bool { enabled }

    var status: Status {
        guard enabled else { return .off }
        if ear.needsPermission, AVCaptureDevice.authorizationStatus(for: .audio) != .authorized { return .needsMicrophone }
        if microphoneMissing { return .noMicrophone }
        if held { return .held }
        return plan.failures >= 3 ? .unreachable : .listening
    }

    /// The user's switch.
    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        Log.nearby.notice("listen for songs nearby: \(on ? "on" : "off", privacy: .public)")
        update()
    }

    /// Lyrics hidden (Show Lyrics off): nothing to listen for.
    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        update()
    }

    /// A player on this Mac started or stopped playing. While one plays the microphone is off.
    func setHeld(_ value: Bool) {
        guard value != held else { return }
        held = value
        update()
    }

    func stop() {
        enabled = false
        update()
    }

    /// The menu is opening: if the microphone was allowed (or plugged in) meanwhile, start listening.
    func retry() { update() }

    func fetchArtworkURL(for track: SpotifyTrack, completion: @escaping (URL?) -> Void) {
        completion(track.id == snapshot.track?.id ? song?.artworkURL : nil)
    }

    /// The Microphone list in System Settings (after a "no", macOS doesn't ask again by itself).
    static func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Starting and stopping

    private func update() {
        let wanted = enabled && active && !held
        if wanted, !running { begin() } else if !wanted, running { end() }
        if !enabled { microphoneMissing = false }
    }

    private func begin() {
        if ear.needsPermission {
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized:
                break
            case .notDetermined:
                guard !askingPermission else { return }
                askingPermission = true
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            self.askingPermission = false
                            Log.nearby.notice("microphone: \(granted ? "allowed" : "not allowed", privacy: .public)")
                            self.update()
                            self.onChange?()
                        }
                    }
                }
                return
            default:
                return                       // said no: the menu's status line leads to System Settings
            }
        }
        guard ear.start() else {
            if !microphoneMissing { Log.nearby.error("no microphone to listen with") }
            microphoneMissing = true
            return
        }
        microphoneMissing = false
        running = true
        generation += 1
        plan.reset()
        song = nil
        unrecognisedLevel = nil
        lastRestart = Date()
        if wakeObserver == nil {
            wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.restartEar(reason: "the Mac woke up") }
            }
        }
        Log.nearby.notice("listening")
        let generation = generation
        Task { @MainActor [weak self] in await self?.listen(generation) }
    }

    private func end() {
        running = false
        generation += 1
        ear.stop()
        song = nil
        Log.nearby.notice("not listening (\(self.held ? "a player on this Mac is playing" : self.enabled ? "lyrics are hidden" : "switched off", privacy: .public))")
        apply(track: nil, playing: false, position: 0, at: Date())
    }

    /// The microphone stopped delivering (sleep, a device change): open it again.
    private func restartEar(reason: String) {
        guard running, Date().timeIntervalSince(lastRestart) > 10 else { return }
        lastRestart = Date()
        Log.nearby.notice("reopening the microphone (\(reason, privacy: .public))")
        ear.stop()
        if !ear.start() {
            microphoneMissing = true
            end()
            onChange?()
        }
    }

    // MARK: Listening

    private func listen(_ generation: Int) async {
        var quietSince: Date?
        while generation == self.generation {
            let step = plan.next
            let until = Date().addingTimeInterval(step.delay)
            var planChanged = false
            while Date() < until {
                await Self.sleep(min(1, max(0.05, until.timeIntervalSinceNow)))
                guard generation == self.generation else { return }
                if watchLevel(&quietSince) { planChanged = true; break }
            }
            if planChanged { continue }

            guard let clip = ear.latest(seconds: step.window) else {
                if let last = ear.lastSoundAt, Date().timeIntervalSince(last) > 6 { restartEar(reason: "it went silent") }
                else if ear.lastSoundAt == nil, Date().timeIntervalSince(lastRestart) > 6 { restartEar(reason: "it never started") }
                await Self.sleep(0.5)
                continue
            }
            quietSince = nil
            if clip.level < ListeningPlan.silenceLevel {            // muted, or the lid is closed: no lookup
                unrecognisedLevel = clip.level
                if plan.missed(quiet: true) { lose() }
                continue
            }
            let answer = await recogniser.identify(clip.samples)
            guard generation == self.generation else { return }
            switch answer {
            case .song(let heard)?:
                // A new song caught within its first second: the clip began before the song did.
                plan.matched(atItsStart: song?.isSameSong(as: heard) != true && heard.offset < 1)
                songLevel = clip.level
                unrecognisedLevel = nil
                hear(heard, clipStart: clip.start)
            case .nothing?:
                unrecognisedLevel = clip.level
                if plan.missed(quiet: song != nil && clip.level < songLevel * ListeningPlan.quietRatio) { lose() }
            case nil:
                let wasReachable = plan.failures < 3
                plan.failed()
                if wasReachable, plan.failures >= 3 { onChange?() }      // the menu says so
            }
        }
    }

    /// Between tries: has the room gone quiet under a followed song, or has sound started in a room that
    /// had none? True when the plan changed because of it (the next step is taken at once).
    private func watchLevel(_ quietSince: inout Date?) -> Bool {
        let now = Date()
        if plan.isFollowing {
            guard let level = ear.level(seconds: 2), level < songLevel * ListeningPlan.quietRatio else {
                quietSince = nil
                return false
            }
            guard let since = quietSince else { quietSince = now; return false }
            guard now.timeIntervalSince(since) >= 3 else { return false }     // 2 s measured + 3 s more
            quietSince = nil
            plan.wentQuiet()
            return true
        }
        guard let base = unrecognisedLevel, let level = ear.level(seconds: 1.5),
              level > max(base * ListeningPlan.soundStartRatio, ListeningPlan.silenceLevel * 4) else { return false }
        return plan.soundStarted(at: now)
    }

    private func hear(_ heard: HeardSong, clipStart: Date) {
        let now = Date()
        if let current = song, current.isSameSong(as: heard), let track = snapshot.track {
            // Still the same song: only the position can have moved (a seek, a slightly off first reading).
            let position = heard.offset(inRecording: current.recording) + now.timeIntervalSince(clipStart)
            apply(track: track, playing: true, position: position, at: now)
        } else {
            song = heard
            Log.nearby.notice("heard: \(heard.title, privacy: .public) / \(heard.artist, privacy: .public)")
            apply(track: heard.track, playing: true, position: heard.offset + now.timeIntervalSince(clipStart), at: now)
        }
    }

    /// The song is over, or was turned off: the lyrics come down.
    private func lose() {
        guard song != nil else { return }
        song = nil
        Log.nearby.notice("the song is no longer heard")
        apply(track: nil, playing: false, position: 0, at: Date())
    }

    private func apply(track: SpotifyTrack?, playing: Bool, position: TimeInterval, at sampledAt: Date) {
        var s = snapshot
        let trackChanged = s.track != track
        let playChanged = s.isPlaying != playing
        let drift = abs(s.position(at: sampledAt) - position)
        // A reading that agrees with our clock is noise; keep the smooth clock.
        if !trackChanged, !playChanged, drift < 0.35 { return }
        s.track = track
        s.isPlaying = playing
        s.position = max(0, position)
        s.timestamp = sampledAt
        snapshot = s
        if !trackChanged, !playChanged {
            Log.nearby.notice("resync: Δ=\(String(format: "%.2f", drift), privacy: .public)s → @\(String(format: "%.2f", position), privacy: .public)")
        } else if track != nil {
            Log.nearby.notice("following @\(String(format: "%.2f", position), privacy: .public)")
        }
        onChange?()
    }

    private static func sleep(_ seconds: TimeInterval) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
    }
}

// MARK: - Recognising

/// A few seconds of sound → the song. The fingerprint is made here, on the Mac; only it is sent.
struct SongRecogniser: Sendable {
    private let session: URLSession
    private let userAgent: String

    init() {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 8
        c.timeoutIntervalForResource = 12
        c.waitsForConnectivity = false
        session = URLSession(configuration: c)
        userAgent = "Overlyric/\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1") (macOS)"
    }

    /// Nil when the lookup couldn't be made or answered with something unreadable.
    func identify(_ samples: [Float]) async -> SongLookup.Answer? {
        let duration = Double(samples.count) / SoundClip.sampleRate
        let signature = await Task.detached(priority: .utility) { Self.signature(of: samples) }.value
        guard let signature, let fingerprint = SongLookup.fingerprint(fromSignature: signature),
              let request = SongLookup.request(fingerprint: fingerprint, duration: duration, userAgent: userAgent) else {
            Log.nearby.error("couldn't fingerprint the sound")
            return nil
        }
        do {
            let started = Date()
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            let answer = status == 200 ? SongLookup.parse(data) : nil
            let said: String
            switch answer {
            case .song(let s)?: said = "\(s.title) / \(s.artist) @\(String(format: "%.1f", s.offset))"
            case .nothing?: said = "no song"
            case nil: said = "unreadable"
            }
            Log.nearby.notice("lookup of \(String(format: "%.0f", duration), privacy: .public)s → \(status, privacy: .public) \(said, privacy: .public) in \(Int(Date().timeIntervalSince(started) * 1000), privacy: .public)ms")
            return answer
        } catch {
            Log.nearby.error("lookup failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// ShazamKit's signature of 16 kHz mono sound (made on the Mac, no network, no entitlement).
    static func signature(of samples: [Float]) -> Data? {
        guard !samples.isEmpty,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: SoundClip.sampleRate, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        let generator = SHSignatureGenerator()
        do { try generator.append(buffer, at: nil) } catch { return nil }
        return generator.signature().dataRepresentation
    }
}

// MARK: - Sound

/// The most recent seconds of sound, as 16 kHz mono.
struct SoundClip {
    static let sampleRate: Double = 16_000
    let samples: [Float]
    /// When the first sample was heard.
    let start: Date
    /// Root mean square, 0…1.
    let level: Float
}

/// Where the sound comes from: the microphone in the app, a file in the checks.
protocol SoundSource: AnyObject {
    /// Whether macOS's Microphone permission stands in front of it.
    var needsPermission: Bool { get }
    /// False if there is nothing to listen with.
    func start() -> Bool
    func stop()
    /// The last `seconds` of sound; nil until that much has been heard without a gap.
    func latest(seconds: TimeInterval) -> SoundClip?
    /// The level of the last `seconds`; nil until that much has been heard.
    func level(seconds: TimeInterval) -> Float?
    /// When sound last arrived (nil: none since `start`).
    var lastSoundAt: Date? { get }
}

/// The last twelve seconds of sound, safe to fill from one thread and read from another.
final class SoundRing: @unchecked Sendable {
    static let keepSeconds: Double = 12
    private let lock = NSLock()
    private var samples: [Float] = []
    private var end = Date.distantPast
    private var lastAt: Date?
    /// Times the sound started over (the first sound, and every gap since).
    private(set) var restarts = 0

    /// Adds sound whose first sample was heard at `start`. A gap (or a jump back) starts over: a
    /// fingerprint of sound with a hole in it would give the wrong position.
    func append(_ new: UnsafeBufferPointer<Float>, start: Date) {
        guard !new.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        if abs(start.timeIntervalSince(end)) > 0.3 {
            samples.removeAll(keepingCapacity: true)
            restarts += 1
        }
        samples.append(contentsOf: new)
        let keep = Int(Self.keepSeconds * SoundClip.sampleRate)
        if samples.count > keep { samples.removeFirst(samples.count - keep) }
        end = start.addingTimeInterval(Double(new.count) / SoundClip.sampleRate)
        lastAt = Date()
    }

    func clear() {
        lock.lock(); defer { lock.unlock() }
        samples.removeAll(keepingCapacity: true)
        end = .distantPast
        lastAt = nil
    }

    var lastSoundAt: Date? {
        lock.lock(); defer { lock.unlock() }
        return lastAt
    }

    func latest(seconds: TimeInterval) -> SoundClip? {
        lock.lock(); defer { lock.unlock() }
        let count = Int(seconds * SoundClip.sampleRate)
        guard count > 0, samples.count >= count else { return nil }
        let tail = Array(samples[(samples.count - count)...])
        return SoundClip(samples: tail, start: end.addingTimeInterval(-Double(count) / SoundClip.sampleRate), level: Self.level(of: tail))
    }

    func level(seconds: TimeInterval) -> Float? {
        lock.lock(); defer { lock.unlock() }
        let count = Int(seconds * SoundClip.sampleRate)
        guard count > 0, samples.count >= count else { return nil }
        return samples[(samples.count - count)...].withUnsafeBufferPointer { Self.level(of: $0) }
    }

    private static func level(of samples: [Float]) -> Float {
        samples.withUnsafeBufferPointer { level(of: $0) }
    }

    private static func level(of samples: UnsafeBufferPointer<Float>) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for s in samples { sum += s * s }
        return (sum / Float(samples.count)).squareRoot()
    }
}

/// The Mac's microphone, resampled to 16 kHz mono into a `SoundRing`. Nothing is written anywhere.
final class MicrophoneEar: NSObject, SoundSource, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    let ring = SoundRing()
    private let queue = DispatchQueue(label: "overlyric.ear", qos: .utility)
    private var session: AVCaptureSession?
    /// The output whose sound is wanted (nil: closed). A buffer already on its way when the microphone
    /// closes, or from the session before a reopen, must not land in the ring.
    private let gate = NSLock()
    private var listeningTo: AVCaptureOutput?
    // Touched on `queue` only.
    private var converter: AVAudioConverter?
    private var converterSource: AVAudioFormat?
    private let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: SoundClip.sampleRate, channels: 1, interleaved: false)!

    let needsPermission = true
    var lastSoundAt: Date? { ring.lastSoundAt }
    func latest(seconds: TimeInterval) -> SoundClip? { ring.latest(seconds: seconds) }
    func level(seconds: TimeInterval) -> Float? { ring.level(seconds: seconds) }

    /// The microphone to listen with: the Mac's own. Opening a Bluetooth headset's microphone would drop
    /// its sound to call quality, and an iPhone's would wake the phone, so those are never used; a Mac with
    /// no microphone of its own (a mini, a Studio) uses a wired one if that is its input.
    static func microphone() -> AVCaptureDevice? {
        let found = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
        if let builtIn = found.first(where: { $0.transportType == Transport.builtIn }) { return builtIn }
        guard let fallback = AVCaptureDevice.default(for: .audio), Transport.wired.contains(fallback.transportType) else { return nil }
        return fallback
    }

    /// Core Audio's transport types (four-character codes).
    private enum Transport {
        static let builtIn = code("bltn")
        static let wired: Set<Int32> = [code("bltn"), code("usb "), code("thun"), code("1394"), code("pci "), code("hdmi"), code("dprt")]
        static func code(_ s: String) -> Int32 {
            Int32(bitPattern: s.utf8.reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
        }
    }

    func start() -> Bool {
        stop()
        guard let device = Self.microphone(), let input = try? AVCaptureDeviceInput(device: device) else { return false }
        let session = AVCaptureSession()
        let output = AVCaptureAudioDataOutput()
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        self.session = session
        gate.lock()
        listeningTo = output
        gate.unlock()
        Log.nearby.notice("microphone: \(device.localizedName, privacy: .public)")
        queue.async {                                         // it blocks while the device opens
            self.converter = nil                              // a fresh session, a fresh resampler
            self.converterSource = nil
            session.startRunning()
        }
        return true
    }

    func stop() {
        gate.lock()
        listeningTo = nil
        ring.clear()
        gate.unlock()
        guard let session else { return }
        self.session = nil
        queue.async { session.stopRunning() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }
        let source = AVAudioFormat(cmAudioFormatDescription: description)
        let frames = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        guard frames > 0, source.sampleRate > 0, source.channelCount > 0,
              let heard = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: frames) else { return }
        heard.frameLength = frames
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sampleBuffer, at: 0, frameCount: Int32(frames),
                                                           into: heard.mutableAudioBufferList) == noErr else { return }
        let now = Date()
        let duration = Double(frames) / source.sampleRate
        // When the first sample was heard: the buffer's own timestamp (on the microphone's clock, brought
        // over to the Mac's), if it makes sense; else it has only just arrived.
        let host = CMClockGetHostTimeClock()
        let stamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let heardAt = connection.inputPorts.first?.clock.map { CMSyncConvertTime(stamp, from: $0, to: host) } ?? stamp
        let age = CMTimeGetSeconds(CMTimeSubtract(CMClockGetTime(host), heardAt))
        let start = age.isFinite && age > 0 && age < 2 ? now.addingTimeInterval(-age) : now.addingTimeInterval(-duration)

        if converterSource != source {
            converter = AVAudioConverter(from: source, to: target)
            if source.channelCount > 2 { converter?.channelMap = [0] }      // a microphone array: its first capsule
            converterSource = source
        }
        guard let converter,
              let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(duration * SoundClip.sampleRate) + 64) else { return }
        var given = false
        var error: NSError?
        let status = converter.convert(to: out, error: &error) { _, inputStatus in
            if given { inputStatus.pointee = .noDataNow; return nil }
            given = true
            inputStatus.pointee = .haveData
            return heard
        }
        guard status != .error, out.frameLength > 0, let channel = out.floatChannelData?[0] else { return }
        gate.lock(); defer { gate.unlock() }
        guard output === listeningTo else { return }
        ring.append(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)), start: start)
    }
}
