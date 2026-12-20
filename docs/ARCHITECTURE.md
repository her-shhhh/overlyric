# Overlyric — architecture

A macOS menu-bar app (Swift 6.2, SwiftPM, AppKit + Core Animation; builds with the Command Line Tools
alone) that floats the synced lyrics of the song playing in the Spotify desktop app, in a YouTube tab, in any
app macOS shows as Now Playing, or anywhere the Mac's microphone can hear it, above everything.

## Data flow

```
Spotify.app ── PlaybackStateChanged notification (play/pause/track; no permission) ──┐
Spotify.app ── ScriptingBridge reads on a serial queue (state+position every 2 s) ────┤
                                                                                       ▼
                                                                         SpotifyMonitor (PlaybackSnapshot)
                                                                                       │ track change
                                                                                       ▼
                                          LyricsService: memory cache → disk cache → lrclib.net (get → search)
                                                                                       │ SyncedLyrics
                                                                                       ▼
            LyricsController: PlaybackClock + current line → StyleContent; one timer per line boundary
                                                                                       │
                                                                                       ▼
          OverlayView (host: sizing, mouse gate, drag/click/⌘-scroll) → StyleRenderer (one per style)
                                                                                       ▲
     StatusMenuController · Settings (UserDefaults) · BackgroundSampler (Auto colour) · EasterEggs
```

## Modules

**OverlyricCore** (pure Foundation, unit-tested): LRC parser (multiple tags, word tags stripped, BOM,
offsets, equal timestamps merged), `SyncedLyrics` (binary-search current line), `TrackNameCleaner` and
`LyricsMatcher` (lrclib's normalisation, 3-tier duration matching), `ContrastChooser` (WCAG maths and the
readable random colour generator), `ArtworkColor`, `ShakeDetector`, `LyricsDiskCache`.

**Spotify** — `SpotifyMonitor` merges the push notification with ScriptingBridge polls (light poll: state +
position; full poll: + track; escalates once on any disagreement). Spotify posts no notification on seek,
so the light poll catches seeks and drift (> 0.4 s). Reads target Spotify's pid so they can never launch it.

**Now Playing** — `NowPlayingMonitor` (Menu › Other Players, on by default): whatever macOS shows as Now Playing
(a YouTube tab in any browser, YouTube Music, Apple Music, any app with media metadata). Since macOS 15.4 only
Apple's processes may read MediaRemote, so it comes from the vendored MediaRemote Adapter (`Vendor/`,
`scripts/build-adapter.sh`): `/usr/bin/perl` loads the helper framework and streams JSON lines (`stream --micros`,
diffs merged); the helper is copied byte for byte to Application Support first, so a downloaded (quarantined)
copy of the app can still load it. No permission prompt, no polling: the stream speaks on change; position =
elapsed at the player's timestamp, extrapolated by its rate. A browser's title is a video's, so it goes
through `YouTubeTitleParser` (id `web:…`); a music app's title and artist are taken as they are (`nowplaying:…`).
`NowPlaying` merges the sources (most recently started player wins; a paused one keeps its lyrics) and
skips Now Playing entries that another source already covers: Spotify, and a browser whose tab is read directly.

**Songs nearby** — `NearbyMonitor` (Menu › Listen for Songs Nearby, off by default): a song playing anywhere
the Mac can hear it. `MicrophoneEar` (an `AVCaptureSession` on the Mac's own microphone, never a Bluetooth
headset's or an iPhone's; a wired one only on a Mac without its own) resamples to 16 kHz mono into `SoundRing`,
the last 12 s, each buffer placed in time by its capture timestamp. `SongRecogniser` fingerprints a window of
it with ShazamKit's `SHSignatureGenerator` (on the Mac; needs no entitlement) and posts the fingerprint to
Shazam's lookup (`SongLookup` in Core builds the request and reads the answer: the song, and the offset into
it of the clip's first sample). Position = offset + time since that sample (the
offset is negative when the song began partway through the clip; such a song is checked again after 4 s); id `heard:<song key>`; no length is
known, so lrclib is asked without one and a search hit must carry the title and the artist.
`ListeningPlan` (Core, unit-tested) paces it. Searching: tries at 0, 1, 2, 4, 8, 12 s apart, then every 15 s
(30 s after ten minutes of nothing); sound rising to 2.5× the last unrecognised level puts it back to quick, at
most every 20 s. Following: a 7 s window every 10 s (same song → resync only if the clock is off by more than
0.35 s, against the same recording's offset so two versions' timings don't alternate; another song → switch).
The song is over after five misses in a row (second looks 2–4 s apart over different stretches; in a real
room a playing song is often missed two or three times running), or two once the level has fallen below a quarter of the
song's (a check is made as soon as it has been that quiet for ~5 s). A failed lookup backs off (3 s … 90 s)
and keeps the song. Sound under −68 dBFS (muted, lid closed) is never looked up.
`NowPlaying` holds it (`setHeld`) while a player on this Mac is playing: the microphone closes, since it
would hear the Mac's own speakers and the player's position is exact. It is also closed while Show Lyrics is
off. Sleep, a device change or a stalled session reopen the microphone (a wake notification and a 6 s
no-sound watchdog). Why not `SHSession`: its catalogue match needs the ShazamKit app service on a provisioned
App ID (error 202 "Missing entitlements", HTTP 401, for an ad-hoc signed app); with a Developer ID build it
could replace the lookup.

**YouTube tab (exact)** — off until `Settings.youtubeInBrowser` is on: no browser is read and no Automation prompt
appears before that. Then `YouTubeMonitor` polls (no push from a browser: 1 s while playing, 2 s while our tab is paused,
5 s when no YouTube tab is open, 20 s with the overlay off) through `BrowserScripter`: ScriptingBridge to any
running Chromium browser (Chrome, Dia, Arc, Brave, Edge, Vivaldi), one Apple Event per window for its tabs'
URLs, then a page script (`execute javascript`; Chrome-family browsers need "Allow JavaScript from Apple Events")
in each YouTube tab reads the `<video>` (position, duration, paused/buffering, ad) and the Media Session metadata
(title, channel, artwork) plus YouTube's "Music" card. A paused tab only counts if it's the one that was playing;
a tab whose video isn't ready (duration 0) is skipped; a read that times out keeps the last state (cleared after
three failures in a row); Automation denied / JavaScript off are told apart by error code first, then message.
`YouTubeTitleParser` (core) strips the usual title noise and yields ordered (title, artist) guesses (at most
four), carried as `SpotifyTrack.alternates`; `NowPlaying` merges both monitors (the player that started playing
last wins; a paused one keeps its lyrics up). A YouTube video shows nothing until its lyrics are found.

