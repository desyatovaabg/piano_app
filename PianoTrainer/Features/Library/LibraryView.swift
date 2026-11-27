import SwiftUI

/// List of imported pieces. Import and persistence come in M4; until then debug builds
/// list the bundled sample files so the player can be tried on the device.
struct LibraryView: View {
    @State private var path: [URL] = []

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Library")
                .navigationDestination(for: URL.self) { url in
                    SampleLoaderView(url: url)
                }
        }
        .onAppear(perform: openSampleFromLaunchArguments)
    }

    @ViewBuilder
    private var content: some View {
        #if DEBUG
        List {
            Section("Samples (debug)") {
                ForEach(Self.sampleURLs, id: \.self) { url in
                    NavigationLink(value: url) {
                        Label(url.lastPathComponent, systemImage: "music.note")
                    }
                }
            }
        }
        #else
        emptyState
        #endif
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "No Pieces Yet",
            systemImage: "pianokeys",
            description: Text("Import a PDF, MusicXML or MIDI file to get started.")
        )
    }

    static var sampleURLs: [URL] {
        ["musicxml", "mxl", "mid"]
            .flatMap { Bundle.main.urls(forResourcesWithExtension: $0, subdirectory: nil) ?? [] }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// `-openSample two_staves` opens that sample at launch (used for screenshots during development).
    private func openSampleFromLaunchArguments() {
        #if DEBUG
        guard path.isEmpty,
              let name = UserDefaults.standard.string(forKey: "openSample"),
              let url = Self.sampleURLs.first(where: { $0.deletingPathExtension().lastPathComponent == name })
        else { return }
        path = [url]
        #endif
    }
}

/// Parses a bundled sample and shows it in the player, or shows the error.
private struct SampleLoaderView: View {
    let url: URL

    var body: some View {
        switch Result(catching: { try MusicXMLImporter.importScore(from: url) }) {
        case .success(let score):
            PlayerView(score: score)
        case .failure(let error):
            ContentUnavailableView(
                "Could Not Open \(url.lastPathComponent)",
                systemImage: "exclamationmark.triangle",
                description: Text(error.localizedDescription))
        }
    }
}

#Preview(traits: .landscapeLeft) {
    LibraryView()
        .preferredColorScheme(.dark)
}
