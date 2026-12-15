import Foundation

/// Reads plain-text guitar tab (the e|---0---| kind) into a melody to play along with (Phase 3).
/// Six-line staves, high e on top; any number of staves in a row. Where several strings sound
/// in one column, the highest note is the melody. Spacing sets rhythm: the tightest gap is one beat.
enum TabParser {
    struct Result: Equatable {
        var notes: [MelodyNote]
        var staves: Int
    }

    static func parse(_ text: String, guitar: Guitar = .starter) -> Result? {
        let lines = text.components(separatedBy: .newlines)
        let stringCount = guitar.tuning.strings.count
        var staves: [[String]] = []
        var run: [String] = []
        for line in lines {
            if let body = staffBody(line) {
                run.append(body)
                if run.count == stringCount { staves.append(run); run = [] }
            } else {
                run = []
            }
        }
        guard !staves.isEmpty else { return nil }

        // (column across all staves, midi, position)
        var events: [(column: Int, midi: Int, position: FretPosition)] = []
        var offset = 0
        for staff in staves {
            let width = staff.map(\.count).max() ?? 0
            for (row, body) in staff.enumerated() {
                let string = stringCount - 1 - row           // top line = highest string
                let chars = Array(body)
                var c = 0
                while c < chars.count {
                    guard chars[c].isNumber else { c += 1; continue }
                    var digits = String(chars[c])
                    if c + 1 < chars.count, chars[c + 1].isNumber, let two = Int(digits + String(chars[c + 1])), two <= 24 {
                        digits.append(chars[c + 1])
                    }
                    if let fret = Int(digits) {
                        events.append((offset + c, guitar.tuning.strings[string] + guitar.capo + fret, FretPosition(string: string, fret: fret)))
                    }
                    c += digits.count
                }
            }
            offset += width + 1
        }
        // One note per column (two-digit frets can sit a column apart from single ones: merge within 1).
        let byColumn = Dictionary(grouping: events) { $0.column }
        var columns = byColumn.keys.sorted()
        var merged: [(column: Int, midi: Int, position: FretPosition)] = []
        while let c = columns.first {
            columns.removeFirst()
            var group = byColumn[c]!
            if let next = columns.first, next == c + 1 { group += byColumn[next]!; columns.removeFirst() }
            let top = group.max { $0.midi < $1.midi }!
            merged.append((c, top.midi, top.position))
        }
        guard !merged.isEmpty else { return nil }
        let gaps = zip(merged, merged.dropFirst()).map { $1.column - $0.column }
        let unit = Double(gaps.filter { $0 > 0 }.min() ?? 1)
        var beat = 0.0
        var notes: [MelodyNote] = []
        for (i, e) in merged.enumerated() {
            notes.append(MelodyNote(midi: e.midi, beat: beat, position: e.position))
            if i < gaps.count { beat += min(4, max(1, (Double(gaps[i]) / unit * 2).rounded() / 2)) }
        }
        return Result(notes: notes, staves: staves.count)
    }

    /// The part of a line after an optional string name and bar ("e|", "B |", "|"), when it looks like a staff.
    private static func staffBody(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let bar = trimmed.firstIndex(of: "|"), trimmed.distance(from: trimmed.startIndex, to: bar) <= 3 else { return nil }
        let body = String(trimmed[trimmed.index(after: bar)...])
        let dashes = body.filter { $0 == "-" }.count
        guard dashes >= 3, Double(dashes) >= Double(body.count) * 0.4 else { return nil }
        return body
    }

    static func lesson(title: String, notes: [MelodyNote], bpm: Double, id: String = "tab-\(UUID().uuidString)") -> Lesson {
        Lesson(id: id, title: title, summary: "Imported tab · \(notes.count) notes", steps: [.melody(title: title, notes: notes, bpm: bpm)],
               minutes: max(1, Int((notes.last?.beat ?? 0) / bpm * 60 / 60) + 1))
    }
}
