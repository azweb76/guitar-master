# Guitar Master — Product & Technical Design

**Draft, open questions marked ❓.** Working name. Sibling to [PianoMaster](https://github.com/azweb76/piano-master) and [Arizona Fit](https://github.com/azweb76/fitness-master): native SwiftUI iOS app (iPhone + iPad), same Apple-HIG design system, same repo layout.

## 1. Vision

Personal guitar coach for iPhone. The guitar is the instrument; the phone is the coach, chord/tab reader, tuner and practice log.

PianoMaster hears the piano over Bluetooth MIDI. A guitar has no MIDI, so Guitar Master **listens through the microphone** and turns what it hears into the same kind of note events. Everything downstream of that (grading, lessons, streaks, progress) follows the PianoMaster model.

### Outcomes (proposed)
- Tune up and see what you're playing within a second of opening the app.
- Learn single notes, open chords and strumming with live right / close / wrong feedback.
- Build a daily practice habit: streak and daily goal, same rules as the siblings.

### v1 success metric (proposed)
On a real iPhone with an acoustic guitar in a quiet room, the app judges ≥ 95 % of played notes correctly in a First Notes lesson and ≥ 90 % of strummed chords correctly in an Open Chords lesson (≤ 5 % false "right"), with feedback under 100 ms after the pluck or strum.

## 2. Mapping from PianoMaster

| PianoMaster | Guitar Master |
| --- | --- |
| HP704 over Bluetooth MIDI (`Connection/`, `MIDI/`) | Microphone via `AVAudioEngine` (`Listening/`) → `NoteEvent`s shaped like MIDI note-ons. Acoustic guitar, built-in mic (decided) |
| Mock MIDI on the simulator, `FixtureMIDIReplay` | `MockAudioSource`: synthesized tones and recorded WAV fixtures, so the simulator and tests run without a guitar |
| `LatencyProbe` | Listening latency calibration (pluck along with clicks; store an offset) |
| `PracticeEngine` timing windows + pitch/timing scores | Reused nearly as-is: pitch accuracy, timing credit, clean pass. Guitar adds "close" (right note, out of tune) |
| Skill benchmark (probes A–D, stop early on failure) | Adaptive placement benchmark: 7 levels from "pluck any string" to barre chords; starts super simple, climbs until it finds your level (§3.2) |
| Classical / Pop curricula | Tracks: Meet Your Guitar (beginner experiences, §3.1) → First Notes → Open Chords → Strumming → Songs → Scales |
| Staff + keyboard + fingering | Fretboard + chord diagram + tab, with finger numbers |
| Practice issues → auto lessons | Trouble spots (e.g. G→C change, 3rd-fret notes on the B string) → focused drills |
| Ear training, skill games | Note finder, chord-change speed run (Phase 2) |
| Metronome, `PhoneNotePlayer` | Same, but they must not fool the listener (§5.5) |
| Streak + 20-min goal | Streak + daily goal (default 15 min ❓) |
| Household, iCloud, Siri, iPad | Same, later phases |

## 3. Primary journeys

0. **Add your guitar.** Name it and pluck each open string; the app works out the tuning and saves the guitar (§5.7). Part of onboarding.
1. **Tune.** Open the Tuner, pluck a string: big note name, cents meter, which string it thinks you're on, against the active guitar's tuning.
2. **Learn a lesson.** Target shown on the fretboard and as tab. Play it; the target turns green (right), orange (right note, > 25 cents off), or red (wrong note) and the lesson advances.
3. **Free play.** "What am I playing?" lights every fretboard position for the heard note.
4. **Practice session.** Warm-up → lesson step → drill on the worst trouble spot → song section, timed toward the daily goal.
5. **Progress.** Streak, minutes, accuracy by skill, chord changes per minute over time.

First launch: Welcome → mic permission → Add your guitar (§5.7) → Placement benchmark (§3.2) → Today with a "Start here" card for your level. Absolute beginners land in Meet Your Guitar (§3.1).

### 3.1 Absolute beginners: Meet Your Guitar
**Decided (2026-12-14):** support people who have never held a guitar, through short hands-on *experiences* rather than reading. Each experience is 1–3 minutes, teaches one thing, and ends with the app hearing you do it, so it is never just a slideshow.

| # | Experience | You do | The app checks |
| --- | --- | --- | --- |
| 1 | Hello, guitar | Pluck any string | Hears a note; celebrates your first sound (also confirms the mic works) |
| 2 | Parts of the guitar | Tap the headstock, neck, frets, soundhole, bridge on an illustration | Taps (no listening) |
| 3 | How to hold it | Sit, guitar on your leg, follow 3 posture tips (like PianoMaster's `PostureTipsView`) | Self-check |
| 4 | Thick to thin | "Pluck the thickest string… now the thinnest" | Hears E2 then E4: you know which string is which |
| 5 | String names | Learn E A D G B E with a mnemonic ("Eddie Ate Dynamite, Good Bye Eddie"), then play each when named | Pitch per string |
| 6 | Pick or fingers | Try both; choose a default | Hears 4 even plucks |
| 7 | Tune up | Use the Tuner on each string with guidance ("tighten — turn the peg away from you") | All six strings within 10 cents |
| 8 | Your first fret | Press the 1st string at fret 3 just behind the fret wire; play G | Hears G4, not buzz/muted: explains "press closer to the fret" when it hears a weak or dead note |
| 9 | Your first song | 4-note tune on one string (public domain) | Pitch + loose timing |

Design notes:
- Plain words, no theory jargon until it's needed; every term gets a picture.
- Short demo sound before each task, played by a plucked-string synth (Karplus–Strong, a few dozen lines) so it sounds like a guitar, not PianoMaster's piano tone. Grading pauses while it plays (§5.5).
- Encouraging, not gamey: a green check and a one-line "Nice — that was a clean G", no confetti or badges (HIG tokens).
- Finishing Meet Your Guitar unlocks First Notes; any experience can be replayed from Learn.

### 3.2 Placement benchmark (adaptive)
**Decided (2026-12-14):** no "beginner / intermediate" question. A benchmark starts super simple and gets harder until it finds your level, same philosophy as PianoMaster §2.6 ("unlocked by the skill-benchmark band, not a self-reported level").

**Levels (each is one short probe, 30–90 s):**

| Level | Probe | Pass gate | Places you in |
| --- | --- | --- | --- |
| 0 | Pluck any string | Any clear note | (everyone passes; mic check) |
| 1 | Play each open string when named, any order | ≥ 5/6 correct pitch | fail → Meet Your Guitar |
| 2 | Fretted notes on the top two strings (F, G, C, D: frets 1 and 3) | ≥ 80 % pitch, clean (not muted) | fail → First Notes, Unit 1 |
| 3 | Short melody on the top strings @ 60 BPM (Ode to Joy, public domain) | ≥ 80 % pitch, ≥ 50 % timing | fail → First Notes, Unit 2 |
| 4 | Hold Em, then Am, strum once and let ring | chroma match ≥ 0.8 for both | fail → First Notes, Unit 3 (melodies) |
| 5 | Chord changes G → C → D → G, one strum per beat @ 60 BPM | ≥ 75 % chords, changes on time | fail → Open Chords |
| 6 | Strumming pattern (D D U U D U) over Em–C–G–D, 4 bars @ 80 BPM | ≥ 75 % chords, ≥ 60 % timing | fail → Strumming |
| 7 | F barre chord, or pentatonic box 1 up and back | clean chord / ≥ 80 % pitch | fail → Songs; pass → Continuing (Scales, barre chords) |

**How it adapts:**
- Starts at Level 0 and climbs one level at a time; stops at the first level you fail after one retry. Your placement is the track before that level.
- Every probe shows a 1-line instruction, a diagram, and a demo sound first; nothing assumes you can read tab.
- **"I haven't learned this yet"** button on every probe: ends the benchmark immediately and places you there, with no failed attempt shown. Absolute beginners tap it on Level 1 and are in Meet Your Guitar within a minute.
- **"I already play"** shortcut on the intro jumps to Level 4. Fail it and the benchmark steps down to Level 3, then 2, until you pass, so experienced players aren't stuck through the easy probes and nobody is placed too high.
- Total time: under 1 minute for a true beginner, ~5 minutes at most for an experienced player.
- Wording never says "failed": "Let's start with chords" / "You're ready for strumming".

**After placement (same rules as PianoMaster):**
- Saves `placementLevel` and per-probe scores, per person (not per guitar).
- Learn highlights the placed track; earlier tracks stay open, so a placed player can still visit Meet Your Guitar.
- Retake from Progress or Settings. A retake can raise your level; lowering needs an explicit "Restart my path", so a bad day doesn't demote you.
- Progress suggests a retake after a track is completed.

**Implementation:** each probe is an ordinary `Lesson` with gates, run by the same `PracticeEngine` (`ProbeDefinition { id, lesson, pitchGate, timingGate, chordGate, placement }` extending PianoMaster's). Chord and strum detection are in v1 (§5.3–5.4), so all eight levels ship in Phase 1. Placements above Level 7 land on Continuing, whose tracks (Songs, Scales) arrive in later phases; until then those players get chord-change and strumming drills at higher tempos.

## 4. Screens (tab bar, matching the siblings)

- **Today** — next lesson, daily goal, streak, quick actions (Tune, Free play).
- **Learn** — tracks and units.
- **Practice** — drills, trouble spots, songs, metronome.
- **Tuner** — one big note in SF Pro Rounded, a cents meter, the six strings.
- **Progress** — Swift Charts, system colors.
- **Settings** — My guitars (add by listening, switch active guitar), left-handed, sensitivity, latency calibration, reminders.

Lesson screen follows the Arizona Fit workout rule: one target, one big note name, one primary action, metronome and next-up in a bottom bar on `.regularMaterial`. Portrait and landscape (phone often sits on a music stand). Large tap targets, because both hands are busy: lessons advance on their own when you play the right thing, so you rarely touch the screen.

## 5. Listening engine (the core)

### 5.1 Pipeline
```
Mic → AVAudioEngine input tap (48 kHz, 256-frame IO buffer)
    → ring buffer → analysis frames (2048 samples ≈ 43 ms, hop 512 ≈ 11 ms)
    → RMS gate + onset detector (spectral flux)
    → pitch tracker (McLeod Pitch Method, with clarity score)
    → stabilizer (same note ≥ 3 hops, octave-jump guard)
    → NoteEvent { midi, cents, clarity, onsetTime }
    → PracticeEngine (same grading as PianoMaster)
```
All DSP uses Accelerate (`vDSP` FFT/autocorrelation). No third-party dependency; AudioKit would work but the detector is a few hundred lines and we want it unit-testable in pure Swift.

### 5.2 Single notes (Phase 1)
Standard-tuned guitar spans E2 (82 Hz) to about E6 (1.3 kHz). A 43 ms window holds 3–4 periods of low E, enough for MPM. Octave errors are the classic failure; the clarity threshold and the stabilizer handle most of them.

### 5.3 Chords (Phase 1 — decided 2026-12-14)
Don't transcribe polyphony. Compute a 12-bin chromagram and match it to templates for the chords in the lesson (Em, Am, E, A, D, G, C, Dm, F, …). Because the lesson knows which chord to expect, the question is "is this G?" rather than "what is this?", which is far more reliable.
- **Templates come from the active guitar's tuning and the chord shape**, not from textbook chord tones: the template is the chroma of the six strings as fretted (G major in standard = G B D G B G, weighted), so open tunings and capo work without special cases.
- **Score = cosine similarity** between the live chroma (averaged over ~150 ms after the strum onset, skipping the first ~30 ms of pick attack) and the expected template, compared with the nearest *wrong* candidate among common open chords. "Right" needs the expected chord to win by a margin, not just pass a threshold, so G vs Em (which share two notes) is told apart.
- **Low strings:** the bass note matters (C vs Am differ mostly by it). A separate low-band pitch estimate (strings 6–4, below ~200 Hz) confirms the root where the shape has one.
- **Feedback for beginners** is "close" (orange) when the chord matches but one expected pitch class is missing, a likely muted or buzzing string. Naming *which* string is muted stays a stretch goal ❓.
- **Phase 0 must prove it:** fixtures of every v1 chord strummed on your guitar, plus near-miss recordings (one muted string, wrong chord, sloppy change). Go/no-go: ≥ 90 % of chords judged correctly, ≤ 5 % false "right".

### 5.4 Strumming / rhythm (Phase 1 — needed by the benchmark)
Pitch is less important here: use onsets only, and grade timing with PianoMaster's `TimingGrade` windows (learn 175 ms, practice 100 ms, challenge 50 ms). Down vs. up strokes aren't distinguished in v1 (both are onsets on the beat grid); telling them apart from the sound (an upstroke hits the high strings first) is a later improvement ❓. Chord changes are graded as "right chord within the beat window after the change".

### 5.5 Things that bite (learned from PianoMaster's audio issues)
- **Audio session.** Category `.playAndRecord`, mode `.measurement` (turns off voice processing and auto-gain, which wreck pitch), option `.defaultToSpeaker` (otherwise output goes to the earpiece and the metronome sounds silent, the same symptom as PianoMaster's `docs/phone-audio.md`). One shared `AudioSessionController` owns this; nothing else calls `setCategory`.
- **The app hears itself.** PianoMaster's metronome is a 1 kHz click, which is about a B5 and would be graded as a note. The metronome uses a short noise click, and the detector ignores a ~40 ms window around each scheduled click. Reference tones from `PhoneNotePlayer` pause grading while they play. Headphones remove the problem entirely and the app suggests them.
- **Timestamps.** Grade on the onset time, not when detection finishes (~40–60 ms later), or every note looks late. Subtract a calibrated input latency.
- **Bluetooth.** Bluetooth headphones switch the mic to the low-quality HFP path or add A2DP delay. Default to the built-in mic and warn when Bluetooth audio is active (like `A2DPGuidanceView`).
- **Same note, many places.** E4 is the open high E string and also the 5th fret on the B string. The mic hears pitch, not position, so a lesson accepts the right pitch anywhere and shows where it intended. Teaching positions is done by the diagrams, not by grading.
- **Noise.** RMS gate, clarity threshold and a Sensitivity setting. Phase 0 tests in a quiet room and with a TV on.

### 5.6 Acoustic guitar specifics (decided: acoustic)
- **Input is the built-in mic only** for MVP. No interface, no pickup assumed. USB interface support drops from Phase 3 to backlog.
- **Weak low fundamentals → octave errors.** On an acoustic, the low E and A strings often put more energy in the 2nd harmonic than the fundamental, so a naive detector reads E2 as E3. MPM handles this better than FFT peak-picking; on top of that, the stabilizer prefers the lower octave when the lesson or tuner context expects it, and the Phase 0 fixtures must include all six open strings and frets 0–5 on strings 6 and 5.
- **Long ringing notes.** Acoustic strings sustain and overlap. Onset detection (not "pitch changed") decides when a new note starts, so re-plucking the same note counts, and a ringing previous note doesn't get graded twice.
- **Body and room resonance.** A high-pass at ~70 Hz and the clarity threshold cut body thump and room hum.
- **Phone placement.** Onboarding shows where to put the phone: on a stand or table 30–60 cm in front of the soundhole, screen facing you, not lying on the guitar or your lap (body vibration and handling noise). A short "pluck each string" level check sets the sensitivity.
- **Loud strums vs. quiet picking.** Strums can clip and quiet single notes sit near the noise floor; the level check sets the gate, and auto-gain stays off (`.measurement` mode).
- **Fixtures.** Phase 0 records your guitar in your practice room, including fret buzz, muted strings and a TV on, and those WAVs become the test suite.

### 5.7 Guitars created from sound
You can add a guitar to the app by playing it, instead of picking a tuning from a list.

**Flow (Settings → My guitars → Add guitar → "Listen to my guitar"):**
1. Name it (e.g. "Yamaha acoustic").
2. Pluck each open string from low to high, letting it ring. The app shows each detected pitch as it lands; you can re-pluck any string.
3. The app turns the six pitches into a tuning and recognises known ones: standard, drop D, half-step down, open G, open D, DADGAD. Anything else is saved as a custom tuning named by its notes ("D A D F# A D").
4. It also measures the overall offset. If every string is ~30 cents flat, that's a guitar tuned to itself, not a new tuning: the app saves the tuning as standard and asks whether to (a) tune up to A = 440 with the Tuner, or (b) keep it and grade against this guitar's reference pitch.
5. Save. The guitar becomes the active one.

**What a guitar drives:** the Tuner's targets, which fret a lesson pitch maps to on the fretboard and tab, chord-shape templates (§5.3 builds chroma templates from the active tuning, so open-tuning chords grade correctly), and the "close" cents check (relative to the guitar's reference pitch).

**Model:** `Guitar { id, name, strings: [Pitch] (low → high, 6 by default ❓), referenceHz (default 440), capo: Int, isLeftHanded }`, Codable, stored with the profile, multiple guitars per person.

**Switching guitars:** a guitar switcher sits in the toolbar of Today, Tuner and the lesson screen (same pattern as Arizona Fit's `PersonSwitcher`): a menu with each guitar's name and tuning ("Yamaha · Standard", "Martin · DADGAD"), a checkmark on the active one, and "Add guitar…". Switching takes effect immediately: the Tuner targets, fretboard labels, chord templates and reference pitch all follow the active guitar. If a lesson needs a different tuning than the active guitar has (e.g. a drop-D riff on a standard guitar), the lesson offers to switch to a matching guitar or open the Tuner to retune.
- **What belongs to the guitar vs. to you:** each guitar keeps its tuning, reference pitch, capo, and its own listening calibration (sensitivity and level, since two acoustics in different spots sound different). Streak, daily goal, lesson progress and trouble spots belong to the person and carry across guitars. Practice log entries record which guitar was used, so Progress can filter by guitar.
- **Last-used guitar** is remembered per person and restored on launch.

**Edge cases:** an octave error on a low string (§5.6) is caught by checking that strings ascend and fall in plausible ranges; a string that's wildly off (> 3 semitones from any known tuning) asks "Is this string tuned the way you want?" before saving; re-running "Listen" on an existing guitar updates it.

### 5.8 Testing
`AudioSource` protocol with `MicrophoneSource`, `MockAudioSource` (generated tones, chords, noise) and `FixtureAudioSource` (recorded WAVs of a real guitar). Detector, stabilizer, chroma matcher and grading are pure Swift with fixture tests, runnable on Linux like Arizona Fit's core.

### 5.9 Privacy
- Mic prompt: "Guitar Master listens to your guitar to hear which notes you play."
- Audio is analysed in memory on the device and never recorded or sent anywhere. Declared in `PrivacyInfo.xcprivacy` and the App Store privacy answers.

## 6. Architecture (mirrors the siblings)

```
GuitarMaster/
  App/          AppModel, RootView, MainTabView
  Listening/    AudioSessionController, AudioSource (+ Microphone/Mock/Fixture),
                PitchDetector (MPM), OnsetDetector, NoteStabilizer,
                ChromaMatcher, NoteEvent, LatencyCalibration
  Music/        Pitch, Tuning (+ known-tuning recogniser), Guitar, Fretboard model, Chord, ChordShape
  Guitars/      MyGuitarsView, ListenToGuitarFlow, GuitarSwitcher, GuitarStore
  Lesson/       Lesson, Step, Curriculum/ (FirstNotes, OpenChords, Strumming, Songs)
  PracticeEngine/  PracticeEngine, TimingGrade, Metronome, PhoneNotePlayer (ported)
  Fretboard/    FretboardView, ChordDiagramView, TabView
  Tuner/        TunerView, TunerModel
  Practice/     PracticeSessionView, TroubleSpots, drills
  Benchmark/    PlacementBenchmark, ProbeDefinition, PlacementLevel
  Beginner/     Meet Your Guitar experiences, PluckSynth (Karplus–Strong demo tones)
  Progress/     ProgressStore, ProgressRootView
  Design/       DesignTokens (copied from the siblings)
  Onboarding/  Settings/  Household/
Config/         Shared / Debug / Release / Tests .xcconfig (+ git-ignored Local.xcconfig)
GuitarMasterTests/   fixtures/*.wav
docs/  plans/  internal/phase0-listening-spike-notes.md
```

- iOS 17+, Xcode 16 synchronized folders, Codable JSON persistence on device.
- Design tokens identical to the siblings: spacing 4/8/12/16/24/32, 12 pt continuous corners, SF Pro (Rounded for big numbers), system semantic colors, shared accent blue used sparingly, SF Symbols, Swift Charts with no gradients. Right / close / wrong = green / orange / red.
- Don't: neon, purple glow, badge clutter, portrait lock.

## 7. Proposed phases

| Phase | Scope |
| --- | --- |
| 0 | Scaffold repo, design tokens, `Config/`. **Listening spike on a real iPhone:** mic tap, MPM, chroma chord matcher, onset detector; note and chord fixtures from your guitar (incl. near-misses); measured latency and accuracy; metronome bleed test. Go / no-go for both halves of the success metric — if chords miss, Phase 1 ships notes first and chords follow |
| 1 | MVP: Add guitar by listening and switch guitars (§5.7), Tuner, Free play (notes and chord names), Meet Your Guitar (§3.1), First Notes track (each string, frets 0–5), **Open Chords track** (Em, Am, E, A, D, G, C, Dm, then F), **chord-change drills**, **basic Strumming track** (on-beat strums, then D D U U D U), fretboard + chord diagram + tab views, lessons with live feedback, metronome, full placement benchmark Levels 0–7 (§3.2), onboarding, streak and daily goal, Progress basics (incl. chord changes per minute) |
| 2 | Up/down stroke detection, trouble spots, songs, games, richer Progress |
| 3 | Scales and pentatonic, tab import (MusicXML ❓), alternate tunings + capo, household, iCloud, Siri, iPad layout, App Store packaging |
| 4 | Apple Watch haptic metronome, Live Activity for the practice timer, backing tracks |

## 8. ❓ Open questions for Dan

1. ~~**Guitar**~~ — **Decided:** acoustic, heard through the iPhone's built-in mic (2026-12-14). See §5.6.
2. ~~**Starting level**~~ — **Decided:** every level, including absolute beginners through Meet Your Guitar experiences; placement by an adaptive benchmark that starts super simple, never by a self-reported level (2026-12-14). See §3.1–3.2.
3. ~~**v1 scope**~~ — **Decided:** chord detection is in v1, along with the Open Chords track, chord-change drills, basic strumming and the full Level 0–7 benchmark (2026-12-14). Fallback if the Phase 0 chord test misses its bar: ship notes first, chords right after.
4. **Name / bundle ID:** keep "Guitar Master" (`com.danclayton.GuitarMaster`)? Check the App Store first; "Fitness Master" was taken.
5. **Songs:** target songs or styles? Copyrighted songs need licences; public-domain tunes and our own exercises don't.
6. **Daily goal default:** 15 min OK?
7. **Left-handed mode:** MVP or later?
8. **Repo:** new `azweb76/guitar-master` with the sibling layout?
9. **Guitars from sound — tuned-to-itself guitars:** when every string is equally off from A = 440, default to "tune up" or "keep and grade against this guitar"? Also: 6 strings only, or allow 7-string / 12-string / ukulele (4) later?
10. **Auto-switch:** when you pluck open strings in the Tuner and they match a different saved guitar's tuning, offer to switch to it? (Only works when your guitars have different tunings.)
11. **Benchmark yardsticks:** OK with Ode to Joy for Level 3 and the F barre chord as the top probe, or are there songs or skills you would rather use?
