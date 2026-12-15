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

- [ ] App shell: `AppModel`, `RootView`, tab bar (Today, Learn, Practice, Tuner, Progress) + Settings
- [ ] Onboarding: welcome → mic permission → add guitar → placement benchmark → Today
- [ ] Guitars: `Guitar` model, `GuitarStore`, Listen-to-my-guitar flow, known-tuning recogniser, tuned-to-itself handling, `GuitarSwitcher`, per-guitar calibration
- [ ] Tuner
- [ ] Free play (notes and chord names on the fretboard)
- [ ] Fretboard, chord diagram and tab views (left-handed mirroring)
- [ ] `PluckSynth` (Karplus–Strong) demo tones; grading pauses while it plays
- [ ] Port `PracticeEngine`, `TimingGrade`, `PracticeScoring`, `Metronome` from PianoMaster; add "close" result and chord/onset events
- [ ] Meet Your Guitar experiences 1–9
- [ ] First Notes track
- [ ] Open Chords track (Em, Am, E, A, D, G, C, Dm, F) and chord-change drills
- [ ] Basic Strumming track (on-beat, then D D U U D U)
- [ ] Placement benchmark Levels 0–7, "I haven't learned this yet", "I already play", retake rules
- [ ] Streak, daily goal, Progress basics (minutes, accuracy, chord changes per minute)
- [ ] Unit tests on fixtures for detector, matcher, stabilizer, benchmark placement

## Phase 2+

See the design doc §7.
