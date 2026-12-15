# Guitar Master implementation plan

Phased todos. Design and rationale: [docs/guitar-master-design.md](../docs/guitar-master-design.md).

## Phase 0 — Scaffold and listening spike

- [x] Xcode project `GuitarMaster` (iOS 17+, synchronized folders), `GuitarMasterTests`, `Config/` xcconfigs mirroring the siblings, git-ignored `Config/Local.xcconfig`
- [x] Copy `DesignTokens` from Arizona Fit (rename card modifier to `gmCard()`)
- [x] `AudioSessionController`: `.playAndRecord`, `.measurement`, `.defaultToSpeaker`; mic permission string; Bluetooth route warning
- [x] `AudioSource` protocol + `MicrophoneSource`, `MockAudioSource` (synth tones/chords/noise), `FixtureAudioSource` (WAV)
- [x] `PitchDetector` (McLeod Pitch Method, vDSP) + `NoteStabilizer` (3-hop stability, octave guard)
- [x] `OnsetDetector` (spectral flux + RMS gate)
- [x] `ChromaMatcher`: chroma from FFT, templates from tuning + shape, margin vs nearest wrong chord, low-band root check
- [x] Spike screen: live note / cents / chord / input level / measured latency
- [ ] **Dan:** record fixtures on the acoustic (spike screen → Fixtures; checklist in `internal/phase0-listening-spike-notes.md`): six open strings, frets 0–5 on every string, v1 chords, near-misses (muted string, wrong chord, sloppy change), with and without TV noise
- [x] Metronome bleed test (noise click + detector blanking) — built; run on device
- [x] Latency measurement (click round trip) — built; run on device. Calibration offset storage: Phase 1
- [x] Write results to `internal/phase0-listening-spike-notes.md`
- [ ] Fixture-driven tests: replay recorded WAVs with expected labels; retune thresholds
- [ ] **Go / no-go:** ≥ 95 % notes, ≥ 90 % chords with ≤ 5 % false "right", < 100 ms feedback. If chords miss, Phase 1 ships notes first

## Phase 1 — MVP

- [x] App shell: `AppModel`, `RootView`, tab bar (Today, Learn, Practice, Tuner, Progress) + Settings
- [x] Onboarding: welcome → mic permission → add guitar → where to start (never played / benchmark / already play)
- [x] Guitars: `Guitar` model (saved in `PracticeData`), Listen-to-my-guitar flow, known-tuning recogniser, tuned-to-itself handling, `GuitarSwitcher`, per-guitar calibration (room level, click latency)
- [x] Tuner
- [x] Free play (notes and chord names on the fretboard)
- [x] Fretboard, chord diagram and tab views (left-handed mirroring)
- [x] Demo tones ("Hear it", Karplus–Strong); grading ignores the speaker while it plays
- [x] `LessonEngine` (PianoMaster's `TimingGrade` windows; right / close / wrong; notes, melodies, chords, chord changes, strum patterns, tune-up) + `LessonListener` glue, metronome with count-in and click blanking
- [x] Meet Your Guitar experiences 1–9
- [x] First Notes track
- [x] Open Chords track (Em, Am, E, A, D, G, C, Dm, F) and chord-change drills
- [x] Basic Strumming track (on-beat, then D D U U D U)
- [x] Placement benchmark Levels 0–7, "I haven't learned this yet", "I already play", retake rules
- [x] Streak, daily goal, daily reminder, Progress basics (minutes, accuracy, chord changes per minute)
- [x] Simulator: scripted synth guitar plays each lesson (with occasional slips) so every screen works without a guitar
- [x] Tests: every lesson and placement level played end to end through the engine by the synth; engine, placement, streak, unlock rules
- [ ] Fixture tests on Dan's real recordings (blocked on Phase 0 recordings)

## Phase 2 — Strokes, trouble spots, songs, games, richer Progress

- [x] Strum direction (`StrokeDetector`: per-string rise order via Goertzel on strings no other string's harmonics cover). Synth: 100 % at 60 ms strums, 98 % at 40 ms, 80 % at 20 ms; unreliable when strums ring into each other, so lesson hints are behind **Settings → Check strum direction (experimental)**, advisory only
- [x] Trouble spots from lesson mistakes, with a drill (Progress)
- [x] Songs track (public domain): Down in the Valley, Amazing Grace, Oh! Susanna, When the Saints (melody + chords), House of the Rising Sun, Greensleeves
- [x] Games: note finder, chord-change speed runs (60 s, best scores)
- [x] Today's session: warm-up tune-up → next lesson → trouble spots → a song
- [x] Richer Progress: per-guitar filter, 12-week practice calendar, records, chord misses, game bests
- [x] Saved data decodes tolerantly (older files load after new fields are added)
- [ ] Tune stroke detection on real strums (fixtures)

## Phase 3 — Scales, tabs, tunings, household, iCloud, Siri, iPad, App Store

- [x] Scales track: C and G major, E minor pentatonic, A minor pentatonic box 1
- [x] Tab import: paste plain-text tab → play-along melody (`TabParser`), saved per person
- [x] Alternate tunings: `ChordVoicer` finds open-position shapes for drop/open tunings (diagrams, grading and the synth follow); half-step-down reads like a capo; note and melody positions move to the guitar's tuning and capo
- [x] Octave slips (heard an octave down over a ringing note) count as right
- [x] Household: up to 6 people, each with their own practice file (Settings → People)
- [x] iCloud sync for the device owner (`PracticeMerge` + CloudKit, opt-in; off for free teams via `Config/Local.xcconfig`)
- [x] Siri / Shortcuts: today's session, next lesson, tuner, note finder
- [x] iPad: sidebar-adaptable tabs, readable-width screens
- [x] App Store: icon, version 1.0, Release drops Files sharing, listing / privacy policy / checklist, `scripts/testflight.sh`
- [ ] Dan: App Store Connect record, TestFlight run with a real guitar

## Phase 4 — Apple Watch metronome, Live Activity, backing tracks

- [x] Apple Watch app (`GuitarMasterWatch`): haptic metronome, stronger tap on beat 1, tempo on the Digital Crown; follows the iPhone metronome and lesson count-ins over WatchConnectivity (`MetronomeCommand` / `MetronomeClock` in `Shared/`)
- [x] Live Activity (`GuitarMasterWidgets`): lesson timer, step and target on the Lock Screen and in the Dynamic Island
- [x] Backing tracks: synthesised bass and drums (`BackingTrack`), a Backing tracks screen to jam with (looped progressions, chords in time), and an opt-in band under timed chord steps with headphones
- [x] Settings → Play along: Lock Screen timer, watch taps, backing band
- [ ] Dan: try the watch taps on a real watch (no watchOS simulator runtime on this Mac); check the Live Activity on device

