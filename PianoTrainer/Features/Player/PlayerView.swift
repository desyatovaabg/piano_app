import SwiftUI

/// Full-screen falling-notes player. In M2 it shows a static frame at `currentBeat`;
/// scrolling and auto-play come in M3.
struct PlayerView: View {
    let prepared: PreparedScore
    @State private var currentBeat: Double = 0
    @Environment(\.dismiss) private var dismiss

    init(score: Score) {
        prepared = PreparedScore(score)
    }

    var body: some View {
        FallingNotesCanvas(prepared: prepared, currentBeat: currentBeat)
            .ignoresSafeArea()
            .overlay(alignment: .topLeading) { overlay }
            .toolbar(.hidden, for: .navigationBar)
            .statusBarHidden()
            .persistentSystemOverlays(.hidden)
    }

    private var overlay: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("Back")

            VStack(alignment: .leading, spacing: 0) {
                Text(prepared.score.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("\(Int(prepared.score.tempoBPM.rounded())) BPM")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial, in: Capsule())
        .foregroundStyle(.white)
        .padding(.leading, 8)
        .padding(.top, 8)
    }
}

#Preview("Two staves", traits: .landscapeLeft) {
    if let url = Bundle.main.url(forResource: "two_staves", withExtension: "musicxml"),
       let score = try? MusicXMLImporter.importScore(from: url) {
        PlayerView(score: score)
    } else {
        Text("Sample two_staves.musicxml not found")
    }
}
