import XCTest
@testable import GuitarMaster

/// Lessons, placement, progress and streaks. Lesson runs go through the real listening engine
/// with synthesised playing, the same path the lesson screen uses.
final class PracticeTests: XCTestCase {
    let sr = 48_000.0

    private func run(_ lesson: Lesson, guitar: Guitar = .starter, audio: (inout Timeline, inout GuitarSynth) -> Void,
                     duration: Double, gridStart: Double? = nil, configure: ((LessonListener) -> Void)? = nil) -> (LessonEngine, [LessonFeedback]) {
        let listener = LessonListener(lesson: LessonEngine(lesson: lesson, guitar: guitar), sampleRate: sr)
        var feedback: [LessonFeedback] = []
        listener.onFeedback = { feedback.append($0) }
        configure?(listener)
        if let gridStart { listener.update { $0.startGrid(at: gridStart) } }
        var timeline = Timeline(sampleRate: sr, duration: duration)
        var synth = GuitarSynth(sampleRate: sr)
        audio(&timeline, &synth)
        listener.feed(timeline.samples)
        return (listener.lesson, feedback)
    }

    private func pluck(_ synth: inout GuitarSynth, _ midi: Int, length: Double = 0.9) -> [Float] {
        synth.pluck(frequency: Pitch.frequency(midi: Double(midi)), duration: length, fundamentalWeight: midi < 50 ? 0.4 : 1)
    }

    // MARK: Curriculum

    func testCurriculumIsWellFormed() {
        var ids = Set<String>()
        for lesson in Curriculum.orderedLessons {
            XCTAssertTrue(ids.insert(lesson.id).inserted, "duplicate \(lesson.id)")
            XCTAssertFalse(lesson.steps.isEmpty, lesson.id)
            for step in lesson.steps {
                switch step {
                case .note(let midi, let pos, _):
                    if let pos { XCTAssertEqual(Guitar.starter.midi(string: pos.string, fret: pos.fret), midi, "\(lesson.id) position") }
                case .melody(_, let notes, _):
                    for n in notes { if let pos = n.position { XCTAssertEqual(Guitar.starter.midi(string: pos.string, fret: pos.fret), n.midi, "\(lesson.id) \(Pitch.name(midi: n.midi))") } }
                case .chord(let name, _): XCTAssertNotNil(ChordShape.named(name), name)
                case .chordChanges(let chords, _, _, _), .strumming(_, let chords, _):
                    for c in chords { XCTAssertNotNil(ChordShape.named(c), c) }
                default: break
                }
            }
        }
        for level in Placement.levels {
            XCTAssertNotNil(Curriculum.lesson(id: level.placesAt), "placement \(level.id) → \(level.placesAt)")
        }
    }

    // MARK: Lessons through the engine

    func testOpenStringLessonPassesWhenPlayedRight() {
        let lesson = Curriculum.lesson(id: "meet-names")!
        let (engine, feedback) = run(lesson, audio: { tl, synth in
            for (i, midi) in Tuning.standard.strings.enumerated() { tl.add(pluck(&synth, midi), at: 0.3 + Double(i) * 1.0) }
        }, duration: 7, configure: { $0.update { $0.continueInfo() } })
        XCTAssertTrue(engine.isFinished, "stuck at step \(engine.stepIndex): \(feedback.map(\.message))")
        XCTAssertEqual(engine.result.pitchAccuracy, 1)
        XCTAssertTrue(engine.result.isCleanPass)
    }

    func testWrongNoteGetsAHintAndDoesNotAdvance() {
        let lesson = Lesson(id: "t", title: "t", summary: "", steps: [Curriculum.note("G4", string: 5, fret: 3)])
        let (engine, feedback) = run(lesson, audio: { tl, synth in
            tl.add(pluck(&synth, 65), at: 0.3)       // F4: one fret low
            tl.add(pluck(&synth, 67), at: 1.3)       // G4
        }, duration: 2.4)
        XCTAssertEqual(feedback.first?.grade, .wrong)
        XCTAssertEqual(feedback.first?.message, "Heard F — move up 2 frets")
        XCTAssertTrue(engine.isFinished)
        XCTAssertEqual(engine.result.pitchAccuracy, 0.5)
        XCTAssertEqual(engine.result.mistakes, ["Wanted G4, heard F4"])
    }

