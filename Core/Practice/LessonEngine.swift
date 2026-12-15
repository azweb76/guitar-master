import Foundation

/// PianoMaster's timing grades, unchanged: full credit inside the window, falling to 0 at the match window.
enum TimingGrade {
    static let learnMs = 175.0
    static let practiceMs = 100.0
    static let challengeMs = 50.0

    static func matchWindowMs(windowMs: Double, tempoBPM: Double) -> Double {
        max(windowMs * 2, 0.5 * 60_000 / max(1, tempoBPM))
    }

    static func credit(deltaMs: Double, windowMs: Double, matchWindowMs: Double) -> Double {
        let off = abs(deltaMs)
        if off <= windowMs { return 1 }
        guard matchWindowMs > windowMs else { return 0 }
        return max(0, 1 - (off - windowMs) / (matchWindowMs - windowMs))
    }
}

typealias Grade = ChromaMatcher.Verdict

/// What the lesson screen shows after something was heard.
struct LessonFeedback: Equatable, Sendable {
    var grade: Grade
    var message: String
    /// The lesson moved to its next step.
    var advanced: Bool = false
}

/// How one step went.
struct StepOutcome: Codable, Hashable, Sendable {
    var attempts = 0
    var correct = 0
    var timingCredits: [Double] = []
    /// "Wanted G4, heard F♯4" / "Wanted C, heard Am" — feeds trouble spots.
    var mistakes: [String] = []
    var changesOnTime = 0
    var seconds: Double = 0
    var strokesChecked = 0
    var strokesRight = 0
}

/// A finished lesson's scores (PianoMaster's: pitch accuracy + timing; clean pass unlocks the next lesson).
struct LessonResult: Codable, Hashable, Sendable {
    var lessonID: String
    var pitchAccuracy: Double
    var timingScore: Double?
    var chordChangesPerMinute: Double?
    var mistakes: [String]
    /// Share of checked strums in the right direction (strumming lessons; advisory).
    var strokeAccuracy: Double? = nil
    /// Games: steps cleared before time ran out.
    var score: Int? = nil

    var isCleanPass: Bool { pitchAccuracy >= 0.8 && (timingScore ?? 1) >= 0.6 }
}

/// Runs a lesson against what the listener hears (design §5, PianoMaster's practice engine).
/// Pure: the lesson screen feeds it note events, strums, onsets, tuner readings and the clock.
struct LessonEngine: Sendable {
    let lesson: Lesson
    let guitar: Guitar
    var windowMs = TimingGrade.learnMs
    var chordSettings = ChromaMatcher.Settings()
    /// Strum-direction hints (experimental, off by default until tuned on real strums).
    var checksStrokes = false

    private(set) var stepIndex = 0
    private(set) var outcomes: [StepOutcome]

    // Untimed / melody state
    private(set) var melodyIndex = 0
    private var lastMelodyOnset: Double?
    // Grid state (chord changes, strumming)
    private(set) var gridStart: Double?
    private var gradedBeats: Set<Int> = []
    private var gradedSlots: Set<Int> = []
    private var lastBeatChord: [Int: Bool] = [:]
    // Tune-up state
    private(set) var tunedStrings: Set<Int> = []
    private var inTuneFrames: [Int: Int] = [:]
    private var stepStartedAt: Double?

    init(lesson: Lesson, guitar: Guitar) {
        self.lesson = lesson
        self.guitar = guitar
        outcomes = Array(repeating: StepOutcome(), count: lesson.steps.count)
    }

    var currentStep: LessonStep? { lesson.steps.indices.contains(stepIndex) ? lesson.steps[stepIndex] : nil }
    var isFinished: Bool { stepIndex >= lesson.steps.count }
    var progress: Double { lesson.steps.isEmpty ? 1 : Double(stepIndex) / Double(lesson.steps.count) }

    // MARK: Step control

    mutating func continueInfo() {
        guard case .info = currentStep else { return }
        advance()
    }

    /// Skip a step you can't do yet (counted as not correct).
    mutating func skip() {
        guard !isFinished else { return }
        outcomes[stepIndex].attempts = max(outcomes[stepIndex].attempts, 1)
        advance()
    }

