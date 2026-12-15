import XCTest
@testable import GuitarMaster

final class PhaseThreeTests: XCTestCase {
    func testScalesArePlayable() {
        for lesson in PhaseThreeContent.scales.lessons {
            let engine = CurriculumPlaythroughTests.play(lesson)
            XCTAssertTrue(engine.result.isCleanPass, "\(lesson.id): \(engine.result)")
        }
    }

    func testScalesHaveTheRightNotes() {
        let c = PhaseThreeContent.cMajor.map { Pitch.pitchClass(Tuning.standard.strings[$0.0] + $0.1) }
        XCTAssertEqual(c, [0, 2, 4, 5, 7, 9, 11, 0])
        let pent = Set(PhaseThreeContent.aMinorPent.map { Pitch.pitchClass(Tuning.standard.strings[$0.0] + $0.1) })
        XCTAssertEqual(pent, [9, 0, 2, 4, 7])
    }

    func testVoicerKeepsStandardShapes() {
        XCTAssertEqual(ChordShape.named("G", on: .standard), .g)
    }

    func testVoicerFindsShapesInOtherTunings() {
        for tuning in Tuning.known where tuning != .standard {
            for chord in ChordShape.openChords {
                guard let shape = ChordShape.named(chord.name, on: tuning) else {
                    XCTFail("no \(chord.name) in \(tuning.name)"); continue
                }
                if tuning.uniformShift != nil {
                    XCTAssertEqual(shape, chord, "shifted tunings use the familiar shapes"); continue
                }
                XCTAssertEqual(shape.pitchClasses(on: tuning), chord.pitchClasses(on: .standard), "\(chord.name) in \(tuning.name)")
                if tuning == .dropD {
                    XCTAssertEqual(shape.bassPitchClass(on: tuning), chord.bassPitchClass(on: .standard), "\(chord.name) in \(tuning.name): \(shape.frets)")
                }
            }
        }
        // Drop D: D chord uses the low string now.
        XCTAssertEqual(ChordShape.named("D", on: .dropD)?.frets.first, 0)
    }

    func testChordLessonsPlayableInDropDAndOpenG() {
        for tuning in [Tuning.dropD, .openG, .halfStepDown] {
            var guitar = Guitar.starter
            guitar.tuning = tuning
            for id in ["chord-em", "chord-g", "chord-d", "change-g-c", "strum-folk-prog"] {
                let lesson = Curriculum.lesson(id: id)!
                let engine = CurriculumPlaythroughTests.play(lesson.adapted(to: guitar), guitar: guitar)
                XCTAssertTrue(engine.result.isCleanPass, "\(id) in \(tuning.name): \(engine.result)")
            }
        }
    }

    func testAdaptedPositionsFollowTheTuning() {
        var guitar = Guitar.starter
        guitar.tuning = .dropD
        let lesson = Lesson(id: "x", title: "", summary: "", steps: [.note(midi: 40, position: FretPosition(string: 0, fret: 0), prompt: nil)])
        guard case .note(_, let p?, _) = lesson.adapted(to: guitar).steps[0] else { return XCTFail() }
        XCTAssertEqual(p, FretPosition(string: 0, fret: 2), "low E is the 2nd fret in drop D")
    }

    func testTabParser() {
        let tab = """
        Intro:
        e|-----------------0---|
        B|-------------1-------|
        G|---------0-----------|
        D|-----2---------------|
        A|-3-------------------|
        E|---------------------|

        e|-3-------|
        B|---------|
        G|---------|
        D|---------|
        A|---------|
        E|---------|
        """
        let result = TabParser.parse(tab)
        XCTAssertEqual(result?.staves, 2)
        XCTAssertEqual(result?.notes.map(\.midi), [48, 52, 55, 60, 64, 67])
        XCTAssertEqual(result?.notes.map(\.beat), [0, 1, 2, 3, 4, 6], "even spacing is one beat each; trailing dashes rest")
        XCTAssertEqual(result?.notes.first?.position, FretPosition(string: 1, fret: 3))
    }

    func testTabParserTwoDigitFretsAndChords() {
        let tab = """
        e|--12--0--|
        B|-----1---|
        G|-----0---|
        D|--------|
        A|--------|
        E|--------|
        """
        let notes = TabParser.parse(tab)?.notes
        XCTAssertEqual(notes?.map(\.midi), [76, 64], "12th fret is one note; a chord's melody is its top note")
    }

    func testTabParserRejectsProse() {
        XCTAssertNil(TabParser.parse("Just some words\nand more | words"))
    }

    func testImportedTabIsPlayable() {
        let tab = "e|-0-1-3-1-0-----|\nB|-----------3-1-|\nG|---------------|\nD|---------------|\nA|---------------|\nE|---------------|"
        let notes = TabParser.parse(tab)!.notes
        let engine = CurriculumPlaythroughTests.play(TabParser.lesson(title: "t", notes: notes, bpm: 80))
        XCTAssertTrue(engine.result.isCleanPass, "\(engine.result)")
    }
}