    func testMelodyInTimeScoresTiming() {
        let lesson = Curriculum.lesson(id: "notes-mary")!
        guard case .melody(_, let notes, let bpm) = lesson.steps[0] else { return XCTFail() }
        let beat = 60 / bpm
        let (engine, _) = run(lesson, audio: { tl, synth in
            for n in notes { tl.add(pluck(&synth, n.midi, length: 0.7), at: 0.4 + n.beat * beat) }
        }, duration: 0.4 + (notes.last!.beat + 2) * beat)
        XCTAssertTrue(engine.isFinished, "stopped at note \(engine.melodyIndex)")
        XCTAssertEqual(engine.result.pitchAccuracy, 1)
        XCTAssertGreaterThan(engine.result.timingScore ?? 0, 0.9)
    }

    func testMelodyOffTheBeatScoresLowerTiming() {
        let lesson = Curriculum.lesson(id: "notes-mary")!
        guard case .melody(_, let notes, let bpm) = lesson.steps[0] else { return XCTFail() }
        let beat = 60 / bpm
        let (engine, _) = run(lesson, audio: { tl, synth in
            // Every other note 300 ms late: each gap is 300 ms off.
            for (i, n) in notes.enumerated() { tl.add(pluck(&synth, n.midi, length: 0.7), at: 0.4 + n.beat * beat + (i % 2 == 1 ? 0.3 : 0)) }
        }, duration: 0.4 + (notes.last!.beat + 3) * beat)
        XCTAssertTrue(engine.isFinished)
        XCTAssertLessThan(engine.result.timingScore ?? 1, 0.8)
    }

    func testChordLessonPassesWithCleanStrums() {
        let lesson = Curriculum.lesson(id: "chord-em")!
        let (engine, feedback) = run(lesson, audio: { tl, synth in
            for i in 0..<4 { tl.add(synth.strum(ChordShape.named("Em")!), at: 0.3 + Double(i) * 1.6) }
        }, duration: 7)
        XCTAssertTrue(engine.isFinished, "\(feedback.map(\.message))")
        XCTAssertGreaterThanOrEqual(engine.result.pitchAccuracy, 0.8)
    }

    func testWrongChordIsNotAccepted() {
        let lesson = Lesson(id: "t", title: "t", summary: "", steps: [.chord(name: "G", prompt: nil)])
        let (engine, feedback) = run(lesson, audio: { tl, synth in
            tl.add(synth.strum(ChordShape.named("C")!), at: 0.3)
        }, duration: 2)
        XCTAssertFalse(engine.isFinished)
        XCTAssertEqual(feedback.first?.grade, .wrong)
    }

    func testChordChangesOnTime() {
        let lesson = Curriculum.changeLesson(["G", "C"], bpm: 60, beats: 2, bars: 1)
        let (engine, feedback) = run(lesson, audio: { tl, synth in
            for (i, name) in ["G", "G", "C", "C"].enumerated() {
                tl.add(synth.strum(ChordShape.named(name)!, duration: 0.95), at: 1.0 + Double(i))
            }
        }, duration: 6, gridStart: 1.0)
        XCTAssertTrue(engine.isFinished, "\(feedback.map(\.message))")
        let r = engine.result
        XCTAssertGreaterThanOrEqual(r.pitchAccuracy, 0.75)
        XCTAssertGreaterThan(r.timingScore ?? 0, 0.8)
        XCTAssertNotNil(r.chordChangesPerMinute)
    }

    func testMissedBeatsCountAgainstYou() {
        let lesson = Curriculum.changeLesson(["Em"], bpm: 60, beats: 4, bars: 1)
        let (engine, _) = run(lesson, audio: { tl, synth in
            tl.add(synth.strum(ChordShape.named("Em")!), at: 1.0)
        }, duration: 6, gridStart: 1.0)
        XCTAssertTrue(engine.isFinished)
        XCTAssertEqual(engine.result.pitchAccuracy, 0.25, accuracy: 0.01)
    }

