# Phase 0 — listening spike notes

Status (2026-12-14): spike built and passing on **synthesised** guitar audio, in tests and in the simulator. **The go/no-go still needs Dan's acoustic** — see "Run it on the iPhone" below.

## What's built

| Piece | File | Notes |
| --- | --- | --- |
| Pitch | `Core/Music/Pitch.swift` | MIDI ↔ Hz, cents, names, parsing |
| Tunings + recogniser | `Core/Music/Tuning.swift` | Known tunings; six plucked strings → tuning, shared offset (guitar tuned to itself → reference Hz), suspicious strings (octave errors) |
| Chord shapes | `Core/Music/ChordShape.swift` | v1 open chords Em Am E A D G C Dm F |
| Spectrum | `Core/Listening/Spectrum.swift` | Hann + vDSP DFT power spectrum |
| Pitch detector | `Core/Listening/PitchDetector.swift` | McLeod (NSDF), 70–1400 Hz, clarity |
| Onsets | `Core/Listening/OnsetDetector.swift` | Spectral flux, adaptive threshold, loudness gate, energy must build over ~30 ms, 85 ms refractory |
| Stabiliser | `Core/Listening/NoteStabilizer.swift` | 3 frames to accept, 6 for an octave jump |
| Engine | `Core/Listening/ListeningEngine.swift` | 70 Hz high-pass → 2048/512 pitch frames, 8192 chord frames; `NoteEvent` with onset time; blanking for the app's own clicks; ringing previous note can't count as the next one |
| Chords | `Core/Listening/ChromaMatcher.swift`, `StrumCollector.swift` | Peak-based chroma, templates from shape + tuning, bass note, per-string "is it sounding?", judge (right / close / wrong) and free-play identify |
| Synth | `Core/Listening/GuitarSynth.swift` | Karplus–Strong plucks, strums, muted strings, clicks — tests, mock source, later demo tones |
| Audio session | `GuitarMaster/Listening/AudioSessionController.swift` | `.playAndRecord` + `.measurement` + `.defaultToSpeaker`; activated off the main thread |
| Sources | `GuitarMaster/Listening/AudioSources.swift` | Mic (+ click player + WAV recorder), mock, fixture replay |
| Spike screen | `GuitarMaster/Spike/` | Live note + cents, chord + verdict, timing, latency test, metronome bleed test, fixture recording / replay / share |

## Results so far (synthesised audio, 24 unit tests)

- Single notes: every string, frets 0–5 → 36/36 correct, onset within 30 ms, no octave errors (low strings synthesised with a weak fundamental).
- Pure tones E2–E6: within 5 cents. Weak-fundamental low E: reads E2, not E3.
- Legato melody (each note still ringing when the next starts): exact note sequence, no repeats.
- Re-plucking the same note: counted twice.
- Noise, silence, metronome clicks: no notes.
- Chords: every open chord accepted as itself; wrong chords accepted ≤ 5 % (test bar); G vs Em told apart; a muted G string in C reported as "close", naming the string.
- Free play names chords only when every string the shape needs is sounding: no false chords from ringing single strings (a single low note's overtones look like a major chord).
- Feedback delay in the simulator: 22–67 ms (re-plucks of the same note take one window longer).
- Analysis cost: 10 s of audio in < 0.1 s on a Mac.

## Tuned values (revisit with real recordings)

| Setting | Value | Where |
| --- | --- | --- |
| Loudness gate | −48 dB (0.004 RMS) | Spike slider / `ListeningEngine.Settings.gate` |
| Onset | flux > median × 1.5 + 0.02; RMS > 1.1 × RMS 3 hops ago; 8-hop refractory | `OnsetDetector` |
| Strum window | 120–300 ms after the onset | `StrumCollector` |
| Chord match | cosine ≥ 0.75, beat best wrong chord by 0.03 | `ChromaMatcher.Settings` |
| Free-play chord | ≥ 0.82, margin 0.05, no silent strings | `ChromaMatcher.Settings` |
| String sounding | spectral peak within ±30 cents, ≥ 2 × median magnitude | `ChromaMatcher.silentStrings` |
| Silent-string penalty | 0.08 per string | `ChromaMatcher.Settings` |

## Known limitations

- Every threshold above was set on synthetic strings. Real acoustic spectra (body resonance, weaker fundamentals, fret buzz, room) will move them.
- Single-note events are also emitted while strumming (lessons will know whether they expect notes or chords).
- Free-play chord naming is conservative: in the mock it names G and D but not C and Em (lessons, which know the expected chord, accept all nine).
- Up/down strokes aren't distinguished (Phase 2).
- The latency test assumes the click leaves the speaker at `outputLatency + ioBufferDuration` after scheduling; check it against a recording.
- `UIFileSharingEnabled` is on so fixtures show in Files. Turn it off (or move recording behind a debug flag) before the App Store.

## Run it on the iPhone (the actual go/no-go)

1. Open `GuitarMaster.xcodeproj`, pick your iPhone, Run. Allow the microphone.
2. Phone on a stand or table 30–60 cm in front of the soundhole, quiet room.
3. **Level:** play a few notes, set the sensitivity gate just above the room's resting level (the tick on the meter).
4. **Notes:** play each open string, then frets 0–5 on each string. Note any wrong or repeated notes in the list.
5. **Chords:** pick "Expect G" (etc.), strum once and let it ring. Try each v1 chord, then near-misses: mute one string, play the wrong chord.
6. **Latency:** "Measure latency (5 clicks)", stay quiet. Write down the median.
7. **Metronome bleed:** start the metronome without playing, both with and without "Ignore the click". False notes should be 0 with it on.
8. **Fixtures:** record each label in the Record picker (open strings, each string frets 0–5, each chord, near-misses, strumming, TV noise, silence). Share them from the Fixtures list (or Files → On My iPhone → Guitar Master → Fixtures) and commit them to `GuitarMasterTests/Fixtures/`.

Bar: ≥ 95 % notes right, ≥ 90 % chords right with ≤ 5 % wrong chords marked right, feedback < 100 ms. If chords miss, Phase 1 ships notes first.

## Next

- Fixture-driven tests: replay the recorded WAVs through the engine with expected labels; tune the thresholds above against them.
- Then Phase 1 (plan).
