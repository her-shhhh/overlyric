# Overlyric — status (as of 2026-12-20, version 1.6.1)

## 1.6.1 (2026-12-20)
Two things seen in the first ten minutes of Listen for Songs Nearby running in a real room (three songs in a
row, followed without a drop, 57 of 90 lookups naming the song):
- **A song caught at its very start was placed up to a few seconds early until the next check.** The clip
  that named it began before the song did, so its offset is negative; it was being raised to 0. The offset is
  now kept as it comes, and a song caught within its first second is checked again after 4 s (over sound that
  is all song) instead of 10.
- **Between two songs in the room, a paused Spotify song's lyrics showed for a few seconds.** When a heard
  song ends, a player that was paused before it now stays hidden until it plays again.
- Also run for this release: the style harness (all checks passed), and the 1.6.0 download checked as
  downloaded (checksum, signature and designated requirement, both architectures, guide inside). 96 unit tests.


## 1.6.0 (2026-12-20)
- **Listen for Songs Nearby** (Menu, off by default): lyrics for a song playing anywhere the Mac can hear it
  (a speaker, a TV, a phone, a café). The microphone's last seconds are fingerprinted on the Mac with ShazamKit
  and looked up at Shazam; the answer gives the song and the position, so the lyrics start in time, and a
  check every ~10 s keeps them in time, follows the next song and takes them down when the music stops. The
  microphone is closed while a player on this Mac plays, and while Show Lyrics is off. Design and numbers:
  `docs/ARCHITECTURE.md` § Songs nearby.
- Apple's own lookup (`SHSession`) was tried first and refuses an ad-hoc signed app (error 202 "Missing
  entitlements"); the lookup used is Shazam's undocumented one, the same the open-source SongRec uses.
- Verified offline with `tools/nearby-check` (the real `NearbyMonitor`, a 30 s clip of Coldplay's "Yellow" fed
  in place of the microphone at 8 % volume over room noise): heard 2 s after it started, placed within
  0.13 s, 49 synced lines from lrclib, kept through a check, down 7.6 s after it stopped, heard again in 2 s,
  microphone closed when held, hidden or switched off. 94 unit tests.
  The same check with room noise louder than the song: heard in 6 s, placed within 0.13 s, down 10 s after.
- The real microphone, checked with `tools/nearby-check/run.sh --microphone` on the dev Mac (macOS 26.5, MacBook
  Pro Microphone): it opens, sound arrives without gaps as 16 kHz mono, the newest sample is 5–9 ms old by its
  capture timestamp, it fingerprints, it closes with nothing kept, and it opens again.
- Watched live on the dev Mac with a song playing in the room: allowed the microphone once, named the song 6 s
  after launch, 30 synced lines up 0.4 s later, and followed it for over a minute with every position reading
  agreeing with the clock (no resync). The first live run dropped the lyrics twice in 30 s: a real room misses
  a playing song a few checks in a row, so a followed song now ends after five misses (two once the room is
  quiet), not two. Playing Spotify on the Mac closed the microphone, pausing it opened it again. Listening
  adds no sleep-preventing power assertion.
- **Not yet verified:** sync judged by ear over a whole song, a
  Mac with no microphone of its own, another Mac (a friend's download).

## 1.5.0 (2026-10-25)
- **Lyrics for YouTube in any browser, YouTube Music, Apple Music — nothing to set up.** Menu › **Other
  Players** (on by default) follows whatever macOS shows as Now Playing, read through the vendored MediaRemote
  Adapter from PR #1 (branch `youtube-music`: the adapter integration and `NowPlayingMonitor` by Sourav,
  sorathedora; adapter by ungive, BSD 3-Clause). The 1.4 tab-script path stays as the optional **YouTube in
  Browser (exact)**. `NowPlaying` merges all three sources and drops Now Playing entries that Spotify or the
  tab reader already covers. A browser's Now Playing title goes through the YouTube title parser (`web:` ids:
  guesses, title match, 20-minute rule, nothing shown until found); a music app's is taken as is.
