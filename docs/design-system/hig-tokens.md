# Guitar Master design system

Shared with PianoMaster and Arizona Fit: Apple-like / HIG restraint — Music / Fitness clarity, not neon gamification.

## Tokens
- Spacing: 4 / 8 / 12 / 16 / 24 / 32 (`DesignTokens`)
- Corner radius: 12 continuous
- Typography: SF Pro via system text styles + Dynamic Type; SF Pro Rounded for big numbers and note names (tuner, current note, BPM)
- Colors: semantic system colors; accent (same blue as PianoMaster) used sparingly; right / close / wrong = green / orange / red
- Materials: `.thinMaterial` / `.regularMaterial` for chips, cards, bars; `.gmCard()` for grouped cards
- Icons: SF Symbols only (`guitars`, `music.note`, `metronome`, `tuningfork`, `waveform`)
- Charts: Swift Charts, system colors, no 3D or gradients

## Fretboard, chord diagrams, tab
- Drawn with SwiftUI shapes in system colors; strings and frets in `.secondary`, targets in accent, results in green / orange / red
- Finger numbers in SF Pro Rounded inside filled circles; open / muted strings as ○ / ✕ above the nut
- Left-handed mode mirrors the fretboard and diagrams

## Listening screens
- Lesson screen stays calm: one target, one big note or chord name, one fretboard, one primary action
- Metronome and next-up live in a bottom bar on `.regularMaterial`
- Both hands are on the guitar: lessons advance by playing, not tapping; any tap target is large
- A small live input-level indicator shows the app can hear you; never a busy waveform

## Do / Don't
- Do: large titles, tab bar, grouped lists, portrait + landscape, calm one-line feedback ("Nice — that was a clean G")
- Don't: neon, purple glow, confetti, badge/sticker clutter, stock-photo hero images, portrait lock, the word "failed"
