import AppKit
import XCTest
@testable import PaintCore

final class CanvasResourceTests: XCTestCase {
    private final class FixtureWindow: NSWindow {
        override var isKeyWindow: Bool { true }
    }

    func testHoverUsesSmallNoninteractiveOverlayAndHideKeepsWork() async throws {
        try await MainActor.run {
            _ = NSApplication.shared
            let engine = PaintEngine(width: 960, height: 640)
            engine.setTool(.brush)
            engine.beginStroke(at: CGPoint(x: 80, y: 70))
            engine.endStroke()
            let view = NativePaintView(engine: engine)
            let window = FixtureWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = view
            defer { window.contentView = nil }
            let overlay = try XCTUnwrap(view.subviews.compactMap { $0 as? CanvasBrushOverlayView }.first)
            let revision = engine.renderVersion
            let pixels = engine.bitmap.pixels
            for x in [30, 50, 90] {
                let point = CGPoint(x: x, y: 72)
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: .mouseMoved, location: view.convert(point, to: nil),
                    modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                    clickCount: 0, pressure: 0))
                view.mouseMoved(with: event)
                XCTAssertFalse(overlay.isHidden)
                XCTAssertLessThan(overlay.frame.width, 100)
                XCTAssertEqual(overlay.frame.midX, point.x, accuracy: 0.01)
                XCTAssertNil(overlay.hitTest(point))
            }
            view.setEditorVisible(false)
            XCTAssertTrue(overlay.isHidden)
            XCTAssertNil(view.layer?.contents)
            view.setEditorVisible(true)
            XCTAssertTrue(view.needsDisplay)
            XCTAssertEqual(engine.renderVersion, revision)
            XCTAssertEqual(engine.bitmap.pixels, pixels)
            XCTAssertTrue(engine.canUndo)
            XCTAssertTrue(engine.isDirty)
        }
    }
}
