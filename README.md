# Guitar Master

Personal acoustic guitar coach for iPhone. The guitar is the instrument; the phone is the coach, tuner, chord/tab reader and practice log. It **listens through the microphone** and tells you, as you play, whether you hit the note or chord the lesson asked for. Native SwiftUI iOS app (iPhone + iPad), sibling to [PianoMaster](https://github.com/azweb76/piano-master) and [Arizona Fit](https://github.com/azweb76/fitness-master) with the same Apple-HIG design system.

**Status:** Phases 1–4 built: onboarding, add/switch guitars by listening, tuner, free play, six tracks (Meet Your Guitar, First Notes, Open Chords, Strumming, Songs, Scales), live-graded lessons, placement benchmark, games, trouble spots, daily sessions, tab import, alternate tunings, household profiles, iCloud sync, Siri and iPad layout, an Apple Watch haptic metronome, a lesson Live Activity, backing tracks, streak and progress. Release steps: [docs/app-store/release-checklist.md](docs/app-store/release-checklist.md). All tested on synthesised guitar audio; thresholds still need tuning on a real acoustic ([spike notes](internal/phase0-listening-spike-notes.md)).

## Open in Xcode

1. Open `GuitarMaster.xcodeproj` with Xcode 16+ (synchronized folders: new files under `GuitarMaster/`, `Core/` and `GuitarMasterTests/` are picked up automatically)
2. Select an iPhone simulator or your iPhone
3. Run. In the simulator a synthesised guitar plays along: lessons play themselves (with the odd mistake), and tuner strings and Free play are tap-to-play. On an iPhone the app listens through the mic

Launch arguments: `-skipOnboarding` (straight to the tabs with a standard-tuned guitar), `-resetData`.

Signing uses team `672CH36BRP`; to use another team, create `Config/Local.xcconfig` (git-ignored) with `DEVELOPMENT_TEAM = <team ID>`.

## Tests

`GuitarMasterTests` (⌘U) drives the listening engine with synthesised plucks, strums, noise and clicks. `Core/` is pure Swift + Accelerate (no UIKit/AVFoundation).

## Phase map

| Phase | Scope |
| --- | --- |
| 0 | Scaffold, design tokens, listening spike: pitch + chord + onset detection, fixtures from a real acoustic guitar, latency and accuracy go/no-go |
| 1 | MVP: add/switch guitars by listening, Tuner, Free play, Meet Your Guitar (absolute beginners), First Notes, Open Chords, chord changes, basic strumming, adaptive placement benchmark, streak and daily goal |
| 2 | Up/down strokes, trouble spots, songs, games, richer Progress |
| 3 | Scales, tab import, alternate tunings + capo, household, iCloud, Siri, iPad layout, App Store packaging |
| 4 | Apple Watch haptic metronome, Live Activity, backing tracks |

## Docs

- [Product & technical design](docs/guitar-master-design.md) — vision, journeys, listening engine, benchmark, architecture, phases (**draft, open questions marked**)
- [Project preferences](docs/project-preferences.md) — locked product decisions
- [Implementation plan](plans/guitar-master.plan.md) — phased todos
- [Design system tokens](docs/design-system/hig-tokens.md)
- [Phase 0 listening spike notes](internal/phase0-listening-spike-notes.md) — what's built, results, tuned values, on-device checklist