    /// Timed steps start on the first beat after the count-in (engine clock).
    mutating func startGrid(at time: Double) {
        gridStart = time
        stepStartedAt = time
    }

    private mutating func advance() {
        stepIndex += 1
        melodyIndex = 0
        lastMelodyOnset = nil
        gridStart = nil
        gradedBeats = []
        gradedSlots = []
        lastBeatChord = [:]
        tunedStrings = []
        inTuneFrames = [:]
        stepStartedAt = nil
    }

    // MARK: Notes

    /// Is `heard` the pitch we asked for? Low strings may be heard an octave up (design §5.6): accept it.
    /// The detector's known octave slips count as right: a low string's strong 2nd harmonic reads an
    /// octave up, and a note heard over the previous one still ringing can read an octave down.
    private func matches(_ heard: Int, _ wanted: Int) -> Bool {
        heard == wanted || (wanted < 50 && heard == wanted + 12) || (wanted >= 50 && heard == wanted - 12)
    }

    mutating func handle(note event: NoteEvent) -> LessonFeedback? {
        guard let step = currentStep else { return nil }
        switch step {
        case .pluckAny:
            outcomes[stepIndex].attempts += 1
            outcomes[stepIndex].correct += 1
            advance()
            return LessonFeedback(grade: .right, message: "Heard it — \(Pitch.name(midi: event.midi, withOctave: false))", advanced: true)

        case .note(let midi, _, _):
            outcomes[stepIndex].attempts += 1
            guard matches(event.midi, midi) else {
                outcomes[stepIndex].mistakes.append("Wanted \(Pitch.name(midi: midi)), heard \(Pitch.name(midi: event.midi))")
                return LessonFeedback(grade: .wrong, message: hint(wanted: midi, heard: event.midi))
            }
            outcomes[stepIndex].correct += 1
            advance()
            if abs(event.cents) > 25 {
                return LessonFeedback(grade: .close, message: "Right note, a little \(event.cents > 0 ? "sharp" : "flat") — check your tuning", advanced: true)
            }
            return LessonFeedback(grade: .right, message: "Nice — that was \(Pitch.name(midi: midi, withOctave: false))", advanced: true)

        case .melody(_, let notes, let bpm):
            return handleMelody(event, notes: notes, bpm: bpm)

        default:
            return nil
        }
    }

    private func hint(wanted: Int, heard: Int) -> String {
        let diff = heard - wanted
        if abs(diff) == 12 { return "Right note name, wrong octave — check the string" }
        if abs(diff) <= 2 {
            return "Heard \(Pitch.name(midi: heard, withOctave: false)) — move \(diff > 0 ? "down" : "up") \(abs(diff)) fret\(abs(diff) == 1 ? "" : "s")"
        }
        return "Heard \(Pitch.name(midi: heard, withOctave: false)) — check the string"
    }

    private mutating func handleMelody(_ event: NoteEvent, notes: [MelodyNote], bpm: Double) -> LessonFeedback? {
        guard melodyIndex < notes.count else { return nil }
        let wanted = notes[melodyIndex]
        outcomes[stepIndex].attempts += 1
        guard matches(event.midi, wanted.midi) else {
            outcomes[stepIndex].mistakes.append("Wanted \(Pitch.name(midi: wanted.midi)), heard \(Pitch.name(midi: event.midi))")
            return LessonFeedback(grade: .wrong, message: hint(wanted: wanted.midi, heard: event.midi))
        }
        outcomes[stepIndex].correct += 1
        // Timing: each note against the gap from the previous one, so a pause doesn't ruin the rest.
        var grade: Grade = .right
        if let last = lastMelodyOnset, melodyIndex > 0 {
            let expected = (wanted.beat - notes[melodyIndex - 1].beat) * 60 / bpm
            let deltaMs = (event.onsetTime - last - expected) * 1000
            let credit = TimingGrade.credit(deltaMs: deltaMs, windowMs: windowMs,
                                            matchWindowMs: TimingGrade.matchWindowMs(windowMs: windowMs, tempoBPM: bpm))
            outcomes[stepIndex].timingCredits.append(credit)
            if credit < 0.5 { grade = .close }
        }
        lastMelodyOnset = event.onsetTime
        melodyIndex += 1
        if melodyIndex == notes.count {
            advance()
            return LessonFeedback(grade: grade, message: "That's the whole tune", advanced: true)
        }
        return LessonFeedback(grade: grade, message: grade == .right ? "On time" : "Right note — keep it steady")
    }

