# Guitar Master

Personal acoustic guitar coach for iPhone. The guitar is the instrument; the phone is the coach, tuner, chord/tab reader and practice log. It **listens through the microphone** and tells you, as you play, whether you hit the note or chord the lesson asked for. Native SwiftUI iOS app (iPhone + iPad), sibling to [PianoMaster](https://github.com/azweb76/piano-master) and [Arizona Fit](https://github.com/azweb76/fitness-master) with the same Apple-HIG design system.

**Status:** Design. No app code yet. Next: Phase 0 listening spike on a real iPhone.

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
