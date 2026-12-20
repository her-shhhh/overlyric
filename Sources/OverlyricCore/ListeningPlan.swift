import Foundation

/// When to listen next, and to how much sound: the pacing of "Listen for Songs Nearby".
///
/// Looking for a song: a quick first try, then slower and slower while nothing is recognised (a room
/// with people talking shouldn't cost a lookup every few seconds); a sudden rise in sound puts it back
/// to quick. Following a song: a check every ten seconds or so, to stay in time, notice the next song
/// and notice the music stopping (five checks in a row that hear no song, or two once the room went quiet).
/// Five, because in a real room (talk, distance, echo) a song that is plainly playing is often not
/// recognised two or three times running, and lyrics that drop out and come back are worse than lyrics
/// that linger a little after the music.
public struct ListeningPlan: Equatable, Sendable {
    public struct Step: Equatable, Sendable {
        /// Seconds to wait before the try.
        public let delay: TimeInterval
        /// Seconds of the most recent sound to fingerprint.
        public let window: TimeInterval

        public init(delay: TimeInterval, window: TimeInterval) {
            self.delay = delay; self.window = window
        }
    }

    public private(set) var isFollowing = false
    /// Tries in a row that found no song.
    public private(set) var misses = 0
    /// Lookups in a row that couldn't be made (no network, the service refusing).
    public private(set) var failures = 0
    private var lastSoundStart: Date?
    private var soonAfterSound = false
    private var checkNow = false
    private var checkSoon = false

    public init() {}

    /// A rise in sound resets the search to quick at most this often.
    public static let soundStartSpacing: TimeInterval = 20
    /// How much louder than the last unrecognised sound counts as "something started".
    public static let soundStartRatio: Float = 2.5
    /// How far below the song's level counts as "the room went quiet".
    public static let quietRatio: Float = 0.25
    /// Below this the microphone hears nothing at all (muted, lid closed): no lookup is made.
    public static let silenceLevel: Float = 0.0004

    private static let searchDelays: [TimeInterval] = [0, 1, 2, 4, 8, 12]
    /// Checks in a row without a song that end a followed song.
    public static let followMisses = 5
    /// After a miss while following: soon again, each time over a different stretch of sound.
    private static let secondLooks = [Step(delay: 2, window: 10), Step(delay: 3, window: 5), Step(delay: 3, window: 12), Step(delay: 4, window: 8)]
    private static let failureDelays: [TimeInterval] = [3, 8, 20, 45, 90]

    public var next: Step {
        if failures > 0 {
            return Step(delay: Self.failureDelays[min(failures - 1, Self.failureDelays.count - 1)], window: isFollowing ? 7 : 8)
        }
        if isFollowing {
            if checkNow { return Step(delay: 0, window: 5) }
            if checkSoon, misses == 0 { return Step(delay: 4, window: 5) }
            return misses == 0 ? Step(delay: 10, window: 7) : Self.secondLooks[min(misses, Self.secondLooks.count) - 1]
        }
        if soonAfterSound { return Step(delay: 4, window: 5) }
        let delay = misses < Self.searchDelays.count ? Self.searchDelays[misses] : (misses < 40 ? 15 : 30)
        return Step(delay: delay, window: misses == 0 ? 5 : misses == 1 ? 8 : 10)
    }

    /// A song was recognised. `atItsStart`: the clip caught the song's very beginning, so part of the clip
    /// was from before it and the position is a rough one: the next check comes sooner, over sound that is
    /// all song.
    public mutating func matched(atItsStart: Bool = false) {
        checkSoon = atItsStart
        isFollowing = true
        misses = 0
        failures = 0
        soonAfterSound = false
        checkNow = false
    }

    /// The try heard no song. `quiet`: the sound was far below the followed song's level.
    /// True when a followed song is thereby over (the search starts again, quick).
    @discardableResult
    public mutating func missed(quiet: Bool = false) -> Bool {
        failures = 0
        soonAfterSound = false
        checkNow = false
        checkSoon = false
        guard isFollowing else { misses += 1; return false }
        misses += 1
        // A quiet miss is nearly the end, not the end: a room's level swings (talk stops, a quiet verse),
        // so one more look decides.
        if quiet { misses = max(misses, Self.followMisses - 1) }
        guard misses >= Self.followMisses else { return false }
        isFollowing = false
        misses = 0
        return true
    }

    /// The lookup couldn't be made. A followed song is kept (the lyrics run on by the clock).
    public mutating func failed() {
        failures += 1
        checkNow = false
    }

    /// While searching: the sound rose well above what wasn't recognised. True if the search was put
    /// back to quick (it is at most every `soundStartSpacing` seconds).
    @discardableResult
    public mutating func soundStarted(at now: Date) -> Bool {
        guard !isFollowing, failures == 0, misses >= 3 else { return false }
        if let last = lastSoundStart, now.timeIntervalSince(last) < Self.soundStartSpacing { return false }
        lastSoundStart = now
        misses = 0
        soonAfterSound = true
        return true
    }

    /// While following: the room has been quiet for a few seconds; check at once whether the song is still on.
    public mutating func wentQuiet() {
        guard isFollowing, failures == 0 else { return }
        checkNow = true
    }

    /// Back to the start (the switch was turned off and on, or listening was held for a while).
    public mutating func reset() { self = ListeningPlan() }
}
