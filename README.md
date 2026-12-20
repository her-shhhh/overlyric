# Overlyric

*Sing along to anything on Spotify or YouTube — without knowing a single word.*

**[⬇️ Download the latest version](https://github.com/her-shhhh/overlyric/releases/latest)** — grab the `.dmg`, then open the file called *"Read This or Hum Forever"*.

## How this happened

I always have music on while I work, and a song is twice as good when I can sing along. Today at the
office, in one of those long "Claude is cooking, please wait" breaks, my songs were playing and I couldn't
sing a single line. I never know the words, so it's confident humming and the odd made-up line. And
Spotify's lyrics view would swallow half my tiny laptop screen. So, bored and armed with the shiny new
Ultracode mode on Claude Fable, I thought: let's one-shot a fix. Reader, it was not one shot. It was hours
of very dedicated "work". But Claude built its own karaoke machine for the breaks it gives me, and now the
lyrics float right on my screen. My colleagues are thrilled.

## What it is

A tiny Mac menu-bar app that floats the lyrics of whatever Spotify, YouTube in any browser, YouTube Music or Apple Music is playing on top of everything —
big, clean, Instagram-story style, perfectly in time. Only the words show; the rest is see-through.

- **On top of everything**, on every Space and over full-screen apps.
- **Ten lyric styles** — the Instagram ones and a few of our own (below).
- **Seven fonts** — Rounded, Serif, Poster, Script, Chic, Retro and Notebook.
- **Colours your way** — pick one, let it pick vivid readable colours from what's behind it, or match
  the album artwork.
- **Drag** the lyrics anywhere (right up to the screen edges), **⌘ + scroll** on them to resize,
  **click** them to jump to Spotify, **right-click** for the menu.
- **YouTube too, in any browser** — a song playing on youtube.com or music.youtube.com in Chrome, Safari, Dia,
  Arc, Brave, Edge, Firefox… gets the same floating lyrics, with nothing to set up. So does Apple Music, or any
  app that shows up in macOS's Now Playing (see below).
- **Songs playing somewhere else** — a speaker, a TV, a café: switch on **Listen for Songs Nearby** and Overlyric
  hears the song through the Mac's microphone and puts its lyrics up, in time (see below).
- No Spotify login, no account, no subscription, no nonsense.

## For friends: install

1. Open **Overlyric-x.y.z.dmg** (and the file called **"Read This or Hum Forever"** — it's short). Drag
   **Overlyric** onto **Applications**. Don't double-click it inside the DMG window: macOS won't remember
   your approval there and keeps asking.
2. Open Overlyric from Applications. The first time, macOS blocks apps that aren't from the App Store or
   a registered developer:
   - **macOS 15 Sequoia / 26 Tahoe:** click **Done** (not *Move to Bin*), then open **System Settings ›
     Privacy & Security**, scroll to the **Security** section and click **Open Anyway** next to Overlyric
     (within about an hour). macOS asks once more: click **Open** and enter your Mac login password.
   - **macOS 14 Sonoma:** Control-click Overlyric › **Open** › **Open**.
3. Look for the **🎤 mic icon in the menu bar** (top right — on a notched MacBook it may hide behind the
   notch if your menu bar is full). There's no Dock icon; everything lives in that menu. The same menu
   also opens when you **right-click the lyrics**, or when you open Overlyric again while it's running.
4. Play a song in the **Spotify desktop app**. The first time, click **Allow** when macOS asks whether
   Overlyric may control Spotify — that's how it reads the song and its position.

Requirements: macOS 14 or later (Apple Silicon or Intel) and the Spotify desktop app, YouTube in a browser, or
any music app.

### YouTube in any browser, and other players

Play a song on YouTube or YouTube Music in any browser, or in Apple Music or another music app, and the lyrics
come up: Overlyric follows whatever macOS shows as Now Playing (the media tile in Control Centre), read through
the [MediaRemote Adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause) that ships inside the
app. Nothing to allow, nothing to switch on in the browser. (**Other Players** in the mic menu turns this off.)

A video's title is turned into likely song/artist readings, and the synced lyrics whose title and length match
the video are kept. Official audio, lyric videos and YouTube Music match best. A music video with a long intro
runs early: **Lyrics Timing ▸** slides it into place. Videos that aren't songs show nothing at all. If two
players play at once, whichever started last wins.

**YouTube in Browser (exact)** is an optional extra for Chromium browsers: Overlyric reads the YouTube tab
itself, so a seek shows up within a second and YouTube's own "Music" card names the song. It needs two one-time
switches: macOS asks whether Overlyric may control the browser (click **Allow**), and Chrome (also Brave, Edge,
Vivaldi) needs **View › Developer › Allow JavaScript from Apple Events** turned on. Dia has no such switch: it
has to be *opened* with a flag (`open -a Dia --args --enable-applescript-javascript` in Terminal, after quitting
it); the mic menu tells you. Most people won't need this.

### Listen for Songs Nearby

A song playing on something that isn't this Mac (a speaker, a TV, a phone, a café) gets lyrics too. Switch on
**Listen for Songs Nearby** in the mic menu and allow the microphone when macOS asks. Overlyric fingerprints a few
seconds of what the Mac's own microphone hears (on the Mac, with Apple's ShazamKit), looks the fingerprint up,
and gets back the song and how far into it the clip was, so the lyrics start in time. It then checks every ten
seconds or so: to stay in time, to follow the next song, and to take the lyrics down when the music stops
(usually within ten seconds).

- **Off until you switch it on.** The sound never leaves the Mac and nothing is recorded; only the fingerprint
  is sent. macOS shows its orange microphone dot while it listens.
- **A player on this Mac wins.** While Spotify, a browser or a music app here is playing, the microphone is
  closed: those lyrics are exact, and the microphone would only hear the Mac's own speakers.
- **The Mac's own microphone only.** A Bluetooth headset's microphone is never opened (that would drop its sound
  to call quality); a Mac without a microphone uses a wired one if that is its input.
- It needs a few seconds of clearly audible music. Loud talk over quiet music, or a live or remixed version, may
  not be recognised; a different edit than the one lrclib has can run early or late (**Lyrics Timing ▸**).
- The lookup is Shazam's, reached the way the open-source [SongRec](https://github.com/marin-m/SongRec) does. It
  is not an official, documented service: if it changes, this feature stops until Overlyric is updated. (Apple's
  official ShazamKit lookup needs an app signed through the paid developer programme.)

### About the warnings (why they appear, and why it's fine)

- **"Apple could not verify Overlyric is free of malware"** — macOS says this about every app that isn't
  from the App Store or from a developer in Apple's paid ($99/year) programme. It isn't a scan result;
  Apple simply hasn't reviewed it. You approve it once.
- **"Overlyric wants access to control Spotify"** — macOS words this broadly for any app that talks to
  another app. Overlyric only asks Spotify which song is playing and how far in it is. It never touches
  your account, playlists or likes. It presses play twice: Coldplay's "Yellow" once on its very first
  launch (to say hi), and the song you just heard if you click the "encore?" offer.
- **"Screen Recording"** (only if you turn on Lyrics Colour › Auto) — it looks at a tiny patch right
  behind the lyrics to pick a readable colour. Nothing is saved or sent; the purple menu-bar dot is macOS
  showing you when it looks.
- **"Microphone"** (only if you turn on Listen for Songs Nearby) — it listens for music a few seconds at a
  time and turns it into a fingerprint on your Mac. Only the fingerprint is sent, to be named; the sound never
  leaves the Mac and nothing is recorded. The orange menu-bar dot is macOS showing you when it listens.
- **What it connects to:** lrclib.net for lyrics, and Spotify's image server for the album cover if you
  choose "Match album artwork"; with Listen for Songs Nearby on, Shazam's song lookup (the fingerprint, and the
  cover from Apple's image server for "Match album artwork"). No login, no account, no tracking, no ads.
- **The menu-bar microphone is just a logo.** Overlyric uses your real microphone only while Listen for Songs
  Nearby is on (it needs your permission, and asks the first time).
- On macOS 15 and later, Auto colour's Screen Recording permission may re-ask about once a month
  ("bypass the system private window picker") — same tiny patch; allow it or switch Auto off.
- **To remove it:** quit it from the microphone menu and drag it from Applications to the Bin.

## The menu

| Item | What it does |
|---|---|
| **Show Lyrics** | Turns the overlay on or off (the icon dims when off). |
| status lines | What's playing and whether synced lyrics were found. |
| **Lyrics Style ▸** | Ten styles (below). Hover one to try it on the lyrics; click to keep it. |
| **Lyrics Font ▸** | **Rounded** *(default)*, **Serif**, **Poster**, **Script**, **Chic**, **Retro** or **Notebook** (below). Hover to try, click to keep. |
| **Lyrics Colour ▸** | **Auto** (colourful, always readable on what's behind), **Match album artwork**, 9 presets, or **Custom…**. Hover a preset to try it. |
| **Text Size ▸** | A live slider (14–160 pt), Bigger / Smaller / Reset. Or hold **⌘** and scroll on the lyrics. |
| **Lyrics Timing ▸** | Words running ahead of or behind the music (a different edit, an intro)? Slide them earlier or later, up to 3 s. Back to normal when the song changes. |
| **Prefer Romanized Lyrics** | When lrclib has a song both in its own script (Devanagari, Arabic, Hangul…) and in Latin letters, take the Latin ones. Off unless you turn it on. |
| **Other Players** | Lyrics for whatever macOS shows as Now Playing: YouTube in any browser, YouTube Music, Apple Music… On by default. |
| **YouTube in Browser (exact)** | Reads a YouTube tab itself for exact sync. Off until you turn it on; needs the browser's permission (see above). |
| **Listen for Songs Nearby** | Hears a song playing around you (a speaker, a TV, a café) through the Mac's microphone and shows its lyrics. Off until you turn it on; needs the microphone (see above). |
| **Lock Position (click-through)** | Freezes the overlay and lets clicks pass through to what's underneath. |
| **Reset Position** | Back to the bottom-centre of the screen. |
| **Launch at Login** | Starts Overlyric when you log in (needs the app in Applications). |
| **Read This or Hum Forever…** | Opens the guide: the story, the setup and every control, any time. |

### Styles

| Style | What it looks like |
|---|---|
| **Dynamic** *(default)* | Big billboard rows of mixed sizes, words popping in as they're sung. |
| **Jump** | Words jump up into place as they're sung. |
| **Two Lines** | The line being sung, and the next one waiting underneath. |
| **One Line** | Just the line being sung. |
| **Scrolling Lyrics** | The whole song drifting slowly upwards, the current line lit (Instagram's teleprompter). |
| **Typewriter** | Types itself out as it's sung, in a typewriter face. |
| **Karaoke** | Each line lights up as it's sung, in reading order (from the right for Urdu, Arabic or Hebrew). |
| **Pop** | One word at a time, flashing on as it's sung. |
| **Glide** | Lyrics glide right to left like a ticker (left to right for Urdu, Arabic or Hebrew, so they read the right way round). |
| **Cube** | Lines roll over like the faces of a cube. |

### Fonts

| Font | What it looks like |
|---|---|
| **Rounded** *(default)* | Soft and friendly (SF Pro Rounded), the original look. |
| **Serif** | Elegant, like a book cover (New York). |
| **Poster** | Tall and loud, like a gig poster (Futura Condensed). |
| **Script** | Handwritten, like a love letter (Snell Roundhand). |
| **Chic** | Graceful, like a perfume ad (Optima). |
| **Retro** | Chunky, like a vinyl sleeve (Rockwell). |
| **Notebook** | Doodled, like a notebook margin (Noteworthy). |

All seven come with macOS, so nothing extra is downloaded. Every style uses the font you pick, except
Typewriter, which always types in its own typewriter face.

### Colours

- **Auto** reads a tiny patch of the screen behind the lyrics and picks a fresh, vivid colour that's
  clearly readable on it — bright colours on dark screens, deep ones on light screens — from the whole
  spectrum. It changes only when the background makes the current colour hard to read, or when the song
  changes. macOS asks for **Screen Recording** permission the first time you turn it on (and only then):
  allow it in System Settings, then click the Auto status line in the menu to reopen Overlyric — macOS
  only applies the permission to a freshly opened app. It never asks again by itself, and the grant
  survives updates. The purple screen-capture dot in the menu bar appears briefly when it samples.
- **Match album artwork** uses the cover's theme colour, brightened for reading.
- Out of the box the lyrics are **Yellow** (and the very first launch plays Coldplay's "Yellow" to match);
  the presets, Custom… and Auto are in Lyrics Colour.

## Easter eggs

A few small surprises are switched on by default — hold **⌥ (Option)** while the menu is open to find
the switch.

## Where do the lyrics come from?

From [LRCLIB](https://lrclib.net), a free, open database of time-synced lyrics (Spotify doesn't let
other apps use its own lyrics). Most popular songs are there, including lots of Hindi and other
non-English songs; if a song has no synced lyrics you'll see a small note instead. Lyrics are cached
on your Mac, so a song is only ever looked up once. Overlyric sends nothing else anywhere.

## Development

```bash
./scripts/test.sh         # unit tests (Swift Testing; Command Line Tools are enough)
./scripts/build-app.sh    # build/Overlyric.app (native arch, ad-hoc signed)
./scripts/install.sh      # build, copy to /Applications, launch
./scripts/release.sh      # universal (Apple Silicon + Intel) app in dist/Overlyric-<version>.dmg
/usr/bin/log stream --predicate 'subsystem == "com.harsh.overlyric"' --level info   # live logs
```

```
Sources/OverlyricCore    pure, unit-tested logic: LRC parsing, line lookup, lrclib matching, colour
                         choice, artwork colour, shake detection, lyrics disk cache
Sources/Overlyric        the app: menu, overlay panel + host view, Spotify monitor, lyrics service,
                         background sampler, easter eggs, onboarding
  Styles/                one renderer per lyric style on a shared Core Animation toolkit
Tests/OverlyricCoreTests
docs/ARCHITECTURE.md     how it works, and the macOS gotchas we hit
```

## License

MIT — see [LICENSE](LICENSE). Fork it, remix it, send a pull request; just keep the copyright notice.
