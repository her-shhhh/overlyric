import Foundation
import Testing
@testable import OverlyricCore

@Suite struct SongLookupTests {
    /// A fingerprint as the lookup wants it: its magic number, a checksum, the length of what follows the
    /// 48-byte header, then the header's remaining fields and the payload.
    private func fingerprint(payload: Int) -> Data {
        var bytes: [UInt8] = [0x80, 0x25, 0xFE, 0xCA, 1, 2, 3, 4]
        bytes += [UInt8(payload & 0xFF), UInt8(payload >> 8 & 0xFF), 0, 0]
        bytes += [UInt8](repeating: 0, count: 36)
        bytes += (0..<payload).map { UInt8($0 & 0xFF) }
        return Data(bytes)
    }

    @Test func unwrapsShazamKitsSignature() {
        let inner = fingerprint(payload: 300)
        // ShazamKit's wrapper: magic, version, its own length (12).
        let wrapped = Data([0x80, 0x25, 0x80, 0x25, 2, 0, 0, 0, 12, 0, 0, 0]) + inner
        #expect(SongLookup.fingerprint(fromSignature: wrapped) == inner)
    }

    @Test func aBareFingerprintIsLeftAlone() {
        let inner = fingerprint(payload: 64)
        #expect(SongLookup.fingerprint(fromSignature: inner) == inner)
    }

    @Test func findsTheFingerprintBehindAnUnknownWrapper() {
        let inner = fingerprint(payload: 120)
        let wrapped = Data([UInt8](repeating: 0x11, count: 20)) + inner
        #expect(SongLookup.fingerprint(fromSignature: wrapped) == inner)
    }

    @Test func rejectsWhatIsNotAFingerprint() {
        #expect(SongLookup.fingerprint(fromSignature: Data()) == nil)
        #expect(SongLookup.fingerprint(fromSignature: Data([1, 2, 3])) == nil)
        #expect(SongLookup.fingerprint(fromSignature: Data([UInt8](repeating: 7, count: 400))) == nil)
        // The right magic but a length that doesn't add up (cut short).
        #expect(SongLookup.fingerprint(fromSignature: fingerprint(payload: 300).dropLast(10)) == nil)
    }

    @Test func requestCarriesTheFingerprintAndItsLength() throws {
        let inner = fingerprint(payload: 32)
        let request = try #require(SongLookup.request(fingerprint: inner, duration: 7.96, now: Date(timeIntervalSince1970: 1_700_000_000), userAgent: "Overlyric/test"))
        #expect(request.httpMethod == "POST")
        #expect(request.url?.host == "amp.shazam.com")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Overlyric/test")
        let sent = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: sent) as? [String: Any])
        let signature = try #require(body["signature"] as? [String: Any])
        #expect(signature["samplems"] as? Int == 7960)
        #expect(signature["uri"] as? String == "data:audio/vnd.shazam.sig;base64," + inner.base64EncodedString())
        #expect(body["timestamp"] as? Int == 1_700_000_000_000)
    }

    let found = """
    {"matches":[{"id":"479875515","offset":47.958125,"timeskew":0.00015830994,"frequencyskew":-0.000120818615},
                {"id":"20147885","offset":47.794113281,"timeskew":7.6174736e-05,"frequencyskew":0.0}],
     "timestamp":1797759557446,"timezone":"UTC","tagid":"e6428fdc",
     "track":{"layout":"5","type":"MUSIC","key":"215300","title":"Yellow","subtitle":"Coldplay",
              "images":{"background":"https://example.com/bg.jpg","coverart":"https://example.com/cover.jpg"},
              "sections":[{"type":"SONG","metadata":[{"title":"Album","text":"Parachutes"},{"title":"Released","text":"2000"}]},
                          {"type":"RELATED"}],
              "isrc":"GBAYE0000267"}}
    """

    @Test func readsTheSongAndWhereTheClipBegan() throws {
        guard case .song(let song)? = SongLookup.parse(Data(found.utf8)) else { Issue.record("no song"); return }
        #expect(song.key == "215300")
        #expect(song.title == "Yellow")
        #expect(song.artist == "Coldplay")
        #expect(song.album == "Parachutes")
        #expect(song.artworkURL == URL(string: "https://example.com/cover.jpg"))
        #expect(abs(song.offset - 47.958125) < 1e-9)
        #expect(song.recording == "479875515")
        #expect(abs(song.offset(inRecording: "20147885") - 47.794113281) < 1e-9)
        #expect(song.offset(inRecording: "unknown") == song.offset)
        #expect(song.track.id == "heard:215300")
        #expect(song.track.isHeard && song.track.isSong && !song.track.isFromBrowser)
        #expect(song.track.duration == 0)
    }

    @Test func noSongIsAnAnswerToo() {
        #expect(SongLookup.parse(Data(#"{"matches":[],"tagid":"x","retryms":12000}"#.utf8)) == .nothing)
        // A match with no track to name is no song either.
        #expect(SongLookup.parse(Data(#"{"matches":[{"id":"1","offset":3.0}]}"#.utf8)) == .nothing)
    }

    @Test func anythingElseIsNotAnAnswer() {
        #expect(SongLookup.parse(Data("<html>busy</html>".utf8)) == nil)
        #expect(SongLookup.parse(Data(#"{"error":"nope"}"#.utf8)) == nil)
        #expect(SongLookup.parse(Data()) == nil)
    }

    @Test func numericKeysAndIdsAreRead() {
        let json = #"{"matches":[{"id":77,"offset":"12.5"}],"track":{"key":42,"title":" Song ","subtitle":"Artist"}}"#
        guard case .song(let song)? = SongLookup.parse(Data(json.utf8)) else { Issue.record("no song"); return }
        #expect(song.key == "42" && song.recording == "77" && song.title == "Song" && song.offset == 12.5)
        #expect(song.album.isEmpty && song.artworkURL == nil)
    }

    @Test func aSongThatBeganPartwayThroughTheClipHasANegativeOffset() {
        let json = #"{"matches":[{"id":"1","offset":-5.7},{"id":"2","offset":-5.5}],"track":{"key":"9","title":"Song","subtitle":"Artist"}}"#
        guard case .song(let song)? = SongLookup.parse(Data(json.utf8)) else { Issue.record("no song"); return }
        #expect(song.offset == -5.7)
        #expect(song.offset(inRecording: "2") == -5.5)
    }

    @Test func sameSongAcrossRecordings() {
        let a = HeardSong(key: "1", title: "Yellow", artist: "Coldplay", offset: 1)
        #expect(a.isSameSong(as: HeardSong(key: "1", title: "Yellow (Live)", artist: "Coldplay", offset: 9)))
        #expect(a.isSameSong(as: HeardSong(key: "2", title: "yellow", artist: "COLDPLAY", offset: 9)))
        #expect(!a.isSameSong(as: HeardSong(key: "2", title: "Yellow", artist: "Someone Else", offset: 9)))
        #expect(!a.isSameSong(as: HeardSong(key: "3", title: "Clocks", artist: "Coldplay", offset: 9)))
    }
}

