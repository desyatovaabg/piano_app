import Testing
import ZIPFoundation
@testable import PianoTrainer

struct SmokeTests {
    @Test func testTargetLinksAppAndZIPFoundation() {
        // Confirms the test target can see the app module and the ZIPFoundation package.
        _ = LibraryView()
        _ = Archive.self
    }
}
