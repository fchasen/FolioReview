#if os(macOS)
import XCTest
@testable import FolioReview
import FolioModel

final class FolioCommentHoverTests: XCTestCase {
    private func cell(
        _ id: String,
        line: Int,
        side: AnchorRange.Side = .newFile,
        contextOldLine: Int? = nil,
        y: CGFloat
    ) -> FolioSelectableCell {
        FolioSelectableCell(
            id: id,
            line: line,
            side: side,
            contextOldLine: contextOldLine,
            frame: CGRect(x: 0, y: y, width: 400, height: 15)
        )
    }

    func testPointerResolvesCellOnceOriginIsKnown() {
        let registry = FolioSelectableCellRegistry()
        registry.update(cell("a", line: 1, y: 0))
        registry.update(cell("b", line: 2, y: 15))
        let tracker = FolioCommentHoverTracker()

        tracker.pointerMoved(to: CGPoint(x: 50, y: 120), in: registry)
        XCTAssertNil(tracker.hoveredCell)

        tracker.originChanged(to: CGPoint(x: 0, y: 100))
        XCTAssertEqual(tracker.hoveredCell?.id, "b")
    }

    func testScrollingUnderStationaryPointerMovesHoveredCell() {
        let registry = FolioSelectableCellRegistry()
        registry.update(cell("a", line: 1, y: 0))
        registry.update(cell("b", line: 2, y: 15))
        registry.update(cell("c", line: 3, y: 30))
        let tracker = FolioCommentHoverTracker()
        tracker.originChanged(to: .zero)
        tracker.pointerMoved(to: CGPoint(x: 50, y: 5), in: registry)
        XCTAssertEqual(tracker.hoveredCell?.id, "a")

        tracker.originChanged(to: CGPoint(x: 0, y: -15))
        XCTAssertEqual(tracker.hoveredCell?.id, "b")

        tracker.originChanged(to: CGPoint(x: 0, y: -30))
        XCTAssertEqual(tracker.hoveredCell?.id, "c")

        tracker.originChanged(to: CGPoint(x: 0, y: -60))
        XCTAssertNil(tracker.hoveredCell)
    }

    func testCellChangesRefreshHoveredCell() {
        let registry = FolioSelectableCellRegistry()
        let tracker = FolioCommentHoverTracker()
        tracker.originChanged(to: .zero)
        tracker.pointerMoved(to: CGPoint(x: 50, y: 20), in: registry)
        XCTAssertNil(tracker.hoveredCell)

        registry.update(cell("a", line: 1, y: 15))
        XCTAssertEqual(tracker.hoveredCell?.id, "a")

        registry.update(cell("a", line: 1, y: 40))
        XCTAssertNil(tracker.hoveredCell)
    }

    func testPointerExitClearsHoveredCell() {
        let registry = FolioSelectableCellRegistry()
        registry.update(cell("a", line: 1, y: 0))
        let tracker = FolioCommentHoverTracker()
        tracker.originChanged(to: .zero)
        tracker.pointerMoved(to: CGPoint(x: 50, y: 5), in: registry)
        XCTAssertEqual(tracker.hoveredCell?.id, "a")

        tracker.pointerExited()
        XCTAssertNil(tracker.hoveredCell)

        registry.update(cell("b", line: 2, y: 0))
        XCTAssertNil(tracker.hoveredCell)
    }

    func testHiddenCellsReturnWhenShownAgain() {
        let registry = FolioSelectableCellRegistry()
        let original = cell("a", line: 1, y: 0)
        registry.update(original)

        registry.hide(id: "a")
        XCTAssertTrue(registry.cells.isEmpty)
        XCTAssertNil(registry.cell(at: CGPoint(x: 10, y: 5)))

        registry.show(id: "a")
        XCTAssertEqual(registry.cells, [original])
        XCTAssertEqual(registry.cell(at: CGPoint(x: 10, y: 5)), original)
    }

    func testMarksHideCreateButtonIncludingContextOldSide() {
        let marks = FolioCommentMarkIndex([
            FolioCommentMark(id: "new", side: .newFile, line: 4),
            FolioCommentMark(id: "old", side: .oldFile, line: 9)
        ])

        XCTAssertTrue(marks.hasMark(for: cell("n4", line: 4, y: 0)))
        XCTAssertFalse(marks.hasMark(for: cell("o4", line: 4, side: .oldFile, y: 0)))
        XCTAssertTrue(marks.hasMark(for: cell("ctx", line: 10, contextOldLine: 9, y: 0)))
        XCTAssertFalse(marks.hasMark(for: cell("ctx2", line: 11, contextOldLine: 10, y: 0)))
    }
}
#endif