    // MARK: Engine logic without audio

    func testLowStringOctaveUpIsAccepted() {
        var engine = LessonEngine(lesson: Lesson(id: "t", title: "", summary: "", steps: [Curriculum.note("E2", string: 0, fret: 0)]), guitar: .starter)
        let f = engine.handle(note: NoteEvent(midi: 52, cents: 0, clarity: 0.9, onsetTime: 0))
        XCTAssertEqual(f?.grade, .right)
        XCTAssertTrue(engine.isFinished)
    }

    func testTuneUpNeedsEveryString() {
        var engine = LessonEngine(lesson: Lesson(id: "t", title: "", summary: "", steps: [.tuneUp(toleranceCents: 10)]), guitar: .starter)
        for midi in Tuning.standard.strings.dropLast() {
            for _ in 0..<12 { _ = engine.handle(tunerMidi: midi, cents: 3) }
        }
        XCTAssertFalse(engine.isFinished)
        for _ in 0..<12 { _ = engine.handle(tunerMidi: 64, cents: 30) }
        XCTAssertFalse(engine.isFinished, "out of tune string counted")
        for _ in 0..<12 { _ = engine.handle(tunerMidi: 64, cents: -4) }
        XCTAssertTrue(engine.isFinished)
    }

    func testStrumPatternGradesSlots() {
        var engine = LessonEngine(lesson: Lesson(id: "t", title: "", summary: "", steps: [.strumming(pattern: .folk, chords: ["Em"], bpm: 60)]), guitar: .starter)
        engine.startGrid(at: 0)
        // Folk: D . D U . U D U, slots are 0.5 s at 60 bpm. Play it perfectly for both bars.
        for bar in 0..<2 {
            for (i, stroke) in StrumPattern.folk.slots.enumerated() where stroke != nil {
                _ = engine.handle(onset: Double(bar * 8 + i) * 0.5 + 0.01)
            }
        }
        XCTAssertEqual(engine.handle(onset: 1.0), nil, "slot 2 already graded")
        _ = engine.tick(now: 20)
        XCTAssertTrue(engine.isFinished)
        XCTAssertGreaterThan(engine.result.timingScore ?? 0, 0.9)
    }

    // MARK: Placement

    func testPlacementClimbsUntilStuck() {
        var run = Placement.Run()
        run.record(passed: true, score: 1)   // 0
        run.record(passed: true, score: 1)   // 1
        run.record(passed: true, score: 1)   // 2
        run.record(passed: false, score: 0.4) // 3, retry
        XCTAssertNil(run.placement)
        run.record(passed: false, score: 0.5)
        XCTAssertEqual(run.placement, .level(3))
        XCTAssertEqual(run.placement?.lessonID, "notes-e-string")
    }

    func testPlacementRetryCanPass() {
        var run = Placement.Run()
        run.record(passed: false, score: 0)
        run.record(passed: true, score: 1)
        XCTAssertEqual(run.level, 1)
        XCTAssertNil(run.placement)
    }

    func testExperiencedPlayerStepsDown() {
        var run = Placement.Run.experienced
        run.record(passed: false, score: 0)  // 4
        run.record(passed: false, score: 0)  // 3
        run.record(passed: true, score: 1)   // 2 → climb to 3
        XCTAssertEqual(run.mode, .climbing)
        XCTAssertEqual(run.level, 3)
        run.notYet()
        XCTAssertEqual(run.placement, .level(3))
    }

    func testPassingEverythingPlacesAtTop() {
        var run = Placement.Run()
        for _ in Placement.levels { run.record(passed: true, score: 1) }
        XCTAssertEqual(run.placement, .top)
    }

