import Foundation

/// A song recognised from sound (the microphone), and where in the song the listened clip began.
public struct HeardSong: Equatable, Sendable {
    /// The catalogue's key for the song (the same for every recording of it that was matched).
    public let key: String
    public let title: String
    public let artist: String
    public let album: String
    public let artworkURL: URL?
    /// Seconds into the song at the first sample of the clip that was recognised. Negative when the song
    /// began partway through the clip (the clip's first seconds were the room, or the song before).
    public let offset: TimeInterval
    /// The recording the offset belongs to, and the offsets in the song's other recordings that matched
    /// (a single and its album version can start a moment apart).
    public let recording: String
    public let offsets: [String: TimeInterval]

    public init(key: String, title: String, artist: String, album: String = "", artworkURL: URL? = nil,
                offset: TimeInterval, recording: String = "", offsets: [String: TimeInterval] = [:]) {
        self.key = key; self.title = title; self.artist = artist; self.album = album
        self.artworkURL = artworkURL; self.offset = offset; self.recording = recording; self.offsets = offsets
    }

    /// Where the clip began in `recording`, if that recording matched too; else in the best match. Staying
    /// with one recording keeps the lyrics from hopping between two versions' timings.
    public func offset(inRecording recording: String) -> TimeInterval { offsets[recording] ?? offset }

    /// The track the rest of the app works with. The id says where it came from ("heard:"); the length
    /// of the song isn't known, so it is 0.
    public var track: SpotifyTrack {
        SpotifyTrack(id: "heard:\(key)", name: title, artist: artist, album: album, duration: 0)
    }

    /// The same song, even if the catalogue answered with another of its recordings.
    public func isSameSong(as other: HeardSong) -> Bool {
        key == other.key
            || (LyricsMatcher.normalize(title) == LyricsMatcher.normalize(other.title)
                && LyricsMatcher.normalize(artist) == LyricsMatcher.normalize(other.artist))
    }
}

/// The song lookup: a fingerprint of a few seconds of sound goes out, the song and the position come back.
/// The fingerprint is made on the Mac (by Apple's ShazamKit); the sound itself is never sent.
public enum SongLookup {
    /// The fingerprint as the lookup wants it. ShazamKit wraps it in a short header (magic, version, the
    /// header's own length); the lookup takes what is inside, which starts with its own magic number.
    public static func fingerprint(fromSignature data: Data) -> Data? {
        let bytes = [UInt8](data)
        func isFingerprint(at start: Int) -> Bool {
            guard start >= 0, bytes.count >= start + 48, Array(bytes[start..<start + 4]) == magic else { return false }
            // The fingerprint's header (48 bytes) carries the length of everything after it.
            return Int(word(bytes, start + 8)) + 48 == bytes.count - start
        }
        if isFingerprint(at: 0) { return data }
        guard bytes.count >= 12 else { return nil }
        let headerLength = Int(word(bytes, 8))
        if headerLength > 0, headerLength <= 64, isFingerprint(at: headerLength) { return Data(bytes[headerLength...]) }
        // An unknown wrapper: the fingerprint is wherever its magic number and length line up.
        for start in 1..<min(bytes.count, 128) where isFingerprint(at: start) { return Data(bytes[start...]) }
        return nil
    }

    private static let magic: [UInt8] = [0x80, 0x25, 0xFE, 0xCA]      // 0xCAFE2580, little-endian

    private static func word(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
    }

    /// The request for a fingerprint of `duration` seconds of sound.
    public static func request(fingerprint: Data, duration: TimeInterval, now: Date = Date(), userAgent: String) -> URLRequest? {
        let tag = UUID().uuidString, device = UUID().uuidString
        guard let url = URL(string: "https://amp.shazam.com/discovery/v5/en/US/android/-/tag/\(tag)/\(device)"
                            + "?sync=true&webv3=true&sampling=true&connected=&shazamapiversion=v3&sharehub=true&video=v3") else { return nil }
        let stamp = Int(now.timeIntervalSince1970 * 1000)
        let body: [String: Any] = [
            "signature": [
                "samplems": Int((duration * 1000).rounded()),
                "timestamp": stamp,
                "uri": "data:audio/vnd.shazam.sig;base64," + fingerprint.base64EncodedString(),
            ],
            "timestamp": stamp,
            "timezone": "UTC",
        ]
        guard let json = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = json
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        return request
    }

    public enum Answer: Equatable, Sendable {
        case song(HeardSong)
        /// A proper answer that names no song (speech, noise, a song the catalogue doesn't have).
        case nothing
    }

    /// Reads the lookup's answer. Nil when it isn't an answer at all (not JSON, not the expected shape).
    public static func parse(_ data: Data) -> Answer? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let matches = root["matches"] as? [[String: Any]] else { return nil }
        guard let track = root["track"] as? [String: Any],
              let title = (track["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
              let best = matches.first(where: { number($0["offset"]) != nil }),
              let offset = number(best["offset"]) else { return .nothing }
        var offsets: [String: TimeInterval] = [:]
        for match in matches.reversed() {
            if let id = identifier(match["id"]), let at = number(match["offset"]) { offsets[id] = at }
        }
        let key = identifier(track["key"]) ?? "\(title)|\(track["subtitle"] as? String ?? "")"
        var album = ""
        for section in track["sections"] as? [[String: Any]] ?? [] {
            for item in section["metadata"] as? [[String: Any]] ?? [] where (item["title"] as? String) == "Album" {
                album = (item["text"] as? String) ?? ""
            }
        }
        let art = ((track["images"] as? [String: Any])?["coverart"] as? String).flatMap(URL.init(string:))
            .flatMap { $0.scheme == "https" ? $0 : nil }
        return .song(HeardSong(key: key, title: title,
                               artist: (track["subtitle"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                               album: album, artworkURL: art, offset: offset,
                               recording: identifier(best["id"]) ?? "", offsets: offsets))
    }

    private static func identifier(_ v: Any?) -> String? {
        if let s = v as? String { return s.isEmpty ? nil : s }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }

    private static func number(_ v: Any?) -> Double? {
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) }
        return nil
    }
}
