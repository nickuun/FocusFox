# The Steam store pack: prep plan

The goal is a Coming Soon page that sells what Focus Fox is *going to be*. That means a
trailer, at least 5 screenshots, the capsule set, and the copy. This doc covers what Valve
requires, what the game can already show, what needs staging, and what's still open.

Written 2026-11-29, on dev after merging the artist's cleaned `special_01`.

---

## 1. What Valve wants (checked 2026-11)

Source: [Steamworks: store graphical assets](https://partner.steamgames.com/doc/store/assets).
Valve doubled every capsule size in 2024. Old 460x215-style specs in blog posts are out of date.

| Asset | Size | Notes |
|---|---|---|
| Header capsule | 920x430 | Top of the store page, and the library header if none is set |
| Small capsule | 462x174 | Search and list rows. The logo has to read at this size |
| Main capsule | 1232x706 | Front-page carousel |
| Vertical capsule | 748x896 | Seasonal sales |
| Page background | 1438x810 | Optional. Usually a muted crop of the key art |
| Library capsule | 600x900 | Portrait |
| Library hero | 3840x1240 | No text, and no logo (that's layered on separately) |
| Library logo | 1280 wide and/or 720 tall, PNG with alpha | Sits over the hero |
| Screenshots | 1920x1080, at least 5 | Must be real in-game captures (see §5) |
| Trailer | 1080p MP4 (H.264) | Autoplays muted on hover, so the first 5 seconds have to work without sound |
| Short description | ≤300 characters | |
| Client icon | .ico | `icon.ico` already exists (see steam-first-pass-plan §1) |

**Capsule rule (2022):** a capsule can only carry game art, the logo, and an official
subtitle. No review quotes, award laurels, "Wishlist now" or discount text. Valve rejects
these.

**Pixel art at capsule sizes:** none of the capsule sizes is a clean multiple of the fox
art, and 1232x706 is about 6x a 219px fox. Two options: a painted key art illustration
(the usual choice for pixel games), or pixel art scaled up by a whole number and centred on
a painted or flat background. That choice belongs to the artist, and it's the biggest item
on her side of this.

---

## 2. What the game can show today

This is real and ready to film:

- **The desktop pet.** The fox lives on top of your actual desktop, in her own transparent
  window. This is the hook, and nothing on the page should show anything else first.
- **The focus timer.** Pomodoro sessions with the circular dial, and the fox sleeps while
  you work. "Sleepy Little Helper" is an actual achievement.
- **Breaks.** The fox trots over, stalks and pounces on her ball of yarn, which you can
  grab and throw. The yarn replaced the blue ball today, and its orange is very close to
  her fur (see §6).
- **The den.** A room you furnish with finds that unlock as you focus (74 in the catalog),
  with about 25 wallpapers and 20 floors.
- **The journal.** Stats, streaks and the den page.
- **Achievements.** 41, all with badge art. CSV and icons are ready in `build/steam/achievements/`.
- **Customisation.** Fox colour options (palette shader) and size.
- **Small touches.** Encouragement lines when a session ends, the idle with its occasional
  `special_01`, and the wool basket in the menu room.

The fox clips aren't all at the same quality:

| Clip | Ready for trailer? |
|---|---|
| idle_02, special_01, walk, sleep | Yes. Hand-finished or final |
| sit | Yes. Runs ~15% oversized (known, fox-v2-art-scale-tiers) |
| head_tilt | Check it's on the new body before featuring it |
| stalk, pounce, play | Placeholders cut from "Fox Play 02". Fine in a quick cut, not as a hero shot. `play` has a grey ball baked in that fights the yarn |
| run | Unwired, and doesn't loop |

---

## 3. The trailer: first beat sheet

Target is 45-60 seconds. The trailer has to land with sound off, and it must not open on
a logo.

| t | Beat | Already exists? |
|---|---|---|
| 0-4s | A work desktop: editor, browser, a to-do list. The fox walks in from the taskbar edge and sits on it | Yes |
| 4-10s | Click to start focus. The dial starts, the fox curls up and sleeps on the window edge | Yes |
| 10-16s | Time-lapse: the dial fills while the work around her gets done | Needs a faster clock to film |
| 16-20s | The session ends: chime, encouragement line, the fox stretches | Yes |
| 20-30s | Break: the yarn drops, she stalks and pounces, you fling it across the screen and she chases | Yes, but uses the placeholder clips |
| 30-40s | The den: a new find unlocks, gets dragged into place, wallpaper swaps. Shows progress over time | Yes, needs seeded save data |
| 40-46s | Journal streak page and an achievement toast | Yes |
| 46-52s | Customisation montage: fox colours and rooms | Yes |
| 52-60s | End card: logo, "Wishlist on Steam" (fine in the trailer, unlike capsules) | Needs the logo |

Music and sound need a decision (§7). The game's own sounds won't carry 60 seconds.

---

## 4. Screenshots: shot list

1. The hero shot: the fox sitting on a real-looking work desktop, timer running. Same
   framing as the trailer's opening.
2. The fox asleep during focus, dial about two-thirds full.
3. Break: mid-pounce on the yarn.
4. A fully furnished den.
5. A journal spread showing a streak.
6. A grid of the colour options, or two dens with different styles. Montages are fine as
   long as every tile is a real capture.
7. Optional: the achievement toast over a desktop.

---

## 5. Smoke and mirrors, within the rules

Valve's line: screenshots and trailers must show the actual game. No concept art or mock
UI passed off as gameplay. Staging *real* features to look their best is normal and fine;
showing features that don't exist will get the page rejected or cost us trust later.

**Fine:**
- A seeded save (`tools/seed_history.gd --focus-min 500 --wipe-den` unlocks the whole den)
- A staged desktop
- A sped-up timer
- Forcing a clip to play on cue
- Hiding hint callouts
- Shots of features that are in the build but not finished. A "work in progress" corner
  tag on the trailer is optional

**Not fine:** footage of fox clips, rooms or features that aren't in the build. If we
want to show something coming at release, make it real first, even rough.

### Capture tooling to build (about half a day, before filming)

None of this ships in the release build, so it should all sit behind a debug-only flag or
a `--shoot` command-line argument.

- **A fast clock:** a timer multiplier (x30) for the time-lapse beat.
- **Clip on cue:** hotkeys to trigger `special_01`, break play, and the ball spawn, so
  takes aren't spent waiting for RNG (`special_every` is 4-10 loops).
- **Clean screen:** hide first-run hints and the welcome overlay. Make sure the system
  tray and toasts look right.
- **A staged desktop:** a dedicated Windows user or a clean wallpaper, a neutral fake work
  app, no personal names, emails or files, Do Not Disturb on, and a clean taskbar.
- **Resolution:** capture at native resolution with OBS. This machine runs 150% DPI (see
  driving-app-from-powershell), so first confirm what the screen resolution is and
  whether 1080p capture lands whole pixels. 4K capture scaled down 2x is the safest.

---

## 6. Copy: first drafts

**Short description, option A (~210 characters):**
> A little pixel fox lives on your desktop and keeps you company while you focus. She
> naps through your work sessions, plays with her yarn on your breaks, and fills a cosy
> den with treasures as you build the habit.

**Short description, option B:**
> Focus Fox is a cosy Pomodoro timer with a pixel fox who lives on your desktop. Focus,
> and she naps beside you. Take a break, and she wants to play. Every session brings home
> something new for her den.

**Long description outline:**
1. Hook, one line: a desktop companion who makes focusing feel less lonely.
2. How it works: focus, break, den.
3. Feature bullets: desktop pet, Pomodoro timer, den finds, journal and streaks,
   achievements, customisation.
4. Unobtrusive by design: stays out of the way, click-through, tray icon.
5. Plus 2-3 GIFs (Steam allows animated images in the description). Pounce, sleep and
   den unlock are the obvious ones.

**Candidate tags:** Cozy, Pixel Graphics, Cute, Relaxing, Simulation, Casual, Life Sim,
Utilities, Pets, Indie, Singleplayer, Productivity. Look at comparable desktop-companion
games' tag order before finalising.

---

## 7. Open decisions

1. **Key art:** a painted illustration from the artist, or upscaled pixel art? This blocks
   all the capsules and the library hero.
2. **The logo:** does one exist? It's needed for the header, small capsule, library logo
   and end card.
3. **Trailer music:** commissioned, a licensed library, or the game's own music if there
   is any? It has to be cleared for YouTube too.
4. **Release scope:** what does "on release" add that we want to tease, and can a rough
   real version of each be in the build before filming? Candidates: fox sounds (the
   desktop pet is still silent), real stalk/pounce/run clips, more finds.
5. **Yarn colour:** the yarn is the fox's own orange and blends into her on screen. Make
   it a contrasting colour (teal or blue, like the wool basket's balls), or let players
   pick it as a find. Ball Is Life / Fetch Enthusiast still say "ball", which works for
   yarn too.
6. **Publisher / company name and version:** still open from steam-first-pass-plan §Open
   questions, and both need settling before the appid.

## Suggested order

1. Answer decisions 1-2 and 4. Brief the artist on capsules, key art and logo, since she
   takes longest.
2. Build the capture tooling (§5).
3. Stage the desktop, seed the save, and capture the screenshots. These are the
   cheapest real proof of the pipeline.
4. Record trailer takes per beat, then edit.
5. Write the final copy around whatever the footage turned out best at.
