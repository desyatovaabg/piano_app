import CoreGraphics

/// Geometry of the on-screen keyboard: which keys are shown and where each key is.
struct KeyboardLayout: Sendable {
    /// Lowest and highest shown keys; both are always white keys.
    let range: ClosedRange<Int>
    let width: CGFloat
    let whiteKeyCount: Int
    let whiteKeyWidth: CGFloat
    let blackKeyWidth: CGFloat

    static let blackKeyWidthRatio: CGFloat = 0.6
    static let blackKeyHeightRatio: CGFloat = 0.62
    static let minimumWhiteKeys = 15          // two octaves, C to C
    static let paddingWhiteKeys = 2
    static let pianoRange = 21...108          // A0 ... C8
    static let defaultRange = 48...72         // C3 ... C5 for empty scores

    init(range: ClosedRange<Int>, width: CGFloat) {
        self.range = range
        self.width = width
        whiteKeyCount = range.filter { !Self.isBlack($0) }.count
        whiteKeyWidth = width / CGFloat(max(whiteKeyCount, 1))
        blackKeyWidth = whiteKeyWidth * Self.blackKeyWidthRatio
    }

    static func isBlack(_ midi: Int) -> Bool { [1, 3, 6, 8, 10].contains(((midi % 12) + 12) % 12) }

    /// Lowest to highest note, widened by 2 white keys each side, at least two octaves,
    /// snapped to white keys and clamped to the 88-key piano.
    static func range(forNotes midis: some Collection<Int>) -> ClosedRange<Int> {
        guard let minNote = midis.min(), let maxNote = midis.max() else { return defaultRange }

        var low = isBlack(minNote) ? minNote - 1 : minNote
        var high = isBlack(maxNote) ? maxNote + 1 : maxNote
        for _ in 0..<paddingWhiteKeys {
            low = nextWhite(below: low) ?? low
            high = nextWhite(above: high) ?? high
        }

        var whiteCount = (low...high).filter { !isBlack($0) }.count
        var extendDown = true
        while whiteCount < minimumWhiteKeys {
            let next = extendDown ? nextWhite(below: low) : nextWhite(above: high)
            if let next {
                if extendDown { low = next } else { high = next }
                whiteCount += 1
            } else if nextWhite(below: low) == nil, nextWhite(above: high) == nil {
                break
            }
            extendDown.toggle()
        }
        return low...high
    }

    private static func nextWhite(below midi: Int) -> Int? {
        var m = midi - 1
        while m >= pianoRange.lowerBound {
            if !isBlack(m) { return m }
            m -= 1
        }
        return nil
    }

    private static func nextWhite(above midi: Int) -> Int? {
        var m = midi + 1
        while m <= pianoRange.upperBound {
            if !isBlack(m) { return m }
            m += 1
        }
        return nil
    }

    /// Number of white keys strictly below `midi` within the shown range.
    func whiteIndex(_ midi: Int) -> Int {
        guard midi > range.lowerBound else { return 0 }
        return (range.lowerBound..<midi).filter { !Self.isBlack($0) }.count
    }

    /// Horizontal position and width of a key. Black keys sit centred on the boundary
    /// between their neighbouring white keys.
    func keyFrame(_ midi: Int) -> (x: CGFloat, width: CGFloat) {
        if Self.isBlack(midi) {
            let boundary = CGFloat(whiteIndex(midi)) * whiteKeyWidth
            return (boundary - blackKeyWidth / 2, blackKeyWidth)
        }
        return (CGFloat(whiteIndex(midi)) * whiteKeyWidth, whiteKeyWidth)
    }

    var whiteKeys: [Int] { range.filter { !Self.isBlack($0) } }
    var blackKeys: [Int] { range.filter { Self.isBlack($0) } }

    /// Letter names on white keys; `Db Eb F# Ab Bb` on black keys.
    static func label(_ midi: Int) -> String {
        ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"][((midi % 12) + 12) % 12]
    }
}
