import Foundation
import FolioModel

public enum SourceHunk {
    public static let defaultSourcePath: String = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Sources/FolioReview/FolioView.swift")
        .path

    public static func load(path: String) -> String {
        do {
            return try String(contentsOfFile: path, encoding: .utf8)
        } catch {
            fail("cannot read \(path): \(error.localizedDescription)")
        }
    }

    public static func make(source: String, every: Int, seed: Int) -> DiffHunk {
        var corpus = ""
        for (index, line) in source.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            if (index + seed) % every == 0 {
                corpus += "-\(line)\n+\(line) // changed\n"
            } else {
                corpus += " \(line)\n"
            }
        }
        return UnifiedDiffParser.parse(corpus: corpus, oldStart: 1, newStart: 1)
    }

    public static func synthetic(lineCount: Int, changes: Set<Int>) -> DiffHunk {
        var corpus = ""
        for index in 1...lineCount {
            if changes.contains(index) {
                corpus += "-  const oldValue\(index) = compute(\(index));\n"
                corpus += "+  const newValue\(index) = compute(\(index));\n"
            } else {
                corpus += "   line \(index) of context;\n"
            }
        }
        return UnifiedDiffParser.parse(corpus: corpus, oldStart: 1, newStart: 1)
    }
}