@Suite struct SameArtistTests {
    @Test func oneCreditNamesTheOther() {
        #expect(LyricsMatcher.sameArtist("Coldplay", "coldplay"))
        #expect(LyricsMatcher.sameArtist("Elton John & Dua Lipa", "Dua Lipa"))
        #expect(LyricsMatcher.sameArtist("Beyoncé", "Beyonce feat. JAY-Z"))
        #expect(!LyricsMatcher.sameArtist("Coldplay", "Cold"))            // whole words only
        #expect(!LyricsMatcher.sameArtist("Coldplay", "Kodaline"))
        #expect(!LyricsMatcher.sameArtist("", "Coldplay"))
    }

    @Test func aHeardSongNeedsItsArtistAndTitle() {
        let records = [
            LRCLIBRecord(id: 1, trackName: "Yellow", artistName: "Kodaline", duration: 200, syncedLyrics: "[00:01.00] no"),
            LRCLIBRecord(id: 2, trackName: "Yellow Submarine", artistName: "Coldplay", duration: 200, syncedLyrics: "[00:01.00] no"),
            LRCLIBRecord(id: 3, trackName: "Yellow", artistName: "Coldplay", duration: 267, syncedLyrics: "[00:01.00] yes"),
        ]
        #expect(LyricsMatcher.best(from: records, duration: nil, title: "Yellow", requireTitle: true, artist: "Coldplay")?.id == 3)
        #expect(LyricsMatcher.best(from: Array(records.prefix(2)), duration: nil, title: "Yellow", requireTitle: true, artist: "Coldplay") == nil)
        // Without the artist the first title match would do (how it was, and still is, for other sources).
        #expect(LyricsMatcher.best(from: records, duration: nil, title: "Yellow", requireTitle: true)?.id == 1)
    }
}

@Suite struct ListeningPlanTests {
    @Test func searchingStartsQuickAndSlowsDown() {
        var plan = ListeningPlan()
        #expect(plan.next == .init(delay: 0, window: 5))
        var delays: [TimeInterval] = []
        for _ in 0..<8 { plan.missed(); delays.append(plan.next.delay) }
        #expect(delays == [1, 2, 4, 8, 12, 15, 15, 15])
        #expect(plan.next.window == 10)
        for _ in 0..<40 { plan.missed() }
        #expect(plan.next.delay == 30)
        #expect(!plan.isFollowing)
    }