final class HouseholdAndSyncTests: XCTestCase {
    func testHousehold() {
        var h = Household()
        XCTAssertTrue(h.active.isOwner)
        XCTAssertEqual(Household.practiceFileName(for: h.active), "practice.json", "the owner keeps the original file")
        let kid = h.add(name: "  Sam Lee ")!
        XCTAssertEqual(kid.name, "Sam Lee")
        XCTAssertEqual(kid.initials, "SL")
        XCTAssertNil(h.add(name: "   "))
        h.activate(id: kid.id)
        XCTAssertEqual(h.active, kid)
        XCTAssertNotEqual(Household.practiceFileName(for: kid), "practice.json")
        XCTAssertNil(h.remove(id: HouseholdMember.ownerID), "the owner stays")
        XCTAssertEqual(h.remove(id: kid.id), kid)
        XCTAssertTrue(h.active.isOwner)
        for i in 0..<10 { h.add(name: "P\(i)") }
        XCTAssertEqual(h.members.count, Household.maxMembers)
    }

    private func sample() -> (PracticeData, PracticeData) {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var a = PracticeData()
        var b = PracticeData()
        a.sessions = [PracticeSession(date: t0, seconds: 60, kind: "a")]
        b.sessions = [PracticeSession(date: t0.addingTimeInterval(60), seconds: 30, kind: "b")]
        a.lessons["x"] = LessonProgress(attempts: 2, completed: false, bestPitch: 0.6, bestTiming: nil, lastPlayed: t0)
        b.lessons["x"] = LessonProgress(attempts: 1, completed: true, bestPitch: 0.9, bestTiming: 0.7, lastPlayed: t0.addingTimeInterval(9))
        var g = Guitar.starter
        g.updatedAt = t0
        a.guitars = [g]
        var renamed = g
        renamed.name = "Martin"
        renamed.updatedAt = t0.addingTimeInterval(5)
        var other = Guitar(name: "Old")
        other.updatedAt = t0
        b.guitars = [renamed, other]
        a.deletedGuitarIDs = [other.id]
        a.gameBests = ["n": 5]
        b.gameBests = ["n": 9, "s": 3]
        a.profile.dailyGoalMinutes = 20
        a.profileUpdatedAt = t0
        b.profile.dailyGoalMinutes = 30
        b.profileUpdatedAt = t0.addingTimeInterval(1)
        b.placement = .level(3)
        let tab = TabParser.lesson(title: "t", notes: [MelodyNote(midi: 64, beat: 0, position: nil)], bpm: 60, id: "tab-1")
        b.importedTabs = [tab]
        a.deletedTabIDs = ["tab-1"]
        return (a, b)
    }

    func testMergeKeepsTheBestOfBoth() {
        let (a, b) = sample()
        let m = PracticeMerge.merge(local: a, remote: b)
        XCTAssertEqual(m.sessions.map(\.kind), ["a", "b"])
        XCTAssertEqual(m.lessons["x"]?.completed, true)
        XCTAssertEqual(m.lessons["x"]?.attempts, 2)
        XCTAssertEqual(m.lessons["x"]?.bestPitch, 0.9)
        XCTAssertEqual(m.guitars.map(\.name), ["Martin"], "newer edit wins; a deletion wins")
        XCTAssertEqual(m.gameBests, ["n": 9, "s": 3])
        XCTAssertEqual(m.profile.dailyGoalMinutes, 30)
        XCTAssertEqual(m.placement, .level(3))
        XCTAssertTrue(m.importedTabs.isEmpty, "deleted tab stays deleted")
    }

    func testMergeIsIdempotentAndSymmetricInContent() {
        let (a, b) = sample()
        let ab = PracticeMerge.merge(local: a, remote: b)
        XCTAssertEqual(PracticeMerge.merge(local: a, remote: ab), ab)
        XCTAssertEqual(PracticeMerge.merge(local: ab, remote: ab), ab)
        let ba = PracticeMerge.merge(local: b, remote: a)
        XCTAssertEqual(Set(ab.sessions.map(\.id)), Set(ba.sessions.map(\.id)))
        XCTAssertEqual(ab.lessons, ba.lessons)
        XCTAssertEqual(ab.gameBests, ba.gameBests)
        XCTAssertEqual(ab.profile, ba.profile)
    }

    @MainActor func testIntentRouterQueuesUntilTheAppIsReady() {
        IntentRouter.handler = nil
        IntentRouter.send(.tuner)
        var got: [IntentAction] = []
        IntentRouter.handler = { got.append($0) }
        IntentRouter.send(.noteFinder)
        XCTAssertEqual(got, [.tuner, .noteFinder])
        IntentRouter.handler = nil
    }
}
