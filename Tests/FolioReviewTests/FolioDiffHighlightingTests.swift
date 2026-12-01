import XCTest
@testable import FolioReview
import FolioHighlight
import FolioModel

final class FolioDiffHighlightingTests: XCTestCase {
    func testInitialArtifactHighlightsOnlyShownLines() throws {
        let hunk = makeHunk()
        let diff = try makeDiff(hunk)
        let shown = FolioDiffVisibility.foldedLines(sections: diff.foldedSections)
        let expected = fullRunsByLine(hunk, lineRanges: diff.lineRanges)

        XCTAssertNotNil(diff.highlighting)
        XCTAssertEqual(diff.highlightedLines, shown)
        XCTAssertLessThan(shown.count, hunk.lines.count)
        for index in hunk.lines.indices {
            if shown.contains(index) {
                XCTAssertEqual(diff.runsByLine[index], expected[index], "line \(index)")
            } else {
                XCTAssertTrue(diff.runsByLine[index].isEmpty, "line \(index)")
            }
        }
    }

    func testRevealingGapHighlightsExactlyTheRevealedLines() throws {
        let hunk = makeHunk()
        let artifact = FolioRenderArtifactBuilder.full(
            content: .diff(hunk, anchor: nil, mode: .unified),
            contextLines: 3,
            path: "example.js",
            theme: .light
        )
        guard case let .diff(diff) = artifact.kind else {
            return XCTFail("Expected diff artifact")
        }
        let highlighting = try XCTUnwrap(diff.highlighting)
        let expected = fullRunsByLine(hunk, lineRanges: diff.lineRanges)
        guard case let .gap(gapStart, gapEnd) = try XCTUnwrap(diff.foldedSections.first(where: {
            if case let .gap(start, _) = $0 { return start > 0 }
            return false
        })) else {
            return XCTFail("Expected a middle gap")
        }

        let before = FolioDiffVisibility.foldedLines(sections: diff.foldedSections)
        let after = FolioDiffVisibility.foldedLines(
            sections: diff.foldedSections,
            gapStates: [gapStart: FolioView.GapRevealState(revealedFromTop: 0, revealedFromBottom: 20)]
        )
        let missing = diff.unhighlightedLines(in: after)
        XCTAssertEqual(missing, IndexSet(integersIn: (gapEnd - 19)...gapEnd))
        XCTAssertEqual(after.subtracting(before), missing)

        let runs = highlighting.runsByLine(for: missing)
        XCTAssertTrue(Set(runs.keys).isSubset(of: Set(missing)))
        let merged = artifact.mergingHighlights(runs, lines: missing)
        guard case let .diff(mergedDiff) = merged.kind else {
            return XCTFail("Expected diff artifact")
        }

        XCTAssertEqual(mergedDiff.highlightedLines, after)
        XCTAssertTrue(mergedDiff.unhighlightedLines(in: after).isEmpty)
        for index in hunk.lines.indices {
            if after.contains(index) {
                XCTAssertEqual(mergedDiff.runsByLine[index], expected[index], "line \(index)")
            } else {
                XCTAssertTrue(mergedDiff.runsByLine[index].isEmpty, "line \(index)")
            }
            if !missing.contains(index) {
                XCTAssertEqual(mergedDiff.runsByLine[index], diff.runsByLine[index], "line \(index)")
            }
        }
        XCTAssertTrue(missing.contains { !mergedDiff.runsByLine[$0].isEmpty })
    }

    func testRevealedLineInsideBlockCommentStartingInHiddenLinesIsColored() throws {
        let hunk = makeHunk()
        let diff = try makeDiff(hunk)
        let highlighting = try XCTUnwrap(diff.highlighting)
        let commentLine = try XCTUnwrap(hunk.lines.firstIndex { $0.text.contains("comment body 2") })
        XCTAssertFalse(diff.highlightedLines.contains(commentLine))
        XCTAssertFalse(diff.highlightedLines.contains(commentLine - 1))

        let runs = highlighting.runsByLine(for: IndexSet(integer: commentLine))
        let commentRuns = try XCTUnwrap(runs[commentLine])

        XCTAssertEqual(commentRuns, fullRunsByLine(hunk, lineRanges: diff.lineRanges)[commentLine])
        XCTAssertTrue(commentRuns.contains { $0.range.location < diff.lineRanges[commentLine].location })
    }

