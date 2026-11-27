import Foundation
import Testing
@testable import PianoTrainer

/// Sample files live in PianoTrainer/Resources/Samples and are copied into the app bundle,
/// which hosts this test bundle, so they are found via Bundle.main.
private func sample(_ name: String, _ ext: String) throws -> URL {
    try #require(Bundle.main.url(forResource: name, withExtension: ext), "missing sample \(name).\(ext)")
}

private func load(_ name: String, _ ext: String = "musicxml") throws -> Score {
    try MusicXMLImporter.importScore(from: sample(name, ext))
}

struct MusicXMLImporterTests {

    @Test func cMajorScale() throws {
        let score = try load("c_major_scale")
        #expect(score.title == "C Major Scale")
        #expect(score.tempoBPM == 120)
        #expect(score.beatsPerMeasure == 4)
        #expect(score.notes.map(\.midi) == [60, 62, 64, 65, 67, 69, 71, 72])
        #expect(score.notes.map(\.startBeat) == [0, 1, 2, 3, 4, 5, 6, 7])
        #expect(score.notes.allSatisfy { $0.durationBeats == 1 })
        #expect(score.notes.map(\.spelledName) == ["C", "D", "E", "F", "G", "A", "B", "C"])
        #expect(score.notes.map(\.id) == Array(0..<8))
        #expect(score.measureStartBeats == [0, 4])
        #expect(score.totalBeats == 8)
    }

    @Test func chordSharesStartBeat() throws {
        let score = try load("c_major_chord")
        #expect(score.title == "C Major Chord")
        #expect(score.tempoBPM == 90, "default tempo when the file has none")
        #expect(score.notes.map(\.midi) == [60, 64, 67])
        #expect(score.notes.allSatisfy { $0.startBeat == 0 && $0.durationBeats == 4 })
        #expect(score.notes.map(\.spelledName) == ["C", "E", "G"])
        #expect(score.totalBeats == 4)
    }

    @Test func tiedNotesMergeIntoOne() throws {
        let score = try load("tied_notes")
        #expect(score.notes.count == 2)
        #expect(score.notes[0].midi == 60)
        #expect(score.notes[0].startBeat == 0)
        #expect(score.notes[0].durationBeats == 2)
        #expect(score.notes[1].midi == 62)
        #expect(score.notes[1].startBeat == 2)
        #expect(score.notes[1].durationBeats == 2)
    }

    @Test func twoStavesWithBackupForwardAndGrace() throws {
        let score = try load("two_staves")
        assertTwoStaves(score)
    }

    @Test func zippedMXL() throws {
        let score = try load("two_staves", "mxl")
        assertTwoStaves(score)
    }

    @Test func blackKeyDetection() {
        func note(_ midi: Int) -> NoteEvent {
            NoteEvent(id: 0, midi: midi, startBeat: 0, durationBeats: 1, spelledName: "", staff: 1)
        }
        #expect(note(66).isBlackKey)   // F#4
        #expect(note(70).isBlackKey)   // Bb4
        #expect(!note(60).isBlackKey)  // C4
        #expect(!note(64).isBlackKey)  // E4
    }

    @Test func garbageDataThrows() {
        #expect(throws: (any Error).self) {
            try MusicXMLImporter.parse(data: Data("not xml at all".utf8), fallbackTitle: "x")
        }
        #expect(throws: (any Error).self) {
            try MusicXMLImporter.parse(data: Data("<html><body/></html>".utf8), fallbackTitle: "x")
        }
    }

    private func assertTwoStaves(_ score: Score) {
        #expect(score.title == "Two Staves")
        #expect(score.beatsPerMeasure == 3)
        // Sorted by start beat, then midi. Grace E5 is skipped.
        let expected: [(midi: Int, start: Double, dur: Double, name: String, staff: Int)] = [
            (48, 0, 3, "C", 2),
            (66, 0, 1, "F#", 1),
            (70, 1, 1, "Bb", 1),
            (72, 2, 1, "C", 1),
            (43, 4, 2, "G", 2),
            (74, 5, 1, "D", 1),
        ]
        #expect(score.notes.count == expected.count)
        for (note, exp) in zip(score.notes, expected) {
            #expect(note.midi == exp.midi)
            #expect(note.startBeat == exp.start)
            #expect(note.durationBeats == exp.dur)
            #expect(note.spelledName == exp.name)
            #expect(note.staff == exp.staff)
        }
        #expect(score.measureStartBeats == [0, 3])
        #expect(score.totalBeats == 6)
    }
}
