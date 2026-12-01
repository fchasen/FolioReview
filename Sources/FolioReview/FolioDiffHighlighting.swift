import Foundation
import FolioModel
import FolioHighlight

final class FolioDiffHighlighting: Sendable {
    static let estimatedTreeBytesPerUTF16 = 24

    private let lineRanges: [NSRange]
    private let session: FolioHighlighter.Session

    init(session: FolioHighlighter.Session, lineRanges: [NSRange]) {
        self.session = session
        self.lineRanges = lineRanges
    }

    var estimatedByteCost: Int {
        64 + session.utf16Length * Self.estimatedTreeBytesPerUTF16
    }

    func runsByLine(for lines: IndexSet) -> [Int: [FolioHighlighter.Run]] {
        let chunks = lines.rangeView.compactMap { range -> Range<Int>? in
            let clamped = range.clamped(to: 0..<lineRanges.count)
            return clamped.isEmpty ? nil : clamped
        }
        guard !chunks.isEmpty else { return [:] }

        let chunkRanges = chunks.map { chunk in
            let first = lineRanges[chunk.lowerBound]
            let last = lineRanges[chunk.upperBound - 1]
            return NSRange(location: first.location, length: NSMaxRange(last) - first.location)
        }
        let results = session.runs(in: chunkRanges)

        var runsByLine: [Int: [FolioHighlighter.Run]] = [:]
        var resultIndex = 0
        for (chunk, chunkRange) in zip(chunks, chunkRanges) {
            while resultIndex < results.count, NSMaxRange(results[resultIndex].range) < NSMaxRange(chunkRange) {
                resultIndex += 1
            }
            guard resultIndex < results.count,
                  results[resultIndex].range.location <= chunkRange.location else { continue }
            FolioRenderArtifactBuilder.bucketRuns(
                results[resultIndex].runs,
                lineRanges: lineRanges,
                lines: chunk
            ) { line, run in
                runsByLine[line, default: []].append(run)
            }
        }
        return runsByLine
    }
}

extension FolioDiffHighlighting: Equatable {
    static func == (lhs: FolioDiffHighlighting, rhs: FolioDiffHighlighting) -> Bool {
        lhs === rhs
    }
}

enum FolioDiffVisibility {
    static let progressiveCap = 800

    struct ProgressiveCap: Equatable {
        let cutSectionIdx: Int
        let cappedEnd: Int
        let hiddenLineCount: Int
    }

    static func progressiveCap(
        for sections: [FoldedDiff.Section],
        cap: Int = progressiveCap
    ) -> ProgressiveCap? {
        var totalLines = 0
        for s in sections {
            if case let .lines(start, end) = s {
                totalLines += end - start + 1
            }
        }
        guard totalLines > cap else { return nil }

        var soFar = 0
        for (i, s) in sections.enumerated() {
            guard case let .lines(start, end) = s else { continue }
            let size = end - start + 1
            if soFar + size <= cap {
                soFar += size
                continue
            }
            let remaining = cap - soFar
            let cappedEnd = remaining > 0 ? start + remaining - 1 : start - 1
            var hiddenInLater = 0
            for j in (i + 1)..<sections.count {
                if case let .lines(s2, e2) = sections[j] {
                    hiddenInLater += e2 - s2 + 1
                }
            }
            return ProgressiveCap(
                cutSectionIdx: i,
                cappedEnd: cappedEnd,
                hiddenLineCount: (end - cappedEnd) + hiddenInLater
            )
        }
        return nil
    }

    static func foldedLines(
        sections: [FoldedDiff.Section],
        gapStates: [Int: FolioView.GapRevealState] = [:],
        capExpanded: Bool = false,
        cap: Int = progressiveCap
    ) -> IndexSet {
        let capInfo = capExpanded ? nil : progressiveCap(for: sections, cap: cap)
        var lines = IndexSet()
        for (idx, section) in sections.enumerated() {
            if let capInfo, idx > capInfo.cutSectionIdx { break }
            switch section {
            case let .lines(start, end):
                let cappedEnd = capInfo.flatMap { $0.cutSectionIdx == idx ? $0.cappedEnd : nil } ?? end
                if cappedEnd >= start {
                    lines.insert(integersIn: start...cappedEnd)
                }
            case let .gap(start, end):
                let state = gapStates[start] ?? FolioView.GapRevealState()
                let totalSize = end - start + 1
                if state.revealedFromTop + state.revealedFromBottom >= totalSize {
                    lines.insert(integersIn: start...end)
                    continue
                }
                if state.revealedFromTop > 0 {
                    lines.insert(integersIn: start..<(start + state.revealedFromTop))
                }
                if state.revealedFromBottom > 0 {
                    lines.insert(integersIn: (end - state.revealedFromBottom + 1)...end)
                }
            }
        }
        return lines
    }

    static func anchoredLines(bounds: SnippetBounds) -> IndexSet {
        guard !bounds.isEmpty else { return IndexSet() }
        return IndexSet(integersIn: bounds.startIndex...bounds.endIndex)
    }
}
