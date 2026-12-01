import XCTest
@testable import FolioHighlight

final class RangeRestrictedHighlightingTests: XCTestCase {
    private let source = """
    import { thing } from "./thing.js";

    /*
     * A block comment that starts above the requested lines
     * and keeps going for a while
     * before it finally ends.
     */
    function render(value) {
      const label = `first line
    second line ${value}
    third line`;
      return label.length > 0 ? label : null;
    }

    class Widget extends Base {
      constructor() {
        super();
        this.count = 42;
      }
    }
    """

    func testRestrictedRunsMatchFullRunsOnRequestedLines() throws {
        let highlighter = FolioHighlighter(theme: .light)
        let full = highlighter.runs(for: source, language: .javascript)
        let lineRanges = makeLineRanges(source)
        let requested = [4, 5, 9, 10, 15, 18]

        let results = highlighter.runs(
            for: source,
            language: .javascript,
            in: requested.map { lineRanges[$0] }
        )

        XCTAssertEqual(results.count, requested.count)
        for (line, result) in zip(requested, results) {
            XCTAssertEqual(result.range, lineRanges[line])
            XCTAssertEqual(
                runs(result.runs, intersecting: lineRanges[line]),
                runs(full, intersecting: lineRanges[line]),
                "line \(line)"
            )
        }
    }

    func testRestrictedRunsColorLinesInsideNodesStartingAboveTheRange() throws {
        let highlighter = FolioHighlighter(theme: .light)
        let lineRanges = makeLineRanges(source)
        let commentLine = 4
        let templateLine = 9

        let results = highlighter.runs(
            for: source,
            language: .javascript,
            in: [lineRanges[commentLine], lineRanges[templateLine]]
        )

        XCTAssertEqual(results.count, 2)
        let commentRuns = runs(results[0].runs, intersecting: lineRanges[commentLine])
        let templateRuns = runs(results[1].runs, intersecting: lineRanges[templateLine])
        XCTAssertFalse(commentRuns.isEmpty)
        XCTAssertFalse(templateRuns.isEmpty)
        XCTAssertTrue(commentRuns.contains { $0.range.location < lineRanges[commentLine].location })
        XCTAssertTrue(templateRuns.contains { $0.range.location < lineRanges[templateLine].location })
    }

    func testRestrictedRunsOverMultiLineRangeMatchFullRuns() throws {
        let highlighter = FolioHighlighter(theme: .light)
        let full = highlighter.runs(for: source, language: .javascript)
        let lineRanges = makeLineRanges(source)
        let span = NSRange(
            location: lineRanges[5].location,
            length: NSMaxRange(lineRanges[11]) - lineRanges[5].location
        )

        let results = highlighter.runs(for: source, language: .javascript, in: [span])

        XCTAssertEqual(results.count, 1)
        for line in 5...11 {
            XCTAssertEqual(
                runs(results[0].runs, intersecting: lineRanges[line]),
                runs(full, intersecting: lineRanges[line]),
                "line \(line)"
            )
        }
    }

    func testMergedRangesJoinsOverlappingAndTouchingRangesAndDropsEmptyOnes() {
        let merged = FolioHighlighter.mergedRanges([
            NSRange(location: 20, length: 5),
            NSRange(location: 0, length: 4),
            NSRange(location: 4, length: 3),
            NSRange(location: 22, length: 10),
            NSRange(location: 40, length: 0),
            NSRange(location: 50, length: 20)
        ], clampedTo: 60)

        XCTAssertEqual(merged, [
            NSRange(location: 0, length: 7),
            NSRange(location: 20, length: 12),
            NSRange(location: 50, length: 10)
        ])
    }

    func testSessionReturnsTheSameRunsWhenQueriedConcurrently() throws {
        let highlighter = FolioHighlighter(theme: .light)
        let session = try XCTUnwrap(highlighter.makeSession(for: source, language: .javascript))
        let lineRanges = makeLineRanges(source)
        let expected = lineRanges.map { session.runs(in: [$0]) }
        let iterations = 64
        let results = UnsafeMutableBufferPointer<[FolioHighlighter.RangeRuns]>.allocate(capacity: iterations)
        results.initialize(repeating: [])
        defer { results.deallocate() }

        DispatchQueue.concurrentPerform(iterations: iterations) { index in
            results[index] = session.runs(in: [lineRanges[index % lineRanges.count]])
        }

        for index in 0..<iterations {
            XCTAssertEqual(results[index], expected[index % lineRanges.count])
        }
    }

    private func runs(_ runs: [FolioHighlighter.Run], intersecting line: NSRange) -> [FolioHighlighter.Run] {
        runs
            .filter { NSIntersectionRange($0.range, line).length > 0 }
            .sorted {
                if $0.range.location == $1.range.location {
                    return $0.range.length < $1.range.length
                }
                return $0.range.location < $1.range.location
            }
    }

    private func makeLineRanges(_ text: String) -> [NSRange] {
        var ranges: [NSRange] = []
        var location = 0
        for line in text.components(separatedBy: "\n") {
            let length = (line as NSString).length
            ranges.append(NSRange(location: location, length: length))
            location += length + 1
        }
        return ranges
    }
}
