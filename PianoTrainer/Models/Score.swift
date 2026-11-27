import Foundation

/// A piece as a flat, time-sorted list of notes. Every import format (MusicXML, MXL, MIDI)
/// ends up as a `Score`; the renderer only ever sees this type.
///
/// All times are in beats, where one beat is a quarter note.
struct Score: Codable, Hashable, Sendable {
    var title: String
    /// Quarter notes per minute. Defaults to `Score.defaultTempoBPM` when the file has none.
    var tempoBPM: Double
    /// From the first `<time>` signature (numerator). Informational; bar lines use `measureStartBeats`.
    var beatsPerMeasure: Int
    /// Sorted by `startBeat`, then `midi`. `id` equals the index in this array.
    var notes: [NoteEvent]
    /// Start beat of each measure, for bar lines in the view.
    var measureStartBeats: [Double]
    var totalBeats: Double

    static let defaultTempoBPM: Double = 90
}

struct NoteEvent: Codable, Identifiable, Hashable, Sendable {
    /// Index after sorting.
    let id: Int
    /// 21 (A0) ... 108 (C8)
    let midi: Int
    let startBeat: Double
    let durationBeats: Double
    /// "F#", "Bb", from step + alter.
    let spelledName: String
    /// 1 = right hand, 2 = left hand.
    let staff: Int

    var isBlackKey: Bool { [1, 3, 6, 8, 10].contains(midi % 12) }
    var endBeat: Double { startBeat + durationBeats }
}