    // MARK: Chords

    /// A strum was heard (one per strum, from the strum collector).
    mutating func handle(strum observation: ChromaMatcher.Observation, onsetTime: Double) -> LessonFeedback? {
        guard let step = currentStep else { return nil }
        switch step {
        case .chord(let name, _):
            guard let shape = ChordShape.named(name, on: guitar.tuning) else { return nil }
            outcomes[stepIndex].attempts += 1
            let judgement = judge(observation, shape)
            switch judgement.verdict {
            case .right:
                outcomes[stepIndex].correct += 1
                advance()
                return LessonFeedback(grade: .right, message: "Clean \(name)", advanced: true)
            case .close:
                outcomes[stepIndex].correct += 1
                advance()
                return LessonFeedback(grade: .close, message: closeMessage(judgement), advanced: true)
            case .wrong:
                outcomes[stepIndex].mistakes.append("Wanted \(name), heard \(judgement.rival?.name ?? "something else")")
                return LessonFeedback(grade: .wrong, message: wrongChordMessage(name, judgement))
            }

        case .chordChanges(let chords, let beatsPerChord, _, let bpm):
            return handleGridChord(observation, onsetTime: onsetTime, bpm: bpm, slotsPerBeat: 1) { beat in
                chords[(beat / beatsPerChord) % chords.count]
            } isChange: { beat in
                beat > 0 && beat % beatsPerChord == 0 && chords.count > 1
            }

        case .strumming(_, let chords, let bpm):
            // Chords are checked on each bar's downbeat; the rhythm comes from onsets.
            return handleGridChord(observation, onsetTime: onsetTime, bpm: bpm, slotsPerBeat: 1, downbeatsOnly: true) { beat in
                chords[(beat / 4) % chords.count]
            } isChange: { beat in
                beat > 0 && beat % 4 == 0 && chords.count > 1
            }

        default:
            return nil
        }
    }

    private func judge(_ observation: ChromaMatcher.Observation, _ shape: ChordShape) -> ChromaMatcher.Judgement {
        let rivals = ChordShape.openChords.compactMap { ChordShape.named($0.name, on: guitar.tuning) }
        return ChromaMatcher.judge(observation, expected: shape, candidates: rivals, tuning: guitar.tuning, capo: guitar.capo, settings: chordSettings)
    }

    private func closeMessage(_ j: ChromaMatcher.Judgement) -> String {
        guard let s = j.silentStrings.first else { return "Almost — let every string ring" }
        return "Almost — the \(Fretboard.stringNumber(s).ordinal) string isn't ringing"
    }

    private func wrongChordMessage(_ name: String, _ j: ChromaMatcher.Judgement) -> String {
        if let rival = j.rival, rival.score > j.expectedScore { return "Sounds like \(rival.name) — check the diagram" }
        if !j.silentStrings.isEmpty { return "Not quite \(name) — some strings aren't ringing" }
        return "Not quite \(name) — press firmly, then strum again"
    }

