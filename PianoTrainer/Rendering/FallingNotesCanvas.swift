import SwiftUI

/// Draws the note lane, measure lines, falling note blocks, hit line and keyboard
/// from a single value, `currentBeat`. Everything else is derived from it.
struct FallingNotesCanvas: View {
    let prepared: PreparedScore
    let currentBeat: Double
    var pointsPerBeat: CGFloat = Theme.defaultPointsPerBeat

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            let keyboardHeight = (size.height * Theme.keyboardHeightFraction).rounded()
            let hitLineY = size.height - keyboardHeight
            let keyboard = KeyboardLayout(range: prepared.keyRange, width: size.width)
            let layout = NoteLayout(currentBeat: currentBeat, pointsPerBeat: pointsPerBeat, hitLineY: hitLineY)
            let laneRect = CGRect(x: 0, y: 0, width: size.width, height: hitLineY)

            // Which keys are pressed right now, and in which colour.
            var activeColors: [Int: Color] = [:]
            for index in prepared.activeNoteIndices(at: currentBeat) {
                let note = prepared.score.notes[index]
                if activeColors[note.midi] == nil {
                    activeColors[note.midi] = Theme.noteColor(staff: note.staff, isBlackKey: note.isBlackKey)
                }
            }

            drawLane(in: &context, rect: laneRect, keyboard: keyboard)
            context.drawLayer { lane in
                lane.clip(to: Path(laneRect))
                drawMeasureLines(in: &lane, layout: layout, width: size.width)
                drawNotes(in: &lane, layout: layout, keyboard: keyboard)
            }
            drawKeyboard(in: &context, keyboard: keyboard,
                         rect: CGRect(x: 0, y: hitLineY, width: size.width, height: keyboardHeight),
                         activeColors: activeColors)
            drawHitLine(in: &context, y: hitLineY, width: size.width, keyboard: keyboard, activeColors: activeColors)
        }
        .background(Color.black)
    }

    // MARK: Lane

    private func drawLane(in context: inout GraphicsContext, rect: CGRect, keyboard: KeyboardLayout) {
        context.fill(Path(rect), with: .linearGradient(
            Gradient(colors: [Theme.laneBackgroundTop, Theme.laneBackgroundBottom]),
            startPoint: CGPoint(x: rect.midX, y: rect.minY),
            endPoint: CGPoint(x: rect.midX, y: rect.maxY)))

        // Faint vertical guides at every C (stronger) and F, like a textured lane.
        for midi in keyboard.whiteKeys where midi % 12 == 0 || midi % 12 == 5 {
            let x = keyboard.keyFrame(midi).x
            var line = Path()
            line.move(to: CGPoint(x: x, y: rect.minY))
            line.addLine(to: CGPoint(x: x, y: rect.maxY))
            context.stroke(line, with: .color(midi % 12 == 0 ? Theme.laneOctaveLine : Theme.laneFLine), lineWidth: 1)
        }
    }

    private func drawMeasureLines(in context: inout GraphicsContext, layout: NoteLayout, width: CGFloat) {
        let visible = layout.visibleBeats
        let starts = prepared.score.measureStartBeats
        let first = PreparedScore.firstIndex(in: starts) { $0 >= visible.from }
        let last = PreparedScore.firstIndex(in: starts) { $0 > visible.to }
        guard first < last else { return }
        for beat in starts[first..<last] {
            let y = layout.y(forBeat: beat)
            var line = Path()
            line.move(to: CGPoint(x: 0, y: y))
            line.addLine(to: CGPoint(x: width, y: y))
            context.stroke(line, with: .color(Theme.measureLine), lineWidth: 1)
        }
    }

    // MARK: Notes

    private func drawNotes(in context: inout GraphicsContext, layout: NoteLayout, keyboard: KeyboardLayout) {
        let visible = layout.visibleBeats
        let indices = prepared.noteIndices(overlapping: visible.from, visible.to)
        let notes = prepared.score.notes
        let fontSize = min(15, max(9, keyboard.whiteKeyWidth * 0.48))
        var labelCache: [String: (fill: GraphicsContext.ResolvedText, outline: GraphicsContext.ResolvedText)] = [:]

        // White-key notes first so black-key notes (narrower, on the boundary) sit on top.
        let ordered = indices.filter { !notes[$0].isBlackKey } + indices.filter { notes[$0].isBlackKey }
        for index in ordered {
            let note = notes[index]
            let rect = layout.rect(for: note, keyboard: keyboard)
                .insetBy(dx: Theme.noteHorizontalInset, dy: 0.5)
            guard rect.height > 0, rect.width > 0 else { continue }

            let radius = min(Theme.noteCornerRadius, rect.width / 2, rect.height / 2)
            let shape = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
            context.fill(shape, with: .color(Theme.noteColor(staff: note.staff, isBlackKey: note.isBlackKey)))
            context.stroke(shape, with: .color(Theme.noteOutline), lineWidth: 1)

            guard rect.height >= fontSize + 6 else { continue }
            let label = labelCache[note.spelledName] ?? {
                let font = Font.system(size: fontSize, weight: .heavy, design: .rounded)
                let resolved = (
                    fill: context.resolve(Text(note.spelledName).font(font).foregroundStyle(.white)),
                    outline: context.resolve(Text(note.spelledName).font(font).foregroundStyle(.black.opacity(0.8))))
                labelCache[note.spelledName] = resolved
                return resolved
            }()
            let anchor = CGPoint(x: rect.midX, y: rect.maxY - fontSize * 0.5 - 5)
            for (dx, dy) in [(-1.0, 0.0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)] {
                context.draw(label.outline, at: CGPoint(x: anchor.x + dx, y: anchor.y + dy))
            }
            context.draw(label.fill, at: anchor)
        }
    }

    // MARK: Keyboard

    private func drawKeyboard(in context: inout GraphicsContext, keyboard: KeyboardLayout, rect: CGRect,
                              activeColors: [Int: Color]) {
        let whiteLabelSize = min(14, max(8, keyboard.whiteKeyWidth * 0.42))
        let blackLabelSize = min(11, max(7, keyboard.blackKeyWidth * 0.5))

        for midi in keyboard.whiteKeys {
            let key = keyboard.keyFrame(midi)
            let keyRect = CGRect(x: key.x, y: rect.minY, width: key.width, height: rect.height)
            let shape = Path(roundedRect: keyRect.insetBy(dx: 0.5, dy: 0), cornerRadii:
                RectangleCornerRadii(bottomLeading: 4, bottomTrailing: 4))
            if let active = activeColors[midi] {
                context.fill(shape, with: .color(active))
            } else {
                context.fill(shape, with: .linearGradient(
                    Gradient(colors: [Theme.whiteKey, Theme.whiteKeyBottom]),
                    startPoint: CGPoint(x: keyRect.midX, y: keyRect.minY),
                    endPoint: CGPoint(x: keyRect.midX, y: keyRect.maxY)))
            }
            context.stroke(shape, with: .color(Theme.whiteKeySeparator), lineWidth: 1)

            let label = context.resolve(Text(KeyboardLayout.label(midi))
                .font(.system(size: whiteLabelSize, weight: .semibold, design: .rounded))
                .foregroundStyle(activeColors[midi] != nil ? Color.white : Theme.whiteKeyLabel))
            context.draw(label, at: CGPoint(x: keyRect.midX, y: keyRect.maxY - whiteLabelSize - 2))
        }

        let blackHeight = rect.height * KeyboardLayout.blackKeyHeightRatio
        for midi in keyboard.blackKeys {
            let key = keyboard.keyFrame(midi)
            let keyRect = CGRect(x: key.x, y: rect.minY, width: key.width, height: blackHeight)
            let shape = Path(roundedRect: keyRect, cornerRadii:
                RectangleCornerRadii(bottomLeading: 3, bottomTrailing: 3))
            if let active = activeColors[midi] {
                context.fill(shape, with: .color(active))
            } else {
                context.fill(shape, with: .linearGradient(
                    Gradient(colors: [Theme.blackKeyTop, Theme.blackKeyBottom]),
                    startPoint: CGPoint(x: keyRect.midX, y: keyRect.minY),
                    endPoint: CGPoint(x: keyRect.midX, y: keyRect.maxY)))
            }
            context.stroke(shape, with: .color(.black), lineWidth: 1)

            let label = context.resolve(Text(KeyboardLayout.label(midi))
                .font(.system(size: blackLabelSize, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.blackKeyLabel))
            context.draw(label, at: CGPoint(x: keyRect.midX, y: keyRect.maxY - blackLabelSize - 2))
        }
    }

    private func drawHitLine(in context: inout GraphicsContext, y: CGFloat, width: CGFloat,
                             keyboard: KeyboardLayout, activeColors: [Int: Color]) {
        // Soft glow on the line above each pressed key.
        if !activeColors.isEmpty {
            context.drawLayer { glow in
                glow.addFilter(.blur(radius: 8))
                for (midi, color) in activeColors {
                    let key = keyboard.keyFrame(midi)
                    let glowRect = CGRect(x: key.x - 4, y: y - 10, width: key.width + 8, height: 20)
                    glow.fill(Path(ellipseIn: glowRect), with: .color(color.opacity(0.9)))
                }
            }
        }
        let line = Path(CGRect(x: 0, y: y - Theme.hitLineWidth / 2, width: width, height: Theme.hitLineWidth))
        context.fill(line, with: .color(Theme.hitLine))
    }
}