    func testRetakeCanOnlyRaisePlacement() {
        var data = PracticeData()
        data.applyPlacement(.level(5))
        data.applyPlacement(.level(2))
        XCTAssertEqual(data.placement, .level(5))
        data.applyPlacement(.level(2), allowLowering: true)
        XCTAssertEqual(data.placement, .level(2))
        XCTAssertEqual(data.placementHistory.count, 3)
    }

    // MARK: Progress

    func testNextLessonAndUnlocking() {
        var data = PracticeData()
        XCTAssertEqual(data.nextLesson?.id, "meet-hello")
        data.applyPlacement(.level(4))     // notes-ode
        XCTAssertEqual(data.nextLesson?.id, "notes-ode")
        XCTAssertTrue(data.isUnlocked(Curriculum.lesson(id: "notes-e-string")!))
        XCTAssertFalse(data.isUnlocked(Curriculum.lesson(id: "notes-mary")!))
        data.record(LessonResult(lessonID: "notes-ode", pitchAccuracy: 0.9, timingScore: 0.8, chordChangesPerMinute: nil, mistakes: []), seconds: 120, guitarID: nil, kind: "Ode")
        XCTAssertTrue(data.isUnlocked(Curriculum.lesson(id: "notes-mary")!))
        XCTAssertEqual(data.nextLesson?.id, "notes-mary")
    }

    func testFailedAttemptDoesNotComplete() {
        var data = PracticeData()
        let first = data.record(LessonResult(lessonID: "chord-em", pitchAccuracy: 0.5, timingScore: nil, chordChangesPerMinute: nil, mistakes: []), seconds: 60, guitarID: nil, kind: "Em")
        XCTAssertFalse(first)
        XCTAssertEqual(data.lessons["chord-em"]?.completed, false)
        XCTAssertEqual(data.lessons["chord-em"]?.attempts, 1)
    }

    func testStreakAllowsOneRestDay() {
        let cal = Calendar(identifier: .gregorian)
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 18))!
        func day(_ offset: Int) -> PracticeSession {
            PracticeSession(date: cal.date(byAdding: .day, value: -offset, to: now)!, seconds: 600, kind: "x")
        }
        XCTAssertEqual(PracticeStats(sessions: [day(0), day(1), day(3), day(4)], calendar: cal).streak(now: now), 4)
        XCTAssertEqual(PracticeStats(sessions: [day(0), day(3)], calendar: cal).streak(now: now), 1)
        XCTAssertEqual(PracticeStats(sessions: [day(1), day(2)], calendar: cal).streak(now: now), 2, "today not played yet")
        XCTAssertEqual(PracticeStats(sessions: [day(3)], calendar: cal).streak(now: now), 0)
        XCTAssertEqual(PracticeStats(sessions: [day(0), day(0)], calendar: cal).goalDays(goalMinutes: 15, days: 7, now: now), 1)
    }

    func testDataRoundTripsThroughJSON() throws {
        var data = PracticeData()
        data.guitars = [Guitar(name: "Taylor", tuning: .dadgad, referenceHz: 432, capo: 2)]
        data.activeGuitarID = data.guitars[0].id
        let date = Date(timeIntervalSince1970: 1_800_000_000)   // JSON dates are whole seconds
        data.applyPlacement(.top, date: date)
        data.record(LessonResult(lessonID: "chord-g", pitchAccuracy: 1, timingScore: nil, chordChangesPerMinute: nil, mistakes: []), seconds: 30, guitarID: nil, date: date, kind: "G")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gm-\(UUID()).json")
        let store = JSONFileStore<PracticeData>(url: url)
        try store.save(data)
        XCTAssertEqual(try store.load(), data)
        try store.delete()
        XCTAssertEqual(data.activeGuitar?.tuningSummary, "DADGAD · capo 2 · A = 432 Hz")
    }
}

/// Every lesson in the curriculum, played cleanly by the synth guitar, through the real engine.
final class CurriculumPlaythroughTests: XCTestCase {
    let sr = 48_000.0