    private mutating func handleGridChord(_ observation: ChromaMatcher.Observation, onsetTime: Double, bpm: Double,
                                          slotsPerBeat: Int, downbeatsOnly: Bool = false,
                                          chordAt: (Int) -> String, isChange: (Int) -> Bool) -> LessonFeedback? {
        guard let start = gridStart else { return nil }
        let beatDur = 60 / bpm
        let t = onsetTime - guitar.latencyOffset
        let beat = Int(((t - start) / beatDur).rounded())
        guard beat >= 0, beat < totalBeats else { return nil }
        // Strumming: only the strum on the downbeat carries the chord; the "and" before it
        // (exactly half a beat early) belongs to the previous bar.
        if downbeatsOnly && (beat % 4 != 0 || abs(t - start - Double(beat) * beatDur) > beatDur / 4) { return nil }
        guard !gradedBeats.contains(beat) else { return nil }
        gradedBeats.insert(beat)
        let name = chordAt(beat)
        guard let shape = ChordShape.named(name, on: guitar.tuning) else { return nil }
        outcomes[stepIndex].attempts += 1
        let j = judge(observation, shape)
        let deltaMs = (t - (start + Double(beat) * beatDur)) * 1000
        let credit = TimingGrade.credit(deltaMs: deltaMs, windowMs: windowMs, matchWindowMs: TimingGrade.matchWindowMs(windowMs: windowMs, tempoBPM: bpm))
        let rightChord = j.verdict != .wrong
        if rightChord {
            outcomes[stepIndex].correct += 1
            if !downbeatsOnly { outcomes[stepIndex].timingCredits.append(credit) }
            if isChange(beat) && credit >= 0.5 { outcomes[stepIndex].changesOnTime += 1 }
            return LessonFeedback(grade: credit >= 0.5 ? (j.verdict == .close ? .close : .right) : .close,
                                  message: credit >= 0.5 ? name : "\(name) — \(deltaMs > 0 ? "a little late" : "a little early")")
        }
        outcomes[stepIndex].mistakes.append("Wanted \(name), heard \(j.rival?.name ?? "something else")")
        return LessonFeedback(grade: .wrong, message: "Wanted \(name)")
    }

    // MARK: Rhythm

    /// A pluck/strum onset (engine clock), for strumming patterns.
    mutating func handle(onset time: Double) -> LessonFeedback? {
        guard case .strumming(let pattern, _, let bpm) = currentStep, let start = gridStart else { return nil }
        let slotDur = 60 / bpm / 2
        let t = time - guitar.latencyOffset
        let slot = Int(((t - start) / slotDur).rounded())
        guard slot >= 0, slot < totalBeats * 2, !gradedSlots.contains(slot) else { return nil }
        gradedSlots.insert(slot)
        let deltaMs = (t - (start + Double(slot) * slotDur)) * 1000
        // Eighth-note slots are close together: the window is a third of a slot at most.
        let window = min(windowMs, slotDur * 1000 / 3)
        let credit = TimingGrade.credit(deltaMs: deltaMs, windowMs: window, matchWindowMs: slotDur * 1000 / 2)
        if pattern.slots[slot % pattern.slots.count] != nil {
            outcomes[stepIndex].timingCredits.append(credit)
            return credit >= 0.5 ? nil : LessonFeedback(grade: .close, message: deltaMs > 0 ? "A little late" : "A little early")
        }
        outcomes[stepIndex].timingCredits.append(0)
        return LessonFeedback(grade: .wrong, message: "Extra strum — that one's a miss")
    }

    /// Strum direction heard for a strum (from `StrokeDetector`). Advisory: a wrong direction is
    /// "close" with a hint and is counted separately; it never fails the lesson.
    mutating func handle(stroke: StrumPattern.Stroke, confidence: Double, onsetTime: Double) -> LessonFeedback? {
        guard checksStrokes, case .strumming(let pattern, _, let bpm) = currentStep, let start = gridStart, confidence >= 0.75 else { return nil }
        let slotDur = 60 / bpm / 2
        let t = onsetTime - guitar.latencyOffset
        let slot = Int(((t - start) / slotDur).rounded())
        guard slot >= 0, slot < totalBeats * 2, abs(t - start - Double(slot) * slotDur) < slotDur / 3,
              let wanted = pattern.slots[slot % pattern.slots.count] else { return nil }
        outcomes[stepIndex].strokesChecked += 1
        if stroke == wanted {
            outcomes[stepIndex].strokesRight += 1
            return nil
        }
        return LessonFeedback(grade: .close, message: wanted == .down ? "That one's a downstroke" : "That one's an upstroke")
    }

    /// Beats in the current timed step.
    var totalBeats: Int {
        switch currentStep {
        case .chordChanges(_, _, let bars, _): bars * 4
        case .strumming(_, let chords, _): chords.count * 4 * 2   // each bar twice
        default: 0
        }
    }

    var currentBPM: Double? {
        switch currentStep {
        case .melody(_, _, let bpm), .chordChanges(_, _, _, let bpm), .strumming(_, _, let bpm): bpm
        default: nil
        }
    }

