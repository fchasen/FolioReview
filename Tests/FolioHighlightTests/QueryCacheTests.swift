import XCTest
@testable import FolioHighlight

final class QueryCacheTests: XCTestCase {
    private let samples: [(String, CodeLanguage)] = [
        ("int main() {\n    return 0;\n}\n", .cpp),
        ("const greet = function (name: string) { return name; };\n", .typescript),
        ("const x = 1;\nfunction f() { return x; }\n", .javascript),
        ("fn main() {\n    let x = 1;\n}\n", .rust)
    ]

    func testConcurrentRunsMatchSerialRuns() {
        let expected = samples.map { FolioHighlighter(theme: .light).runs(for: $0.0, language: $0.1) }
        let iterations = 64
        let results = UnsafeMutableBufferPointer<[FolioHighlighter.Run]>.allocate(capacity: iterations)
        results.initialize(repeating: [])
        defer { results.deallocate() }

        DispatchQueue.concurrentPerform(iterations: iterations) { index in
            let sample = samples[index % samples.count]
            results[index] = FolioHighlighter(theme: .light).runs(for: sample.0, language: sample.1)
        }

        for index in 0..<iterations {
            XCTAssertEqual(results[index], expected[index % samples.count])
            XCTAssertFalse(results[index].isEmpty)
        }
    }

    func testResetAndRunsAgree() {
        let source = "int main() {\n    return 0;\n}\n"
        let viaRuns = FolioHighlighter(theme: .light).runs(for: source, language: .cpp)
        let viaReset = FolioHighlighter(theme: .light).reset(text: source, language: .cpp)
        XCTAssertEqual(viaRuns, viaReset)
    }
}