**Lyrics** — `LyricsService` tries exact `/api/get` variants then `/api/search` for each guess in turn (at most
three for a video: the first thoroughly, the rest with a short chain; a video's search hit must also carry the
guessed title, since a duration alone would pick any song of that length), sequentially with 250 ms
spacing, honouring 429/503 Retry-After, 15 s per request. Results go to memory and to
`~/Library/Caches/com.harsh.overlyric/lyrics` (found lyrics forever, "not found" for 2 days). Network
failures are retried by the controller at 3, 8, 20, 45 and 90 s while the song plays (♪ meanwhile).

**Timing** — no periodic tick. The controller arms one timer for the next line boundary (or the encore
window) and re-arms on every state change. A `PlaybackClock` maps Spotify time to `CACurrentMediaTime`, so
time-driven styles (typewriter, karaoke sweep, word pops, drift, ticker) run as Core Animation timelines on
the compositor; pause/seek re-time them (`retime`).

**Overlay** — `OverlayPanel`: borderless non-activating `NSPanel`, level `.statusBar`, on all Spaces and
over full-screen apps, never key, sized exactly to the text plus padding for shadows and transitions.
It is anchored at its top-centre (lines wrap downwards), clamped so the *text* can reach the left, right and
bottom screen edges but never covers the menu bar. `OverlayView` is layer-hosting; it owns the current
renderer, keeps the window at max(old, new) size during a line change and shrinks it after, and runs a
**mouse gate**: the window takes the mouse only while the pointer is over the words (global mouse-moved
monitor + tracking area), so the transparent padding is click-through. Click = open Spotify; drag
(manual tracking loop) = move; ⌘ + scroll = resize. Lock = everything click-through.

**Styles** (`Styles/`) — `StyleRenderer` protocol + `BaseRenderer` toolkit. A renderer's root layer has
its origin at the top-centre of the text block (bounds origin trick), so resizing never shifts what is
drawn. `TextLayout` wraps TextKit and reports geometry from typeset positions. A `TextLayer`'s bounds are
that typeset box, but its glyphs are drawn by a sublayer that reaches past it by the layout's measured ink
overhang (`TextLayout.overhang`), so script swashes, slanted ascenders and Devanagari matras are never cut
off at a word's edge. `TextLayout.isRightToLeft` reads a line's direction off its typeset glyphs (the first
logical glyph sits right of the last), so Karaoke's sweep and Glide's tape follow the reading direction and
always agree with what is drawn. Styles: Two Lines, One Line, Scrolling (teleprompter), Typewriter, Karaoke (sweep),
Dynamic (billboard rows), Pop, Jump, Glide, Cube.

**Fonts** — `LyricsFont` (Rounded = SF Pro Rounded, Serif = New York, Poster = Futura Condensed, Script =
Snell Roundhand, Chic = Optima, Retro = Rockwell, Notebook = Noteworthy), all shipped with macOS.
`RenderContext.face` carries the choice into every style;
`LyricsFont.font(_:_:)` maps the styles' weights onto what each family has and falls back to Rounded.
Script's swashes reach up to 0.62 em past their box (`swashReach`); the window's side padding
(`RenderContext.sidePadding`), Jump's word pieces and Karaoke's sweep add that reach, so nothing is cut
off. Typewriter keeps its own typewriter face.