    /// Chord expected at a beat of the current grid step (for the screen).
    func chord(atBeat beat: Int) -> String? {
        switch currentStep {
        case .chordChanges(let chords, let beatsPerChord, _, _): chords[(max(0, beat) / beatsPerChord) % chords.count]
        case .strumming(_, let chords, _): chords[(max(0, beat) / 4) % chords.count]
        default: nil
        }
    }

    /// Clock tick: finishes grid steps once their last beat has passed. Unplayed beats and slots count as misses.
    mutating func tick(now: Double) -> LessonFeedback? {
        guard let start = gridStart, let bpm = currentBPM, totalBeats > 0 else { return nil }
        let end = start + Double(totalBeats) * 60 / bpm + 0.5
        guard now >= end else { return nil }
        switch currentStep {
        case .chordChanges:
            let missed = totalBeats - gradedBeats.count
            outcomes[stepIndex].attempts += missed
            outcomes[stepIndex].timingCredits += Array(repeating: 0, count: missed)
        case .strumming(let pattern, _, _):
            let downbeats = totalBeats / 4
            let missedChords = downbeats - gradedBeats.count
            outcomes[stepIndex].attempts += missedChords
            let expectedSlots = (0..<(totalBeats * 2)).filter { pattern.slots[$0 % pattern.slots.count] != nil }
            let missedSlots = expectedSlots.filter { !gradedSlots.contains($0) }.count
            outcomes[stepIndex].timingCredits += Array(repeating: 0, count: missedSlots)
        default: break
        }
        outcomes[stepIndex].seconds = now - start
        advance()
        return LessonFeedback(grade: .right, message: "Done", advanced: true)
    }

    // MARK: Tuning

    /// A tuner reading (every frame): a string counts as tuned after ~0.3 s within tolerance.
    mutating func handle(tunerMidi midi: Int, cents: Double) -> LessonFeedback? {
        guard case .tuneUp(let tolerance) = currentStep,
              let s = guitar.tuning.strings.firstIndex(where: { $0 + guitar.capo == midi }) else { return nil }
        if abs(cents) <= tolerance {
            inTuneFrames[s, default: 0] += 1
            if inTuneFrames[s]! >= 10, !tunedStrings.contains(s) {
                tunedStrings.insert(s)
                outcomes[stepIndex].attempts += 1
                outcomes[stepIndex].correct += 1
                if tunedStrings.count == guitar.tuning.strings.count {
                    advance()
                    return LessonFeedback(grade: .right, message: "All six strings in tune", advanced: true)
                }
                return LessonFeedback(grade: .right, message: "\(Fretboard.stringNumber(s).ordinal) string in tune")
            }
        } else {
            inTuneFrames[s] = 0
        }
        return nil
    }

    // MARK: Result

    var result: LessonResult {
        let graded = zip(lesson.steps, outcomes).filter { step, _ in
            if case .info = step { return false }
            return true
        }.map(\.1)
        let attempts = graded.reduce(0) { $0 + $1.attempts }
        let correct = graded.reduce(0) { $0 + $1.correct }
        let credits = graded.flatMap(\.timingCredits)
        let changeSteps = zip(lesson.steps, outcomes).filter { step, _ in
            if case .chordChanges = step { return true }
            return false
        }.map(\.1)
        let changes = changeSteps.reduce(0) { $0 + $1.changesOnTime }
        let minutes = changeSteps.reduce(0) { $0 + $1.seconds } / 60
        return LessonResult(
            lessonID: lesson.id,
            pitchAccuracy: attempts == 0 ? 1 : Double(correct) / Double(attempts),
            timingScore: credits.isEmpty ? nil : credits.reduce(0, +) / Double(credits.count),
            chordChangesPerMinute: minutes > 0 ? Double(changes) / minutes : nil,
            mistakes: graded.flatMap(\.mistakes),
            strokeAccuracy: {
                let checked = outcomes.reduce(0) { $0 + $1.strokesChecked }
                return checked >= 4 ? Double(outcomes.reduce(0) { $0 + $1.strokesRight }) / Double(checked) : nil
            }())
    }
}
