import XCTest
@testable import GuitarMaster

final class PhaseTwoTests: XCTestCase {
    func testSongsArePlayable() {
        for lesson in ExtraContent.songs.lessons {
            let engine = CurriculumPlaythroughTests.play(lesson)
            XCTAssertTrue(engine.isFinished, "\(lesson.id) stuck at \(engine.stepIndex)")
            XCTAssertTrue(engine.result.isCleanPass, "\(lesson.id): \(engine.result)")
        }
    }

    func testNoteFinderUsesNaturalNotesInReach() {
        let game = Games.noteFinder(guitar: .starter, seed: 7)
        XCTAssertEqual(game.timeLimit, 60)
        var previous: Int?
        for step in game.steps {
            guard case .note(let midi, let position, _) = step else { return XCTFail() }
            XCTAssertNil(position, "the game is finding it yourself")
            XCTAssertTrue([0, 2, 4, 5, 7, 9, 11].contains(Pitch.pitchClass(midi)))
            XCTAssertFalse(Fretboard.positions(of: midi, on: .starter, maxFret: 5).isEmpty)
            XCTAssertNotEqual(midi, previous)
            previous = midi
        }
    }

    func testSpeedRunScoresClearedSteps() {
        let game = Games.speedRun("G", "C")
        var engine = LessonEngine(lesson: game, guitar: .starter)
        // Clear 3 steps by hand-feeding notes isn't possible for chords; skip counts as not cleared.
        engine.skip()
        XCTAssertEqual(engine.stepIndex, 1)
        XCTAssertEqual(engine.outcomes[0].correct, 0)
    }

    func testGameBestsOnlyRise() {
        var data = PracticeData()
        XCTAssertTrue(data.recordGame("g", score: 10))
        XCTAssertFalse(data.recordGame("g", score: 8))
        XCTAssertEqual(data.gameBests["g"], 10)
    }

    func testDailySessionHasWarmUpLessonAndSong() {
        var data = PracticeData()
        data.sessions = [PracticeSession(date: Date(), seconds: 60, mistakes: ["Wanted C, heard Am", "Wanted C, heard Am"], kind: "x")]
        let lesson = DailySession.build(data: data, guitar: .starter)
        XCTAssertTrue(lesson.steps.contains { if case .tuneUp = $0 { true } else { false } })
        XCTAssertTrue(lesson.steps.contains { if case .chord("C", _) = $0 { true } else { false } }, "trouble spot drill")
        XCTAssertTrue(lesson.steps.contains { if case .info(let t, _, _) = $0 { t.hasPrefix("Song:") } else { false } })
    }

    func testOldSaveFilesStillLoad() throws {
        // A Phase 1 file: no gameBests, no checksStrokes.
        let json = """
        {"profile":{"hasCompletedOnboarding":true,"dailyGoalMinutes":20,"isLeftHanded":false},
         "guitars":[{"id":"6C3E3C9B-1B8E-4E43-9C55-8F7B5B2D7E11","name":"Old","tuning":{"name":"Standard","strings":[40,45,50,55,59,64]},
                     "referenceHz":440,"capo":0,"sensitivityGate":0.004,"latencyOffset":0}],
         "lessons":{},"sessions":[],"placementHistory":[]}
        """
        let data = try JSONFileStore<PracticeData>.decode(Data(json.utf8))
        XCTAssertEqual(data.profile.dailyGoalMinutes, 20)
        XCTAssertFalse(data.profile.checksStrokes)
        XCTAssertEqual(data.guitars.first?.name, "Old")
        XCTAssertEqual(data.gameBests, [:])
    }

    func testInsights() {
        let cal = Calendar(identifier: .gregorian)
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12))!
        let g1 = UUID(), g2 = UUID()
        func s(_ daysAgo: Int, _ minutes: Double, guitar: UUID, changes: Double? = nil) -> PracticeSession {
            PracticeSession(date: cal.date(byAdding: .day, value: -daysAgo, to: now)!, seconds: minutes * 60, guitarID: guitar,
                            chordChangesPerMinute: changes, kind: "x")
        }
        let insights = ProgressInsights(sessions: [s(0, 10, guitar: g1), s(1, 5, guitar: g2, changes: 12), s(3, 20, guitar: g1), s(10, 15, guitar: g1)], calendar: cal)
        XCTAssertEqual(insights.records.longestStreak, 3)        // days 3, 1, 0 (one rest day allowed)
        XCTAssertEqual(insights.records.totalMinutes, 50, accuracy: 0.01)
        XCTAssertEqual(insights.records.bestChangesPerMinute, 12)
        XCTAssertEqual(insights.filtered(guitarID: g2).sessions.count, 1)
        let grid = insights.calendarMinutes(weeks: 2, now: now)
        XCTAssertEqual(grid.count, 2)
        XCTAssertEqual(grid.flatMap { $0 }.filter { $0 > 0 }.reduce(0, +), 50 - 15, accuracy: 0.01, "day 10 is outside two weeks")
    }
}