    /// Plays a lesson step by step; returns the finished engine (or the stuck one).
    static func play(_ lesson: Lesson, guitar: Guitar = .starter, slip: Double = 0, sampleRate sr: Double = 48_000) -> LessonEngine {
        let listener = LessonListener(lesson: LessonEngine(lesson: lesson, guitar: guitar), sampleRate: sr)
        var performer = Performer(guitar: guitar, slip: slip, seed: 4)
        var time = 0.0
        var guardSteps = 0
        while !listener.lesson.isFinished, guardSteps < lesson.steps.count * 3 {
            guardSteps += 1
            guard let step = listener.lesson.currentStep else { break }
            if case .info = step { listener.update { $0.continueInfo() }; continue }
            let index = listener.lesson.stepIndex
            var start = time
            if step.isTimed {
                start = time + 1
                listener.update { $0.startGrid(at: start) }
            }
            let clips = performer.clips(for: step, delay: 0.5)
            let end = (clips.map { $0.offset + Double($0.samples.count) / sr }.max() ?? 1) + 3
            var timeline = Timeline(sampleRate: sr, duration: start - time + end)
            for clip in clips { timeline.add(clip.samples, at: start - time + clip.offset) }
            // Feed in chunks; stop once the step moves on (what follows is the next step's job).
            var i = 0
            let samples = timeline.samples
            while i < samples.count, listener.lesson.stepIndex == index {
                let j = min(samples.count, i + 512)
                listener.feed(Array(samples[i..<j]))
                i = j
            }
            time += Double(i) / sr
            if listener.lesson.stepIndex == index { break }   // stuck
        }
        return listener.lesson
    }

    func testEveryLessonCanBePassed() {
        for lesson in Curriculum.orderedLessons {
            let engine = Self.play(lesson)
            XCTAssertTrue(engine.isFinished, "\(lesson.id) stuck at step \(engine.stepIndex): \(String(describing: engine.currentStep))")
            if engine.isFinished {
                XCTAssertTrue(engine.result.isCleanPass, "\(lesson.id): pitch \(engine.result.pitchAccuracy), timing \(engine.result.timingScore ?? -1), \(engine.result.mistakes)")
            }
        }
    }

    func testEveryPlacementLevelCanBePassed() {
        for level in Placement.levels {
            let engine = Self.play(level.lesson)
            XCTAssertTrue(engine.isFinished, "level \(level.id) stuck at \(engine.stepIndex)")
            XCTAssertTrue(Placement.passed(engine.result, level: level), "level \(level.id): \(engine.result)")
        }
    }

    func testSlipsAreCaughtButStillFinish() {
        let lesson = Curriculum.lesson(id: "notes-top-mix")!
        let engine = Self.play(lesson, slip: 0.5)
        XCTAssertTrue(engine.isFinished)
        XCTAssertLessThan(engine.result.pitchAccuracy, 1)
        XCTAssertFalse(engine.result.mistakes.isEmpty)
    }

    func testCapoAndDropDGuitar() {
        var guitar = Guitar(name: "Drop D capo 2", tuning: .dropD)
        guitar.capo = 2
        // Chords are shapes: with a capo they sound two semitones up, and the judge knows.
        let engine = Self.play(Curriculum.lesson(id: "chord-d")!, guitar: guitar)
        XCTAssertTrue(engine.isFinished)
    }

    func testTroubleSpotsFromMistakes() {
        let now = Date()
        let sessions = [
            PracticeSession(date: now, seconds: 60, mistakes: ["Wanted G4, heard F4", "Wanted G4, heard F♯4", "Wanted C, heard Am", "Wanted C, heard Am", "Wanted E4, heard F4"], kind: "x"),
            PracticeSession(date: now.addingTimeInterval(-40 * 86_400), seconds: 60, mistakes: ["Wanted D, heard Dm", "Wanted D, heard Dm"], kind: "old"),
        ]
        let spots = TroubleSpots.spots(from: sessions, now: now)
        XCTAssertEqual(spots.map(\.title), ["C chord", "G4"])
        XCTAssertEqual(spots.first?.usuallyHeard, "Am")
        let drill = TroubleSpots.drill(for: spots, guitar: .starter)
        XCTAssertEqual(drill?.steps.count, 6)
    }
}
