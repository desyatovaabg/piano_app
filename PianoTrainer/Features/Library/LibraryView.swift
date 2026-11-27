import SwiftUI

/// List of imported pieces. Empty until M4 adds import and persistence.
struct LibraryView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No Pieces Yet",
                systemImage: "pianokeys",
                description: Text("Import a PDF, MusicXML or MIDI file to get started.")
            )
            .navigationTitle("Library")
        }
    }
}

#Preview(traits: .landscapeLeft) {
    LibraryView()
        .preferredColorScheme(.dark)
}