- Verified live on the dev Mac (macOS 26.5): with the tab reader off, a video playing in Dia came through Now
  Playing ("via company.thebrowser.dia") and its 77 synced lines were up 0.3 s later; the adapter builds
  universal with the Command Line Tools and ships inside the app with its licence. Build; 74 unit tests. Not
  yet watched: sync drift over a whole song from Now Playing's position, Apple Music, Safari, a quarantined
  (downloaded) copy on another Mac — PR #1 had checked that path offscreen.


## 1.4.1 (2026-10-25)
- **YouTube in Dia works** (watched live on the dev Mac: a video recognised, looked up, 69 synced lines up
  in 8 s). Two fixes: Dia hands the page script's result back JSON-encoded a second time (a quoted,
  escaped string), which Chrome doesn't, so the reader now unwraps it; and the "JavaScript from Apple Events
  is off" log line carries the browser's exact error. Dia's is "-10006: JavaScript execution via AppleScript
  requires the --enable-applescript-javascript launch flag": Dia has no working menu switch for this, it
  must be opened with that flag (per launch). The menu hint says so for Dia; README and the guide carry the
  command. Next: read macOS Now Playing (PR #1's adapter) so no browser needs any switch.


## 1.4.0 (2026-10-23)
Four features from the first outside contributor (GitHub mohdzaryab, PRs #2–#5), reviewed and reworked where
needed:
- **Lyrics can be dragged onto another monitor** (#2). The mouse gate used to close mid-drag when the words
  stopped at a screen edge while the pointer carried on; it now stays open for the whole drag and the words
  follow the monitor the pointer is on. Verified by code reading and the contributor's three-display test
  (one display here).
- **Lyrics Timing ▸** (#3, reshaped): a live slider from −3 s (earlier) to +3 s (later) with a tick per
  second, the words moving as you drag, plus Reset. The nudge is not remembered: it goes back to 0 as soon
  as the song changes (few songs need it, and the next one won't). The PR as submitted had ½ s / 2 s steps
  remembered per song in UserDefaults; that store is removed (and cleared on launch). The encore offer uses
  the nudged clock (a few seconds at most now).
- **Prefer Romanized Lyrics** (#4): a Latin-script lrclib record wins when one sits within the length
  tolerance. Shipped **off by default** (the PR had it on): on by default would have flipped every Hindi/Urdu
  song with a romanized twin to Latin letters, and the per-preference cache key re-fetches every cached song
  once. 2 tests.
- **YouTube in Browser** (#5, reworked): lyrics for a song playing on youtube.com or music.youtube.com in a
  Chrome, Dia, Arc, Brave, Edge or Vivaldi tab, read through ScriptingBridge + a page script
  (`BrowserScripter`, `YouTubeMonitor`, `NowPlaying`, `YouTubeTitleParser`). Changes from the PR as submitted:
  off by default behind a menu switch (`Settings.youtubeInBrowser`; nothing is read and no Automation prompt
  appears until it's on); Dia added (same `execute javascript` command as Chrome); error codes classified
  before messages (a denial was read as the JavaScript hint); a slow or failed poll keeps the last state
  instead of blanking the lyrics (cleared after three in a row); a tab whose video isn't ready is skipped;
  polling 1 s / 2 s / 5 s (no YouTube tab) / 20 s (overlay off); at most three (title, artist) readings per
  video and a search hit must carry the guessed title (a duration alone picked any song of that length);
  the automatic `[offset:]` shift is gone (Lyrics Timing is the fix); parser: apostrophes aren't
  quotes, "Video Games" and "Hindi Zahra" survive, band names with "&" stay whole, four guesses at most;
  a video shows nothing until its lyrics are found. Status copy names the browser.
- Verified: build; 74 unit tests (title parser, the matcher's title rule, romanized preference); the style
  harness (Rounded) passes every check; Spotify lyrics live on this build (several songs found on 23 Oct).
  YouTube in Browser live on the dev Mac with Dia: Automation granted, Dia's window and its 61–63 tabs read
  every poll, and opening a YouTube tab made Dia answer that "Allow JavaScript from Apple Events" is off,
  with the menu showing the hint for it (23 Oct, 22:18). A song with that switch on has not been watched yet,
  so lyrics actually floating for a YouTube video is the one unverified step. The timing slider and the
  YouTube menu row were built, not clicked. Chrome, Arc, Brave, Edge and Vivaldi were not tried here.


## 1.3.2 (2026-10-23)
- **Right-to-left lyrics read the right way in Karaoke and Glide.** Karaoke's sweep and Glide's tape were
  built left to right and stayed that way for Urdu, Arabic and Hebrew, so a Karaoke line lit up from its
  end and Glide ran the song backwards (the word styles — Jump, Dynamic, Pop — were already right: they
  place words where the line's own layout put them). A line's direction is now read off TextKit's glyph
  positions (`TextLayout.isRightToLeft`: the first logical glyph sits right of the last), so it always
  matches what is drawn. Karaoke's sweep comes in from the right for such a line; Glide mirrors its tape
  for a song whose lines are mostly right-to-left (it glides left to right, and every line passes the
  centre in reading order). Typewriter still types from the left: its character stops are measured that
  way.
- Verified offscreen: the harness gained a four-line Urdu song and checks, in every font, that an Urdu line
  reads right to left (Latin, Devanagari and a lone ♪ left to right), that Karaoke's lit part sits at the
  right early in an Urdu line and at the left in a Latin one, and that Glide's current line moves right
  for Urdu and left for Latin (lit-pixel centroids); strips `karaoke_S5_*` and `glide_S5_*` eyeballed; all
  earlier checks still pass (155 in all); 54 unit tests. Not yet watched on screen with a real Urdu song.


## 1.3.1 (2026-10-07)
- **Three more fonts:** Chic (Optima ExtraBlack/Bold), Retro (Rockwell Bold), Notebook (Noteworthy Bold),
  all shipped with macOS. Notebook's hooks reach 0.20 em past their box, so it gets a little swash reach
  (0.1); Chic and Retro stay inside the standard margins.
- Verified offscreen: every style in all 7 fonts, each font resolves to its real face, no lyric ink outside
  the window, pause freezes, every style/font/colour switch matches a fresh render; 54 unit tests.

## 1.3.0 (2026-10-07)
- **Hover to try.** In Lyrics Style, Lyrics Font and Lyrics Colour (the presets), hovering an item (or
  arrowing to it) puts it on the lyrics at once; clicking keeps it, leaving without a click puts the saved
  one back. Nothing is saved until the click. Auto, Match album artwork and Custom… are not previewed
  (hovering them shows the saved look): previewing Auto would start screen sampling and could ask for
  Screen Recording just because the pointer passed by. While a preset is previewed, Auto's and the
  artwork's own colour updates wait; leaving restores the latest one instantly. A preview waits 80 ms of resting on an item (sweeping the list doesn't rebuild every
  style); the revert waits 150 ms after the menu closes, so a click's pick lands first and nothing flickers.
- **Fix:** Scrolling Lyrics kept the old font's layout after a font change (its layout cache ignored the
  font; present since 1.2.0).
- Verified offscreen: every style → every other style mid-transition (90) and every font → every other
  font in every style (120) render exactly like a fresh renderer, and recolouring every style in place
  matches a fresh render in the new colour; all earlier harness checks; 54 unit tests. Style/font hover
  checked on screen by Harsh ("works"). The hover itself (AppKit menu highlighting) can only be checked on screen.

## 1.2.0 (2026-10-06)
- **Four fonts.** Menu › Lyrics Font: Rounded (default, unchanged), Serif (New York), Poster (Futura
  Condensed ExtraBold) and Script (Snell Roundhand). All ship with macOS (nothing bundled). Each menu row
  shows "Aa" in its font. Typewriter keeps its typewriter face (the font menu says so while it's on).
- **Nothing gets cut off at a word's edge any more.** Word layers (Dynamic, Pop) used to crop glyphs to
  their typeset box, which sliced script swashes and, slightly, the right edge of Devanagari ी loops in
  Dynamic (present since 1.0). Text layers now draw a margin sized to the measured ink. Script also gets
  wider window side padding, Jump pieces and Karaoke sweep for its swashes (the other fonts are unchanged).
- Verified offscreen: all 10 styles × 4 fonts (harness, plus checks that each font resolves to its real
  face and that no lyric ink lands outside the window, proven to fail without the Script padding); Rounded is pixel-identical to 1.1.5 except the restored Devanagari ink; pause still freezes in
  all 40 combinations; 54 unit tests pass. The font menu itself was checked as an offscreen mock, not
  opened on screen.

## 1.1.5 (2026-10-06)
- **Lyrics stay on every desktop.** After the app had been running for days, swiping to another desktop
  (four-finger swipe) showed the lyrics for a moment and then they vanished. macOS had quietly dropped the
  overlay from the other desktops while it still carried the "all Spaces" flag. `.stationary` held it
  through the swipe, then it was gone. Ordering the window front doesn't fix that. Clearing
  `collectionBehavior` and setting it again on the next run-loop turn does. The controller checks
  `isOnActiveSpace` on every Space switch and every show and repairs it (logs "lyrics were missing from
  this Space"). Diagnosed on the dev Mac with the window server's per-window Space list: the overlay was on
  Desktop 1 only, while every other all-Spaces window was on both. The repair was verified on a test panel
  pushed into the same state. It hasn't fired on a real drop yet. The trigger is unknown; display changes
  are the main suspect.

## 1.1.4 (2026-10-02)
- Fresh installs start in **Dynamic** style with **Yellow** lyrics (a new vivid preset); both are first in
  their menus (Jump and Lemon moved to second).
- **Welcome song:** the very first launch plays Coldplay's "Yellow" once (`Onboarding.takeFirstSong`, key
  `overlyric.firstSongPlayed`). Opens Spotify in the background if it isn't running, waits up to 10 min for
  the Automation grant, then sends `play track` and re-sends (3 s apart, max 6) until Spotify reports it
  playing. The guide and README say so. Verified live on the dev Mac (upgrade from 1.1.3): played on the first
  try, "Yellow" playing ~1 s later with its 49 synced lines.

## 1.1.3 (2026-10-02)
- Story in the guide and README no longer carries the friends-only Anuv Jain inside joke (the guide gets shared
  beyond the original friend group); replaced with a line anyone gets.

## 1.1.2 (2026-10-02)
- Menu › **Read This or Hum Forever…** opens the guide in its own designed window (app icon + title, real
  headings, gold bullets/numbers, bold quoted warnings, light/dark, "Let's sing" + "View on GitHub"). It typesets
  the same text that ships as the DMG's .txt (bundled by `scripts/render-readme.sh`, parsed by
  `GuideDocument` in Core, tested). Verified by offscreen renders; not yet clicked live.

## 1.1.1 (2026-10-02)
- Fresh installs start in **Jump** style with **Lemon** lyrics; both are first in their menus.
- Friends' read-me rewritten story-first and quirky, renamed **"Read This or Hum Forever.txt"**; text lives in
  `Resources/friends-readme.txt` (release.sh fills in version / min macOS); the GitHub README opens with the
  same story.

## 1.1.0 (2026-10-02)
- Friends' read-me (in the DMG) and README open with a plain-language "About the warnings" section: why
  Gatekeeper / "control Spotify" / Screen Recording prompts appear, exactly what the app does and connects to
  (lrclib.net; Spotify's image server for artwork mode), how to remove it. Read-me no longer suggests
  double-clicking inside the DMG.
- lrclib User-Agent now reports the real app version.

## Friend-install dry run (2026-10-02, on the dev Mac with app/settings/permissions wiped)
- Gatekeeper: "Apple could not verify … free of malware" → Done → Open Anyway (expected without notarization).
- **In-DMG Gatekeeper loop (re-confirmed 2026-10-02 ~01:45):** double-clicking Overlyric **inside the mounted
  DMG window** shows "“Overlyric” Not Opened — Apple could not verify…" with only a **Done** button, every
  time, even after an earlier Open Anyway: Gatekeeper approval doesn't stick for an app run from a read-only
  disk image (each launch is translocated again). Harsh got stuck in this loop.
  **Reliable path:** drag Overlyric from the DMG window onto Applications → open it from /Applications →
  Done → System Settings › Privacy & Security › **Open Anyway** (once). The move offer below only helps on a
  launch from the DMG that Gatekeeper lets through.
- The friends' read-me (now `Read This or Hum Forever.txt`, from `Resources/friends-readme.txt`) tells
  people to drag to Applications and never double-click inside the DMG window.
- **Bug (fixed in 0.1.1/0.1.2, not yet re-tested live):** "Move to Applications" copied the app WITH its
  quarantine flag, so the relaunched copy was blocked/translocated and nothing ran; "Not Now" worked. Now the
  installed copy has the flag cleared, an identical-version copy is reused, the app relaunches after the old
  process exits, and the source DMG is ejected — also in the normal downloaded case where macOS runs a
  translocated copy (0.1.2 finds the mounted volume carrying the same app + version).

## Shipped in 0.1.0
- 10 lyric styles: Two Lines, One Line, Scrolling (teleprompter), Typewriter, Karaoke, Dynamic, Pop, Jump,
  Glide, Cube.
- Colour: fixed / presets / Custom, **Auto** (random vivid colours that stay readable on what's behind;
  Screen Recording), **Match album artwork**.
- Drag anywhere (text may touch screen edges, never the menu bar), ⌘ + scroll to resize, Text Size slider,
  click → opens Spotify, right-click → menu, transparent padding is click-through, Lock (click-through).
- Lyrics from lrclib.net with disk cache and automatic retries; no Spotify login.
- Easter eggs (sparkle words, shake, on repeat, encore) behind the ⌥ menu switch.
- Onboarding: one-time welcome note; offer to move to /Applications when run from a DMG/translocation.
- `scripts/release.sh` → universal (arm64 + x86_64) `dist/Overlyric-<version>.dmg`, ad-hoc signed with a
  stable designated requirement (permissions survive updates).

## Verified
- 50 unit tests (Core). Offscreen frame-by-frame QA of every style (tools/style-harness): no blockers or
  majors; pause freezes exactly in every style.
- Live, 2026-10-02 (0.1.2, quarantined "downloaded" DMG): drag to Applications → blocked once → Open Anyway →
  runs from /Applications; approval sticks (user-approved quarantine bit), lyrics load, Auto colour works.
- Live, 2026-10-02 (0.1.1, downloaded-DMG install): Auto colour end-to-end — Screen Recording granted, colour
  flips bright↔deep with fresh random hues as dark/light windows pass behind the lyrics.
- Live on macOS 26 (earlier builds): sync, track change, seek, pause/play, Spotify quit/relaunch, drag,
  ⌘-scroll, click → Spotify, Hindi lyrics, ~0.5 % CPU while playing.

## Not yet verified
- Final installed build live with music playing (Spotify was paused during the last pass).
- Live: right-click menu, Artwork colour, easter eggs (sparkles, on repeat, encore), Launch at Login.
- Fresh-Mac first run (Gatekeeper → Open Anyway, move-to-Applications offer, welcome), the Intel slice at
  runtime, macOS 14/15.

## Open decisions
0. **Listen for Songs Nearby uses Shazam's undocumented lookup.** It works without an account but is not a
   published service: it can change or refuse without notice, and its terms don't cover this use. The
   alternative is Apple's ShazamKit lookup, which needs the paid developer account of decision 1 (it would
   also end the Gatekeeper warning). Decide before releasing 1.6.0 to friends.
1. **Gatekeeper warning** ("Apple could not verify … free of malware") appears for every non-notarized
   download. Options: (a) Developer ID + notarization — needs an Apple Developer account ($99/yr, or a
   Developer ID cert from an existing team); `release.sh` already supports `OVERLYRIC_SIGN_ID` +
   `NOTARY_PROFILE`; (b) free one-line Terminal installer (curl-downloaded files aren't quarantined → no
   warning) — needs a public download URL; (c) both.
2. **Package for friends to avoid the in-DMG loop:** shipping a .zip was offered and declined (keep the DMG).
   Remaining free option: a styled DMG with a big drag-to-Applications arrow (dmgbuild, no Finder
   scripting); notarization (decision 1) removes the problem entirely.
3. Version number for the friends release (0.1.x → 1.0.0?).

## Known polish items (from QA, not applied)
- Two Lines: outgoing line disappears in ~65 ms (needs window headroom during a change to scroll away).
- Two Lines: if a sung line is skipped (0→2) the dim preview vanishes in one frame.
- One Line / Two Lines: a change < 0.1 s after the previous one cuts the still-fading line.
- Minor sub-pixel softness in Dynamic word layers; minor timing nuances in Scroll/Glide/Pop/Jump.
- Cube QA agent failed (content filter); Cube was reviewed manually from offscreen frames only.