    func testAnchoredArtifactHighlightsOnlyTheSnippetWindow() throws {
        let hunk = makeHunk()
        let anchor = AnchorRange(line: 30, length: 1, side: .newFile)
        let bounds = SnippetWindow.bounds(hunk: hunk, anchor: anchor, contextAbove: 3, contextBelow: 3)
        let window = FolioDiffVisibility.anchoredLines(bounds: bounds)
        let artifact = FolioRenderArtifactBuilder.full(
            content: .diff(hunk, anchor: anchor, mode: .unified),
            contextLines: 3,
            path: "example.js",
            theme: .light,
            visibleLines: window
        )
        guard case let .diff(diff) = artifact.kind else {
            return XCTFail("Expected diff artifact")
        }

        XCTAssertEqual(window.count, 7)
        XCTAssertEqual(diff.highlightedLines, window)
        for index in hunk.lines.indices where !window.contains(index) {
            XCTAssertTrue(diff.runsByLine[index].isEmpty, "line \(index)")
        }
        XCTAssertTrue(window.contains { !diff.runsByLine[$0].isEmpty })

        let grown = FolioDiffVisibility.anchoredLines(bounds: SnippetWindow.bounds(
            hunk: hunk,
            anchor: anchor,
            contextAbove: 13,
            contextBelow: 3
        ))
        XCTAssertEqual(diff.unhighlightedLines(in: grown), grown.subtracting(window))
    }

    func testDiffWithoutHighlighterHasNothingToHighlight() throws {
        let hunk = makeHunk()
        let artifact = FolioRenderArtifactBuilder.full(
            content: .diff(hunk, anchor: nil, mode: .unified),
            contextLines: 3,
            path: "notes.unknownextension",
            theme: .light
        )
        guard case let .diff(diff) = artifact.kind else {
            return XCTFail("Expected diff artifact")
        }

        XCTAssertNil(diff.highlighting)
        XCTAssertTrue(diff.unhighlightedLines(in: IndexSet(integersIn: hunk.lines.indices)).isEmpty)
    }

    private func makeDiff(_ hunk: DiffHunk) throws -> FolioRenderArtifact.Diff {
        let artifact = FolioRenderArtifactBuilder.full(
            content: .diff(hunk, anchor: nil, mode: .unified),
            contextLines: 3,
            path: "example.js",
            theme: .light
        )
        guard case let .diff(diff) = artifact.kind else {
            throw XCTSkip("Expected diff artifact")
        }
        return diff
    }

    private func fullRunsByLine(_ hunk: DiffHunk, lineRanges: [NSRange]) -> [[FolioHighlighter.Run]] {
        let runs = FolioRenderArtifactBuilder.computeRuns(
            path: "example.js",
            content: .diff(hunk, anchor: nil, mode: .unified),
            theme: .light
        )
        var runsByLine = Array(repeating: [FolioHighlighter.Run](), count: lineRanges.count)
        FolioRenderArtifactBuilder.bucketRuns(runs, lineRanges: lineRanges, lines: lineRanges.indices) { line, run in
            runsByLine[line].append(run)
        }
        return runsByLine
    }

    private func makeHunk() -> DiffHunk {
        var source: [String] = []
        for index in 0..<40 {
            source.append("const value\(index) = compute(\(index), \"label \(index)\");")
        }
        source.append("/*")
        for index in 0..<30 {
            source.append(" * comment body \(index)")
        }
        source.append(" */")
        for index in 0..<40 {
            source.append("function helper\(index)(input) { return input + \(index); }")
        }

        var lines: [DiffLine] = []
        var oldNumber = 1
        var newNumber = 1
        for (index, text) in source.enumerated() {
            if index == 5 || index == 100 {
                lines.append(DiffLine(kind: .deletion, oldNumber: oldNumber, newNumber: nil, text: text))
                lines.append(DiffLine(kind: .addition, oldNumber: nil, newNumber: newNumber, text: text + " // changed"))
            } else {
                lines.append(DiffLine(kind: .context, oldNumber: oldNumber, newNumber: newNumber, text: text))
            }
            oldNumber += 1
            newNumber += 1
        }
        return DiffHunk(oldStart: 1, newStart: 1, lines: lines)
    }
}
