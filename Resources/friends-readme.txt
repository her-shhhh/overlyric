Overlyric {{VERSION}} - sing along to anything on Spotify or YouTube


HOW THIS HAPPENED

I always have music on while I work, and a song is twice as good when
I can sing along. Today at the office, in one of those long "Claude is
cooking, please wait" breaks, my songs were playing and I couldn't sing
a single line. I never know the words, so it's confident humming and
the odd made-up line. And Spotify's lyrics view would swallow half my
tiny laptop screen. So, bored and armed with the shiny new Ultracode
mode on Claude Fable, I thought: let's one-shot a fix. Reader, it was
not one shot. It was hours of very dedicated "work". But Claude built
its own karaoke machine for the breaks it gives me, and now the lyrics
float right on my screen. My colleagues are thrilled.


WHAT IT IS

A tiny Mac app that floats the lyrics of whatever Spotify, YouTube in
any browser or Apple Music is playing on top of everything you do:
big, clean, Instagram-story style, in
time with the song. Only the words show up; the rest is see-through,
so your work stays visible (your excuses for not working: also
visible). No login, no account, no subscription, no nonsense.

You need: macOS {{MIN_OS}} or later (Apple menu > About This Mac
tells you), something to play music with (Spotify, YouTube in any
browser, Apple Music) and the courage to sing in front of your
colleagues.


SET IT UP (2 minutes, once)

1. In the Overlyric download window, drag Overlyric onto the
   Applications folder. Do NOT double-click it in there:
   macOS won't remember that you said yes for an app opened inside
   that window, and will keep blocking it. Forever. Like a song stuck
   on repeat, but worse. (Already did? No harm, just drag it over.)

2. Open Overlyric from your Applications folder. The first time, macOS
   panics with a dramatic warning (see "About the scary warnings"
   below - it's fine, it says that about everyone):
   - macOS 15 or later (Sequoia, Tahoe and newer): click Done (NOT
     the Move to Bin/Trash button!). Then go to System Settings >
     Privacy & Security, scroll down to the Security section and
     click Open Anyway next to Overlyric. macOS asks once more: click
     Open again and type the password you use to log in to your Mac.
     (That button only shows for about an hour. Missed it? Just open
     Overlyric again and it's back.)
   - macOS 14 Sonoma: Control-click Overlyric in Applications, choose
     Open, then Open again.

3. Find the little microphone in your menu bar (top right). That's
   the control room: every setting lives there, and there's no Dock
   icon. If your menu bar is a crowded party and the mic is hiding
   behind the notch, right-click the lyrics instead (once a song is
   playing) - same menu.

4. Overlyric opens Spotify for you. When macOS asks if Overlyric may
   control Spotify, click Allow, and say hi to Coldplay: the very
   first time, Overlyric plays you "Yellow". In yellow. Look at the
   stars. After that it only wants to know what you're playing.
   Judgement-free. Mostly.


USE IT

- Drag the lyrics anywhere you like. Hold Cmd and scroll on them to
  make them bigger (for the chorus) or smaller (for meetings).
- Click the lyrics to jump to Spotify (or the YouTube tab). Right-click
  them for the menu.
- YouTube too, in any browser, and Apple Music: play a song and the
  lyrics come up, nothing to set up (it follows what macOS shows as
  Now Playing). Official audio, lyric videos and YouTube Music match
  best; a music video with a long intro runs early (Lyrics Timing in
  the menu slides it into place). Videos that aren't songs simply
  show nothing.
- A song playing somewhere else? A speaker, the TV, a cafe, your
  flatmate's questionable playlist: switch on "Listen for Songs
  Nearby" in the menu. Overlyric listens through the Mac's own
  microphone, works out the song and puts the lyrics up, in time.
  It wants a few seconds of the song first, and takes the lyrics
  down a few seconds after the music stops. Off until you switch it
  on; while a player on this Mac is playing, it doesn't listen.
- Lyrics Style: 10 looks - Dynamic, Jump, Typewriter, Karaoke, Cube
  and more. Try them all. Pick a favourite. Change your mind every
  song.
- Lyrics Font: Rounded, Serif, Poster, Script, Chic, Retro or
  Notebook. Script for the love songs, Poster for the ones you scream
  in the car, Notebook for the ones you'd write on your hand.
- Can't decide? Hover over a style, font or colour in the menu and
  the lyrics try it on right away. Click to keep it, move away to
  undo.
- Lyrics Colour: pick one, or Auto (a fresh colour you can read on
  whatever is behind the lyrics; needs one more permission, see
  below), or Match album artwork.
- There are a few easter eggs hidden in here. You'll find them.
  Probably. Keep the music playing and they'll find you.
- Lost this guide? It lives in the mic menu too: "Read This or Hum
  Forever" opens it again, any time.


ABOUT THE SCARY WARNINGS (why they appear, and why it's fine)

- "Apple could not verify Overlyric is free of malware" (on macOS 14:
  "Apple cannot check it for malicious software"): macOS says this
  about every app that isn't from the App Store or from a developer
  who pays Apple $99 a year to check their apps. It is not a scan
  result - Apple simply hasn't looked at it. You approve it once.
- "Overlyric wants access to control Spotify" (or your browser, only
  if you turn on the optional "YouTube in Browser (exact)"): macOS
  words this very dramatically for any app that talks to another app.
  Overlyric only asks Spotify which song is playing and how far in it
  is, and asks the browser the same about YouTube tabs (nothing else,
  on no other page). It never touches your account, playlists or
  likes. (It does press play
  twice: "Yellow" on its very first launch, to say hi, and the song
  you just heard if you click the "encore?" offer at its end.)
- "Screen Recording" (only if you turn on Lyrics Colour > Auto): it
  peeks at a tiny patch right behind the lyrics to pick a colour you
  can read. Nothing is saved or sent anywhere, and whatever macOS
  says about "audio", it never listens to anything. After allowing
  it, reopen Overlyric when macOS (or the menu) offers. The purple
  dot in the menu bar is just macOS telling on it. On macOS 15 and
  later it may re-ask about once a month ("bypass the system private
  window picker"): same tiny patch. Allow it, or switch Auto off.
- "Microphone" (only if you turn on Listen for Songs Nearby): it
  listens for music, a few seconds at a time, and turns what it
  hears into a fingerprint (a string of numbers, like Shazam does)
  right on your Mac. Only that fingerprint is sent off to be named.
  The sound itself never leaves your Mac and nothing is recorded:
  your singing, your meetings and your opinions about your boss stay
  in the room. The orange dot in the menu bar is macOS telling on
  it. Switch it off and the microphone is closed.
- It talks to exactly two places: lrclib.net (a free, community-made
  lyrics site), which it tells only the song's title, artist, album
  and length; and Spotify's image server for the album cover if you
  pick Match album artwork. Three with Listen for Songs Nearby on:
  Shazam's song lookup gets the fingerprint. No tracking, no ads, no
  "we value your privacy" pop-ups.
- The microphone in your menu bar is just a logo. Overlyric uses
  your real microphone only while Listen for Songs Nearby is on (it
  needs your permission, and asks the first time). Your colleagues,
  sadly, can still hear everything.
- To remove it: quit it from the microphone menu, then drag Overlyric
  from Applications to the Bin. No hard feelings.

The lyrics are community-made, so now and then a song won't have any
(you'll see a small "No synced lyrics" note). That's your cue to make
up your own.

Happy singing!
