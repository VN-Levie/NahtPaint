import XCTest
@testable import NahtPaint

final class UpdateSafetyTests: XCTestCase {
    func testHiddenDirtyDocumentBlocksUpdateEvenWhenAnotherDocumentIsActive() async {
        await MainActor.run {
            let workspace = EditorWorkspace()
            let hidden = workspace.newDocument(show: false)
            let active = workspace.newDocument(show: false)
            XCTAssertNil(workspace.blockingUpdate)
            hidden.engine.markUnsaved()
            XCTAssertTrue(workspace.activeController === active)
            XCTAssertTrue(workspace.blockingUpdate === hidden)
            XCTAssertTrue(hidden.engine.isDirty)
        }
    }
}
