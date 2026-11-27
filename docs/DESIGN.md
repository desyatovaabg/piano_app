# Piano Trainer iOS — Phase 1 Plan & Tech Design

## Overview

Phase 1 delivers a landscape-only iPhone app that imports a PDF of piano sheet music from the Files app and shows it as scrollable falling notes over a labelled keyboard (Synthesia-style). No note detection yet: the user scrolls by hand.

**In scope (Phase 1)**
- Pick a PDF (and, for testing, MusicXML/MIDI) from the Files app.
- Convert the PDF into notes (pitch, start, duration) via a recognition step.
- Library of imported pieces, saved between launches.
- Falling-notes view: note blocks (green right hand, blue left hand) labelled with note names (F#, Bb…), darker blocks for black keys, red hit line, labelled keyboard that lights up the key a note is touching.
- Vertical scrolling with momentum through the whole piece; optional auto-scroll at tempo for testing.
- Landscape left and right only.

**Out of scope (Phase 1)**
- Listening to the piano (MIDI or microphone), wait mode, hiding played notes, scoring — all Phase 2.
- Repeats and jumps (D.C., D.S.), grace notes, ornaments — the piece is played straight through.
- Editing recognized notes in the app.
- iPad layout and App Store release.

**Phase 2 preview:** a swappable `NoteInputSource` (MIDI via CoreMIDI, microphone via pitch detection) feeds a practice engine that stops each note at the hit line until the right key is played, then hides it and moves on. Phase 1 code must be structured so this plugs in without rewriting the renderer.

## Key decision: turning a PDF into notes

Recognize PDFs with **Audiveris** (open-source optical music recognition) running as a small server, and build and test the falling-notes view on MusicXML files first. A PDF is only a picture of notes; iOS has no built-in way to read music from it.

| Option | How it works | Accuracy | Effort | Verdict |
|---|---|---|---|---|
| Audiveris server | App uploads PDF -> Audiveris on the Mac (later a cloud server) returns MusicXML | Good on clean engraved PDFs; weaker on scans/photos | Medium | **Primary** |
| Claude API vision | App renders pages to images, asks Claude for MusicXML | Fine for simple pieces, unreliable for dense ones | Low | Experiment behind same interface |
| Manual convert | Convert PDF in Audiveris/MuseScore on the Mac, import MusicXML | Same as Audiveris, fixable in MuseScore | None in app | Fallback and starting point |
| On-device OMR | Recognition model on the iPhone | No ready library | Very high | Not for this project |

All options sit behind one `MusicRecognizer` protocol. The app always also accepts `.musicxml`, `.mxl` and `.mid` files directly.

## Architecture

One native Swift app in four layers (import, model, rendering, screens) plus one helper service on the Mac that turns PDFs into MusicXML.

```
Files app            Import layer                         Model / storage           Screen
---------            ------------                         ---------------           ------
PDF ----------> MusicRecognizer <---> OMR server (Mac: Docker + Audiveris)
                      | MusicXML
                      v
MusicXML/.mxl -> MusicXML parser ----------------> Score (notes in beats) -----> PlayerView
MIDI file ----> MIDI parser ---------------------^        |                    (Canvas: notes + keyboard)
                                                          v                          ^ currentBeat
                                                  Library (SwiftData)          Scroll / auto-play
                                                                               Phase 2: MIDI / mic input
```

Every file type ends up as the same `Score`; the player only knows `Score` and `currentBeat`, so Phase 2 can add note input without touching the drawing code.

| Area | Choice | Why |
|---|---|---|
| Language and UI | Swift 6, SwiftUI | Native |
| Minimum iOS | iOS 18 (iPhone XS/XR and newer) | `onScrollGeometryChange`, `ScrollPosition` |
| Drawing | SwiftUI `Canvas` | Thousands of blocks at 60 fps; SpriteKit fallback |
| Storage | SwiftData + files in Documents | Library survives relaunch |
| Parsing | `XMLParser`, ZIPFoundation, AudioToolbox `MusicSequence` | One third-party package |
| PDF recognition | Audiveris in Docker, Python FastAPI wrapper | Best free recognizer |
| Tests | Swift Testing | Built into Xcode |

**Project structure**
```
PianoTrainer/
  App/                PianoTrainerApp.swift, AppSettings
  Models/             Score, NoteEvent, ScoreItem (SwiftData)
  Import/             MusicXMLImporter, MXLUnzipper, MIDIImporter, ImportService
  Recognition/        MusicRecognizer, AudiverisRecognizer
  Rendering/          KeyboardLayout, NoteLayout, FallingNotesCanvas, Theme
  Features/Library/   LibraryView, LibraryRow
  Features/Player/    PlayerView, PlayerViewModel, AutoScroller
  Features/Settings/  SettingsView
  Resources/Samples/  test .musicxml / .mxl / .mid files
PianoTrainerTests/
omr-server/           Dockerfile, server.py, README.md
docs/DESIGN.md        this document
```

## Data model and MusicXML import

Every source format becomes one flat, time-sorted list of notes measured in beats; the renderer never sees MusicXML.

```swift
struct Score: Codable {
    var title: String
    var tempoBPM: Double            // default 90 if the file has none
    var beatsPerMeasure: Int        // from <time>
    var notes: [NoteEvent]          // sorted by startBeat, then midi
    var measureStartBeats: [Double] // for bar lines in the view
    var totalBeats: Double
}

struct NoteEvent: Codable, Identifiable, Hashable {
    let id: Int                     // index after sorting
    let midi: Int                   // 21 (A0) ... 108 (C8)
    let startBeat: Double
    let durationBeats: Double
    let spelledName: String         // "F#", "Bb", from step + alter
    let staff: Int                  // 1 = right hand, 2 = left hand
    var isBlackKey: Bool { [1, 3, 6, 8, 10].contains(midi % 12) }
}
```

**Persistence (SwiftData):** `ScoreItem` holds title, import date, source file name, status (`processing`, `ready`, `failed` + message) and the `Score` encoded as JSON. Original files are copied into the app's Documents folder.

**MusicXML parser** (`XMLParser`, no dependency):
- Read `<divisions>` per part; duration in beats = `duration / divisions`.
- Keep a time cursor per part: each `<note>` advances it, except `<chord/>` notes, which share the previous note's start.
- `<backup>` moves the cursor back, `<forward>` moves it ahead (two voices / two staves).
- `<pitch>` -> midi = (octave + 1) * 12 + step semitone + alter; spelled name = step + `#`/`b` from alter.
- `<rest>` advances time, creates no note. `<grace>` notes are skipped.
- Ties: a note with `<tie type="stop"/>` extends the previous note of the same pitch.
- Tempo from `<sound tempo="..."/>`, metre from `<time>`, measure starts recorded at each `<measure>`.
- Repeats are ignored in Phase 1.

**`.mxl` files** are zipped MusicXML: unzip with the ZIPFoundation package, read `META-INF/container.xml` to find the main file. **`.mid` files:** parse with AudioToolbox `MusicSequence`, converting ticks to beats.

## Falling-notes view, keyboard and scrolling

The player screen is one SwiftUI `Canvas` that draws notes and keyboard from a single number, `currentBeat`; scrolling only changes that number, so Phase 2 can drive it from the practice engine instead.

**Landscape only.** Supported interface orientations (iPhone): Landscape Left and Landscape Right only; iPhone-only (`TARGETED_DEVICE_FAMILY = 1`). On the player screen hide the status bar and home indicator (`.statusBarHidden()`, `.persistentSystemOverlays(.hidden)`) and keep the screen awake.

**Layout (iPhone landscape, ~852 x 393 pt):**
- Bottom ~38% of height: keyboard, with a red 3 pt hit line along its top edge.
- Above it: note lane, black textured background, notes falling downwards.
- Small top-left overlay: back button, title, tempo, play/pause for auto-scroll.

**Keyboard range.** 88 keys would be too narrow. Compute from the piece: lowest to highest note, widened by 2 white keys each side, at least 2 octaves, snapped to white keys. White key width = `width / whiteKeyCount`; black keys 60% of that width and 62% of keyboard height. Labels: letter names on white keys, `Db Eb F# Ab Bb` on black keys.

**Geometry (all from `currentBeat`):**
```swift
let y = hitLineY - (note.startBeat - currentBeat) * pointsPerBeat  // bottom edge of block
let height = note.durationBeats * pointsPerBeat
let x = keyX(note.midi)  // same x and width as its key
```
`pointsPerBeat` defaults to ~70 pt, changeable with pinch. Draw only notes overlapping the visible lane; binary search on sorted `startBeat`.

**Look:** rounded blocks (corner radius ~14 pt), coloured by hand (`staff`): right hand (staff 1) light green `#A8D672` for white-key notes, darker green `#5E9E2E` for black-key notes; left hand (staff 2) light blue `#7EC8F0` for white-key notes, darker blue `#2F7FB8` for black-key notes. Spelled name in white bold text with dark outline near the bottom of the block. When a block crosses the hit line, its key fills with the block's colour and a soft glow sits on the line. Faint horizontal lines mark each measure start.

**Scrolling with native momentum:** an invisible tall view inside a vertical `ScrollView`, `Canvas` drawn behind it.
- Content height = `totalBeats * pointsPerBeat + laneHeight`, starting at the bottom (`.defaultScrollAnchor(.bottom)`), so dragging down moves forward in the piece.
- Read offset with `.onScrollGeometryChange` and convert it to `currentBeat`.
- Auto-scroll: `TimelineView(.animation)` advances `currentBeat` by `elapsedSeconds * tempoBPM / 60` and moves the scroll via `ScrollPosition`; touching the screen pauses.
- Fallback if `ScrollView` stutters: `DragGesture` with a hand-written deceleration curve driving `currentBeat`.

## PDF recognition service

A small HTTP service in Docker wraps the Audiveris command line: PDF in, `.mxl` out. During development it runs on the Mac; the iPhone reaches it over home Wi-Fi.

**Service (`omr-server/`):**
- `Dockerfile`: Java runtime of the version the current Audiveris release requires, plus Audiveris from its GitHub releases.
- `server.py` (FastAPI): `POST /recognize` with the PDF as multipart form data -> runs `audiveris -batch -export -output <tmp> <file.pdf>` -> returns the `.mxl`. If several files are produced, return the first and log the rest.
- `GET /health` for the app's connection check.
- Shared token in header `X-Token`.
- Expect ~10-60 s per page; app request timeout 5 minutes.

**App side:**
```swift
protocol MusicRecognizer {
    func recognize(pdfAt url: URL) async throws -> Data  // MusicXML or .mxl bytes
}
struct AudiverisRecognizer: MusicRecognizer { let baseURL: URL; let token: String }
```
- Server address and token in a Settings screen (token in Keychain).
- Info.plist: `NSLocalNetworkUsageDescription` and ATS exception `NSAllowsLocalNetworking = YES`.
- Flow: copy PDF into app -> `ScoreItem` status `processing` -> recognizer -> parse -> `ready`; any error -> `failed` with readable message and Retry.
- Keep the returned `.mxl` next to the PDF so it can be re-parsed without recognizing again.

**Later:** move the container to a cloud server, switch to HTTPS, remove the local-networking exception.

## Milestones

Run in order, one Claude conversation per milestone. Commit with Git after each one passes. Keep the iPhone connected as run destination.

### M0 — Project setup
Acceptance: app launches on the iPhone in landscape only, shows an empty Library screen, folder structure exists.

> Read docs/DESIGN.md. Set up the project for Phase 1: iPhone only, iOS 18 minimum, Swift 6, SwiftUI app lifecycle, landscape left/right only. Create the folders App, Models, Import, Recognition, Rendering, Features/Library, Features/Player, Features/Settings, Resources/Samples, and a test target using Swift Testing. Add the ZIPFoundation package. Show an empty Library screen. Build and run on my iPhone.

### M1 — Score model and MusicXML import
Acceptance: unit tests pass for a scale, a chord, tied notes, two staves with `<backup>`, and an `.mxl` file.

> Read docs/DESIGN.md, section "Data model and MusicXML import". Implement Score, NoteEvent and a MusicXMLImporter (plain .musicxml and zipped .mxl) exactly as described. Add small test MusicXML files to Resources/Samples: C major scale, a C-E-G chord, two tied quarter notes, a two-staff piece using <backup>. Write Swift Testing tests that check midi numbers, start beats, durations and spelled names. Run the tests and fix failures.

### M2 — Falling-notes view (static)
Acceptance: a sample shows green labelled blocks above a labelled keyboard; blocks line up with their keys.

> Read docs/DESIGN.md, section "Falling-notes view, keyboard and scrolling". Build PlayerView with a single Canvas that draws the keyboard (computed range, labels Db Eb F# Ab Bb on black keys), the red hit line, measure lines, and note blocks from a Score and a currentBeat value. Use the colours and shapes described. Show the two-staff sample at currentBeat = 0. Add a SwiftUI preview. Run on my iPhone.

### M3 — Scrolling and auto-scroll
Acceptance: smooth momentum scrolling at 60 fps; keys light up as blocks cross the line; play/pause follows tempo; pinch zooms.

> Add scrolling to PlayerView as described in docs/DESIGN.md: a vertical ScrollView with an invisible tall content view, reading the offset with onScrollGeometryChange and converting it to currentBeat. Highlight keys whose notes are crossing the hit line. Add auto-scroll with play/pause and a tempo control, and pinch to change pointsPerBeat. Only draw visible notes (binary search). Test with a generated 3000-note score for smoothness.

### M4 — Library, file import and persistence
Acceptance: pick `.musicxml`, `.mxl`, `.mid` from Files; they stay after relaunch; tap opens player; swipe deletes.

> Implement the Library: SwiftData model ScoreItem as described in docs/DESIGN.md, fileImporter for PDF, MusicXML, MXL and MIDI with security-scoped access, copying files into the app's Documents folder. Add a MIDI importer using MusicSequence. Show title, date and status per row; tap opens PlayerView; swipe deletes the item and its files. PDFs stay in status "processing" for now.

### M5 — PDF recognition
Acceptance: a clean PDF picked on the iPhone becomes a playable piece within a few minutes; failures show a message and Retry.

> Read docs/DESIGN.md, section "PDF recognition service". Create omr-server/ with a Dockerfile (Audiveris + Java) and a FastAPI server.py exposing POST /recognize and GET /health with an X-Token header check, plus a README with run commands. In the app, add the MusicRecognizer protocol, AudiverisRecognizer, a Settings screen for server URL and token (Keychain), the Info.plist local-network keys, and wire PDF imports through recognition to parsing with processing/ready/failed states and Retry.

### M6 — Polish and real-music test
Acceptance: five real pieces import and display correctly; no crashes on bad files.

> Polish Phase 1: app icon placeholder, empty and error states, keep screen awake in the player, hide status bar and home indicator, haptic on play/pause. Add tests for malformed files. Then help me check five real PDFs: list any notes that look wrong and say whether the error comes from recognition or from our parser.

## Testing, risks and open questions

**Testing**
- Unit tests: parser fixtures, beat maths, keyboard range, visible-note search.
- On iPhone: smoothness with 3000 notes, both landscape sides, files from iCloud Drive and On My iPhone.
- Reference check: compare the first 8 bars with the same piece in MuseScore.

| Risk | Effect | Mitigation |
|---|---|---|
| Recognition misreads notes | Wrong notes on screen | Prefer engraved PDFs; import MusicXML; fix in MuseScore; note editor in Phase 2 |
| Audiveris setup fiddly | M5 stalls | Docker image; manual conversion as stop-gap |
| iPhone can't reach Mac server | Import fails | Same Wi-Fi, firewall allows port, local-network permission |
| Repeats ignored | Piece shorter than printed | Phase 2: expand `<repeat>` / `<ending>` |
| Free Apple ID signing | App stops after 7 days | Re-run from Xcode or join Developer Program |

**Decisions (previously open questions)**
- Input PDFs are mostly clean, engraved PDFs (not scans/photos) — Audiveris is a good fit.
- Right and left hand get separate colours (green / blue), based on `staff`.