    @Test func followingChecksEveryTenSeconds() {
        var plan = ListeningPlan()
        plan.missed(); plan.missed()
        plan.matched()
        #expect(plan.isFollowing && plan.misses == 0)
        #expect(plan.next == .init(delay: 10, window: 7))
        plan.matched()
        #expect(plan.next == .init(delay: 10, window: 7))
    }

    @Test func missesAreForgivenFiveInARowEndTheSong() {
        var plan = ListeningPlan()
        plan.matched()
        #expect(plan.missed() == false)
        #expect(plan.isFollowing)
        #expect(plan.next == .init(delay: 2, window: 10))        // a second, longer look, soon
        plan.matched()                                            // it was only a noisy moment
        var looks: [ListeningPlan.Step] = []
        for _ in 0..<4 {
            #expect(plan.missed() == false)
            looks.append(plan.next)
        }
        #expect(looks == [.init(delay: 2, window: 10), .init(delay: 3, window: 5), .init(delay: 3, window: 12), .init(delay: 4, window: 8)])
        #expect(plan.isFollowing)
        #expect(plan.missed() == true)
        #expect(!plan.isFollowing)
        #expect(plan.next == .init(delay: 0, window: 5))          // and the search starts again, quick
    }

    @Test func aQuietMissNeedsOnlyOneMoreToEndTheSong() {
        var plan = ListeningPlan()
        plan.matched()
        #expect(plan.missed(quiet: true) == false)
        #expect(plan.next == .init(delay: 4, window: 8))          // one more look
        #expect(plan.missed() == true)
        #expect(!plan.isFollowing)
        plan.matched()
        #expect(plan.missed(quiet: true) == false)
        plan.matched()                                            // only a quiet verse
        #expect(plan.isFollowing && plan.misses == 0)
        plan.reset()
        // While searching, quiet changes nothing.
        #expect(plan.missed(quiet: true) == false)
    }

    @Test func goingQuietAsksForACheckNow() {
        var plan = ListeningPlan()
        plan.wentQuiet()                                          // not following: nothing to check
        #expect(plan.next == .init(delay: 0, window: 5))
        plan.matched()
        plan.wentQuiet()
        #expect(plan.next == .init(delay: 0, window: 5))
        plan.matched()                                            // the song is just quiet there
        #expect(plan.next == .init(delay: 10, window: 7))
        plan.wentQuiet()
        #expect(plan.missed(quiet: true) == false)
        #expect(plan.missed(quiet: true) == true)
    }

    @Test func aRiseInSoundPutsTheSearchBackToQuick() {
        var plan = ListeningPlan()
        let t0 = Date(timeIntervalSince1970: 1000)
        #expect(plan.soundStarted(at: t0) == false)               // already quick
        for _ in 0..<6 { plan.missed() }
        #expect(plan.next.delay == 15)
        #expect(plan.soundStarted(at: t0) == true)
        #expect(plan.next == .init(delay: 4, window: 5))          // a few seconds of it first
        plan.missed()
        #expect(plan.next == .init(delay: 1, window: 8))
        for _ in 0..<5 { plan.missed() }
        #expect(plan.soundStarted(at: t0.addingTimeInterval(10)) == false)   // not again so soon
        #expect(plan.soundStarted(at: t0.addingTimeInterval(21)) == true)
        plan.matched()
        #expect(plan.soundStarted(at: t0.addingTimeInterval(100)) == false)  // following: not searching
    }

    @Test func failedLookupsBackOffAndKeepTheSong() {
        var plan = ListeningPlan()
        plan.matched()
        var delays: [TimeInterval] = []
        for _ in 0..<7 { plan.failed(); delays.append(plan.next.delay) }
        #expect(delays == [3, 8, 20, 45, 90, 90, 90])
        #expect(plan.isFollowing && plan.failures == 7)
        plan.wentQuiet()                                          // no check can be made anyway
        #expect(plan.next.delay == 90)
        plan.matched()
        #expect(plan.failures == 0 && plan.next == .init(delay: 10, window: 7))
        plan.failed()
        #expect(plan.missed() == false)                           // a miss after a failure is the first miss
        #expect(plan.failures == 0)
    }

    @Test func aSongCaughtAtItsStartIsCheckedAgainSoon() {
        var plan = ListeningPlan()
        plan.matched(atItsStart: true)
        #expect(plan.next == .init(delay: 4, window: 5))
        plan.matched()
        #expect(plan.next == .init(delay: 10, window: 7))
        plan.matched(atItsStart: true)
        #expect(plan.missed() == false)
        #expect(plan.next == .init(delay: 2, window: 10))        // a miss: the usual second look
        plan.matched()
        #expect(plan.next == .init(delay: 10, window: 7))
    }

    @Test func resetStartsOver() {
        var plan = ListeningPlan()
        plan.matched(); plan.missed(); plan.failed()
        plan.reset()
        #expect(plan == ListeningPlan())
    }
}
