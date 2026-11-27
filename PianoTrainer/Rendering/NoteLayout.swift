import CoreGraphics

/// A score prepared for drawing: the keyboard range and values needed for fast
/// visible-note lookup. Compute once per score, not per frame.
struct PreparedScore: Sendable {
    let score: Score
    let keyRange: ClosedRange<Int>
    let maxDurationBeats: Double

    init(_ score: Score) {
        self.score = score
        keyRange = KeyboardLayout.range(forNotes: score.notes.map(\.midi))
        maxDurationBeats = score.notes.map(\.durationBeats).max() ?? 0
    }

    /// Indices of notes that overlap the beat window `fromBeat ..< toBeat`.
    /// Notes are sorted by `startBeat`, so this uses binary search.
    func noteIndices(overlapping fromBeat: Double, _ toBeat: Double) -> [Int] {
        let notes = score.notes
        // A note can only overlap if it starts after `fromBeat - maxDuration` and before `toBeat`.
        let lower = Self.firstIndex(in: notes) { $0.startBeat >= fromBeat - maxDurationBeats }
        let upper = Self.firstIndex(in: notes) { $0.startBeat >= toBeat }
        guard lower < upper else { return [] }
        return (lower..<upper).filter { notes[$0].endBeat > fromBeat }
    }

    /// Indices of notes sounding at `beat` (touching the hit line).
    func activeNoteIndices(at beat: Double) -> [Int] {
        noteIndices(overlapping: beat, beat.nextUp).filter { score.notes[$0].startBeat <= beat }
    }

    /// First index whose element satisfies a predicate that is false...then true.
    static func firstIndex<T>(in array: [T], where predicate: (T) -> Bool) -> Int {
        var low = 0, high = array.count
        while low < high {
            let mid = (low + high) / 2
            if predicate(array[mid]) { high = mid } else { low = mid + 1 }
        }
        return low
    }
}

/// Converts beats to screen positions for one frame.
struct NoteLayout {
    let currentBeat: Double
    let pointsPerBeat: CGFloat
    /// y of the hit line (top edge of the keyboard).
    let hitLineY: CGFloat

    /// y on screen of a beat; beats after `currentBeat` are above the hit line.
    func y(forBeat beat: Double) -> CGFloat {
        hitLineY - CGFloat(beat - currentBeat) * pointsPerBeat
    }

    /// Beats visible in the lane: from the hit line up to the top of the screen.
    var visibleBeats: (from: Double, to: Double) {
        (currentBeat, currentBeat + Double(hitLineY / pointsPerBeat))
    }

    func rect(for note: NoteEvent, keyboard: KeyboardLayout) -> CGRect {
        let bottom = y(forBeat: note.startBeat)
        let height = CGFloat(note.durationBeats) * pointsPerBeat
        let key = keyboard.keyFrame(note.midi)
        return CGRect(x: key.x, y: bottom - height, width: key.width, height: height)
    }
}
