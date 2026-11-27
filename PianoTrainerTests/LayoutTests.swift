import CoreGraphics
import Testing
@testable import PianoTrainer

struct KeyboardLayoutTests {

    @Test func rangeIsWidenedByTwoWhiteKeysEachSide() {
        // G2 (43) ... D5 (74) -> E2 (40) ... F5 (77)
        #expect(KeyboardLayout.range(forNotes: [43, 74]) == 40...77)
    }

    @Test func blackKeyExtremesSnapToWhiteKeys() {
        // C#4 (61) -> C4, then two white keys down -> A3 (57).
        // Bb6 (94) -> B6 (95), then up two -> D7 (98). Wide enough that the 2-octave minimum doesn't apply.
        let range = KeyboardLayout.range(forNotes: [61, 94])
        #expect(range.upperBound == 98)
        #expect(range.lowerBound == 57)
        #expect(!KeyboardLayout.isBlack(range.lowerBound))
        #expect(!KeyboardLayout.isBlack(range.upperBound))
    }

    @Test func atLeastTwoOctaves() {
        // A single C4 grows to C3 ... C5 (15 white keys).
        let range = KeyboardLayout.range(forNotes: [60])
        #expect(range == 48...72)
        #expect(KeyboardLayout(range: range, width: 100).whiteKeyCount == 15)
    }

    @Test func clampedToPiano() {
        let range = KeyboardLayout.range(forNotes: [21, 108])
        #expect(range == 21...108)
        let low = KeyboardLayout.range(forNotes: [21])
        #expect(low.lowerBound == 21)
        #expect(KeyboardLayout(range: low, width: 100).whiteKeyCount >= 15)
    }

    @Test func emptyScoreUsesDefaultRange() {
        #expect(KeyboardLayout.range(forNotes: [Int]()) == KeyboardLayout.defaultRange)
    }

    @Test func keyFrames() {
        // C3...C5 = 15 white keys at 10 pt each.
        let keyboard = KeyboardLayout(range: 48...72, width: 150)
        #expect(keyboard.whiteKeyWidth == 10)
        #expect(keyboard.keyFrame(48) == (x: 0, width: 10))     // C3
        #expect(keyboard.keyFrame(50) == (x: 10, width: 10))    // D3
        #expect(keyboard.keyFrame(72) == (x: 140, width: 10))   // C5
        let cSharp = keyboard.keyFrame(49)                        // C#3: 60% wide, centred on C|D
        #expect(abs(cSharp.width - 6) < 1e-9)
        #expect(abs(cSharp.x - 7) < 1e-9)
    }

    @Test func labels() {
        #expect((60...71).map(KeyboardLayout.label) ==
                ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"])
    }
}

struct NoteLayoutTests {

    private func note(_ id: Int, start: Double, duration: Double, midi: Int = 60) -> NoteEvent {
        NoteEvent(id: id, midi: midi, startBeat: start, durationBeats: duration, spelledName: "C", staff: 1)
    }

    private func score(_ notes: [NoteEvent]) -> Score {
        Score(title: "t", tempoBPM: 90, beatsPerMeasure: 4, notes: notes,
              measureStartBeats: [0], totalBeats: notes.map(\.endBeat).max() ?? 0)
    }

    @Test func noteRectFromCurrentBeat() {
        let keyboard = KeyboardLayout(range: 48...72, width: 150)
        let layout = NoteLayout(currentBeat: 0, pointsPerBeat: 70, hitLineY: 200)
        let rect = layout.rect(for: note(0, start: 2, duration: 1), keyboard: keyboard)
        #expect(rect.maxY == 60)        // bottom edge = 200 - 2 * 70
        #expect(rect.height == 70)
        #expect(rect.minX == 70)        // C4 is 7 white keys above C3
        #expect(rect.width == 10)

        // Scrolling forward one beat moves it 70 pt down.
        let later = NoteLayout(currentBeat: 1, pointsPerBeat: 70, hitLineY: 200)
        #expect(later.rect(for: note(0, start: 2, duration: 1), keyboard: keyboard).maxY == 130)
    }

    @Test func visibleNotesIncludeLongNotesStartedEarlier() {
        let prepared = PreparedScore(score([
            note(0, start: 0, duration: 8),    // long, still sounding at beat 5
            note(1, start: 1, duration: 1),    // finished before beat 5
            note(2, start: 5, duration: 1),
            note(3, start: 9, duration: 1),
            note(4, start: 20, duration: 1),   // beyond the window
        ]))
        #expect(prepared.noteIndices(overlapping: 5, 10) == [0, 2, 3])
        #expect(prepared.noteIndices(overlapping: 30, 40) == [])
    }

    @Test func activeNotesAreThoseCrossingTheHitLine() {
        let prepared = PreparedScore(score([
            note(0, start: 0, duration: 2),
            note(1, start: 2, duration: 1),
            note(2, start: 2, duration: 2, midi: 64),
        ]))
        #expect(prepared.activeNoteIndices(at: 0) == [0])
        #expect(prepared.activeNoteIndices(at: 1.5) == [0])
        #expect(prepared.activeNoteIndices(at: 2) == [1, 2])   // note 0 has just ended
        #expect(prepared.activeNoteIndices(at: 3.5) == [2])
    }

    @Test func manyNotesBinarySearchMatchesLinearScan() {
        var notes: [NoteEvent] = []
        for i in 0..<3000 {
            notes.append(note(i, start: Double(i) * 0.5, duration: Double(i % 7) * 0.5 + 0.25, midi: 40 + i % 40))
        }
        let prepared = PreparedScore(score(notes))
        for from in stride(from: 0.0, through: 1500, by: 37.3) {
            let to = from + 6
            let linear = notes.indices.filter { notes[$0].startBeat < to && notes[$0].endBeat > from }
            #expect(prepared.noteIndices(overlapping: from, to) == linear)
        }
    }
}