**Colour** — Manual, **Auto** (`BackgroundSampler`: one-shot ScreenCaptureKit captures of the region behind
the window, excluding it; median per-pixel luminance decides bright vs deep text with hysteresis; colours
are generated from the whole spectrum and kept while readable; re-sampled on app/Space switches, window
stack changes behind the lyrics (cheap CGWindowList check), moves, and every 4 s while playing; never
captures without a grant), or **Artwork** (dominant vivid hue of the cover, brightened). Colour changes
"dip": the stage fades to a low opacity, the colour swaps, and it fades back (a `CATransition` snapshot
would double moving lyrics).

**Easter eggs** — sparkle words (stars/rain/fire/love/snow → particle flourish), shake the lyrics while
dragging, the third play in a row, and an encore offer after the last line. Hold ⌥ with the menu open —
"Launch at Login" turns into the Easter Eggs switch.

**Onboarding** — first launch shows a one-time hello in the overlay; running from a disk image or App
Translocation offers to move the app to /Applications: it copies itself there (or reuses an identical
version), clears the quarantine flag on the installed copy, relaunches from there and ejects the source DMG.

**The guide** — one source, `Resources/friends-readme.txt` (plain ASCII, quirky, story-first).
`scripts/render-readme.sh` fills in the version / minimum macOS and writes it twice per build: inside the app
(`Contents/Resources/Read This or Hum Forever.txt`) and next to the app in the DMG. Menu › *Read This or Hum
Forever…* shows it in `GuideWindow`: `GuideDocument` (Core, tested) parses headings / paragraphs / numbered and
nested lists, `Typography.prettify` adds real quotes, ⌘ and dashes, and the window typesets it (gold accents,
bold quoted warnings, light/dark). Text in a window can't be edited, so the app's signature can't be broken.

## Mouse & menu

Right-click / Control-click on the lyrics opens the same menu as the menu-bar icon (useful when the icon
hides behind the notch). Opening Overlyric while it already runs hands off to the running copy and quits.

## QA harness

`tools/style-harness/run.sh [out]` compiles the real renderers with a mini host and renders every style in
every font (one folder per font; `FACES=serif,script` limits them) offscreen through CARenderer (no
windows, no permissions), checks each font resolves to its real face, and checks no lyric ink ever
lands outside the window (with a stress song of Script's widest swashes): Latin advance, wrapping Hindi advance, into/out
of an instrumental gap, progress through a line, and pause (asserts two paused frames are identical).
It also switches every style to every other style, and every font to every other font, mid-transition
(what hovering the menu does), and recolours every style in place, and asserts each result is
pixel-identical to a fresh render. Strips land in `/tmp/overlyric-style-frames` (one PNG per style × scenario). Rule learned the hard way:
attach the layer tree to the CARenderer *before* triggering a transition — committing animations on a
detached tree completes them instantly.

`tools/nearby-check/run.sh <sound file> [seconds into the song where it starts] [title]` compiles the whole app
(minus its entry point) with a small host that plays a sound file into the real `NearbyMonitor` in real time in
place of the microphone (`FileEar`; quiet, with room noise mixed in; no microphone, no permission, nothing out
loud) and checks: a quiet room names no song; the song is heard within 15 s and placed within 0.3 s; lrclib
has its lyrics; a check 10 s later keeps it; it comes down when the file runs out; it is heard again; a held
or switched-off listener has the microphone closed. It makes real lookups, so it needs the network.

## macOS gotchas (all hit and verified on macOS 26)

- `NSAppleScript` deadlocks off the main thread → ScriptingBridge on a serial queue.
- `isFloatingPanel = true` resets `level`; set the level after it.
- After days of running, macOS can drop a `.canJoinAllSpaces` window from some desktops (the flag stays,
  the membership doesn't): the lyrics hold still for the swipe (`.stationary`), then vanish. `isVisible`
  stays true and `orderFrontRegardless` doesn't help; `isOnActiveSpace` turns false, and clearing then
  re-setting `collectionBehavior` on the next run-loop turn puts it back on every Space (only while on
  screen) → checked on every Space switch and every show (`OverlayPanel.rejoinAllSpaces`).
- `performDrag(with:)` does nothing for a never-key panel of an inactive app → manual tracking loop.
- Trackpad pinch (magnify) events are never delivered to a background overlay (only to the active app;
  global monitors don't see them) → ⌘ + scroll and a menu slider instead.
- Never add a `CAAnimation` under the key `"transition"` (it is `kCATransition`: a whole-layer cross-fade).
  Disable implicit actions on every layer we own, including `sublayers` on the root.
- Glyph bounding boxes are ~3× too wide for Devanagari; use line-fragment used rects and glyph locations.
- An explicitly set `ignoresMouseEvents = false` makes the transparent padding swallow clicks → mouse gate.
- `CGPreflightScreenCaptureAccess` is cached per process; a grant made while running needs a reopen. Any
  capture attempt without a grant can re-show the system dialog → never capture without a grant.
- macOS keys permissions on the designated requirement; the default ad-hoc one is the build hash, so every
  build silently loses its grants → ad-hoc sign with `designated => identifier "com.harsh.overlyric"`.
- `swift build --arch arm64 --arch x86_64` needs Xcode → build each triple and `lipo` (scripts/release.sh).
- XCTest isn't in the Command Line Tools; Swift Testing is, with explicit framework flags (scripts/test.sh).
