import Foundation

/// Converts MusicXML (`.musicxml`, `.xml`) and zipped MusicXML (`.mxl`) into a `Score`.
///
/// Rules (see docs/DESIGN.md, "Data model and MusicXML import"):
/// - duration in beats = `<duration>` / `<divisions>` (beats are quarter notes)
/// - one time cursor per part; `<chord/>` notes share the previous note's start
/// - `<backup>` moves the cursor back, `<forward>` moves it ahead
/// - `<rest>` advances time without a note; `<grace>` notes are skipped
/// - `<tie type="stop"/>` extends the previous note of the same pitch
/// - repeats are ignored (the piece is played straight through)
enum MusicXMLImporter {

    static func importScore(from url: URL) throws -> Score {
        let data: Data
        do { data = try Data(contentsOf: url) } catch { throw ImportError.unreadableFile }
        return try parse(data: data, fallbackTitle: url.deletingPathExtension().lastPathComponent)
    }

    /// Accepts either plain MusicXML bytes or `.mxl` (zip) bytes.
    static func parse(data: Data, fallbackTitle: String) throws -> Score {
        let xml = MXLUnzipper.isZip(data) ? try MXLUnzipper.mainScoreData(fromMXL: data) : data

        let builder = ScoreBuilder()
        let parser = XMLParser(data: xml)
        parser.shouldResolveExternalEntities = false
        parser.delegate = builder
        if !parser.parse() {
            if let error = builder.abortError { throw error }
            throw ImportError.invalidXML(
                line: parser.lineNumber,
                message: parser.parserError?.localizedDescription ?? "unknown error")
        }
        guard builder.sawScorePartwise else { throw ImportError.notMusicXML }
        return try builder.makeScore(fallbackTitle: fallbackTitle)
    }
}

// MARK: - Parser

private final class ScoreBuilder: NSObject, XMLParserDelegate {

    /// A note while parsing, before sorting and id assignment.
    private struct RawNote {
        var midi: Int
        var start: Double
        var duration: Double
        var name: String
        var staff: Int
    }

    /// Fields of the `<note>` element currently being read.
    private struct PendingNote {
        var isChord = false
        var isRest = false
        var isGrace = false
        var step: String?
        var alter: Double = 0
        var octave: Int?
        var duration: Double = 0   // in divisions
        var staff = 1
        var tieStart = false
        var tieStop = false
    }

    private(set) var sawScorePartwise = false
    private(set) var abortError: ImportError?

    private var workTitle: String?
    private var movementTitle: String?
    private var tempoBPM: Double?
    private var beatsPerMeasure: Int?

    private var notes: [RawNote] = []
    private var measureStartBeats: [Double] = []
    private var totalBeats: Double = 0

    // Per-part state
    private var partIndex = -1
    private var divisions: Double = 1
    private var cursor: Double = 0           // in beats
    private var lastNoteStart: Double = 0    // start of the previous non-chord note (for <chord/>)
    private var measureEnd: Double = 0      // furthest point reached in the current measure
    private var openTies: [Int: Int] = [:]   // midi -> index in `notes` waiting for a tie stop

    // Element state
    private var path: [String] = []
    private var text = ""
    private var note: PendingNote?
    private var moveDuration: Double?        // inside <backup> / <forward>

