# Guitar Master preferences

Locked decisions only. Proposals and open questions live in [guitar-master-design.md](guitar-master-design.md).

- Visual design matches PianoMaster and Arizona Fit: native SwiftUI, SF Pro, system materials, HIG restraint, same accent. (2026-12-14)
- Repository mirrors the siblings' layout: `Config/*.xcconfig`, feature folders under `GuitarMaster/`, `docs/`, `plans/`, `internal/`. (2026-12-14)
- Input is the microphone: the app listens as you play and grades notes and chords live. (2026-12-14)
- Target instrument is an acoustic guitar heard through the iPhone's built-in mic; no interface or pickup assumed. (2026-12-14)
- Guitars are created by listening: pluck each open string and the app works out and saves the tuning. You can keep several guitars and switch between them; tuning, reference pitch, capo and listening calibration belong to the guitar, progress belongs to the person. (2026-12-14)
- Absolute beginners are supported through short hands-on "Meet Your Guitar" experiences. (2026-12-14)
- Skill level is set by an adaptive placement benchmark that starts super simple and gets harder, never by a self-reported level. (2026-12-14)
- Chord detection is in v1, with the Open Chords track, chord-change drills, basic strumming and the full benchmark (Levels 0–7). Fallback if the Phase 0 chord test misses its bar: ship notes first, chords right after. (2026-12-14)
- Audio is analysed on device in memory and never recorded or uploaded. (2026-12-14)

## Provisional defaults (2026-12-14, change any of these)

- Name "Guitar Master", bundle ID `com.danclayton.GuitarMaster` (check App Store availability first). (provisional)
- Daily goal default: 15 minutes. (provisional)
- Accent color: PianoMaster blue. (provisional)
- Persistence: JSON files on device, like the siblings; engine types are Codable. (provisional)
- iOS 17+, Xcode 16 synchronized folders. (provisional)