    // MARK: XMLParserDelegate

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes: [String: String] = [:]) {
        if path.isEmpty {
            guard elementName == "score-partwise" else {
                abortError = .notMusicXML
                parser.abortParsing()
                return
            }
            sawScorePartwise = true
        }
        path.append(elementName)
        text = ""

        switch elementName {
        case "part":
            partIndex += 1
            divisions = 1
            cursor = 0
            lastNoteStart = 0
            openTies = [:]
        case "measure":
            measureEnd = cursor
            if partIndex == 0 { measureStartBeats.append(cursor) }
        case "note":
            note = PendingNote()
        case "chord":
            note?.isChord = true
        case "rest":
            note?.isRest = true
        case "grace":
            note?.isGrace = true
        case "tie":
            if note != nil {
                if attributes["type"] == "start" { note?.tieStart = true }
                if attributes["type"] == "stop" { note?.tieStop = true }
            }
        case "sound":
            if tempoBPM == nil, let tempo = attributes["tempo"].flatMap(Double.init), tempo > 0 {
                tempoBPM = tempo
            }
        case "backup", "forward":
            moveDuration = 0
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parent = path.count >= 2 ? path[path.count - 2] : nil
        defer {
            path.removeLast()
            text = ""
        }

        switch elementName {
        case "work-title": workTitle = value
        case "movement-title": movementTitle = value
        case "divisions":
            if let d = Double(value), d > 0 { divisions = d }
        case "beats" where parent == "time":
            // "3+2" style compound numerators are summed.
            if beatsPerMeasure == nil {
                let total = value.split(separator: "+").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.reduce(0, +)
                if total > 0 { beatsPerMeasure = total }
            }
        case "step" where parent == "pitch": note?.step = value
        case "alter" where parent == "pitch": note?.alter = Double(value) ?? 0
        case "octave" where parent == "pitch": note?.octave = Int(value)
        case "staff" where parent == "note": note?.staff = Int(value) ?? 1
        case "duration":
            let d = Double(value) ?? 0
            if parent == "note" { note?.duration = d }
            else if parent == "backup" || parent == "forward" { moveDuration = d }
        case "backup":
            cursor = max(0, cursor - (moveDuration ?? 0) / divisions)
            moveDuration = nil
        case "forward":
            cursor += (moveDuration ?? 0) / divisions
            measureEnd = max(measureEnd, cursor)
            moveDuration = nil
        case "note":
            if let note { finish(note) }
            note = nil
        case "measure":
            // A trailing <backup> may leave the cursor behind the end of the measure.
            cursor = max(cursor, measureEnd)
            totalBeats = max(totalBeats, cursor)
        default:
            break
        }
    }

    // MARK: Building

    private func finish(_ note: PendingNote) {
        if note.isGrace { return }

        let duration = note.duration / divisions
        let start: Double
        if note.isChord {
            start = lastNoteStart
        } else {
            start = cursor
            lastNoteStart = cursor
            cursor += duration
        }
        measureEnd = max(measureEnd, start + duration)
        totalBeats = max(totalBeats, start + duration)

        guard !note.isRest, let step = note.step, let octave = note.octave,
              let semitone = Self.stepSemitones[step.uppercased()] else { return }

        let alter = Int(note.alter.rounded())
        let midi = (octave + 1) * 12 + semitone + alter

        if note.tieStop, let index = openTies[midi] {
            // Extend the earlier note instead of adding a new one.
            notes[index].duration = max(notes[index].duration, start + duration - notes[index].start)
            if !note.tieStart { openTies[midi] = nil }
            return
        }

        notes.append(RawNote(midi: midi, start: start, duration: duration,
                             name: Self.spelledName(step: step, alter: alter), staff: note.staff))
        if note.tieStart { openTies[midi] = notes.count - 1 }
    }

    func makeScore(fallbackTitle: String) throws -> Score {
        guard !notes.isEmpty else { throw ImportError.noNotes }
        let sorted = notes.sorted { ($0.start, $0.midi) < ($1.start, $1.midi) }
        let events = sorted.enumerated().map { index, n in
            NoteEvent(id: index, midi: n.midi, startBeat: n.start, durationBeats: n.duration,
                      spelledName: n.name, staff: n.staff)
        }
        let title = [workTitle, movementTitle]
            .compactMap { $0 }
            .first { !$0.isEmpty } ?? fallbackTitle
        return Score(
            title: title,
            tempoBPM: tempoBPM ?? Score.defaultTempoBPM,
            beatsPerMeasure: beatsPerMeasure ?? 4,
            notes: events,
            measureStartBeats: measureStartBeats,
            totalBeats: totalBeats)
    }

    private static let stepSemitones: [String: Int] = [
        "C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11,
    ]

    private static func spelledName(step: String, alter: Int) -> String {
        let accidental = alter > 0 ? String(repeating: "#", count: alter)
                                   : String(repeating: "b", count: -alter)
        return step.uppercased() + accidental
    }
}
