import XCTest
@testable import FolioHighlight

final class InheritedQueryTests: XCTestCase {
    private func coloredText(_ source: String, _ language: CodeLanguage) -> Set<String> {
        let runs = FolioHighlighter(theme: .light).runs(for: source, language: language)
        let ns = source as NSString
        return Set(runs.map { ns.substring(with: $0.range) })
    }

    func testCppInheritsCHighlights() {
        let colored = coloredText("int main() {\n    return 0;\n}\n", .cpp)
        XCTAssertTrue(colored.contains("return"))
        XCTAssertTrue(colored.contains("int"))
    }

    func testCppKeepsItsOwnHighlights() {
        let colored = coloredText("std::string name = ns::make();\n", .cpp)
        XCTAssertTrue(colored.contains("make"))
    }

    func testTypeScriptInheritsJavaScriptHighlights() {
        let colored = coloredText("const greet = function (name: string) { return name; };\n", .typescript)
        XCTAssertTrue(colored.contains("const"))
        XCTAssertTrue(colored.contains("return"))
        XCTAssertTrue(colored.contains("string"))
    }

    func testIncrementalSessionUsesInheritedQuery() {
        let highlighter = FolioHighlighter(theme: .light)
        let source = "int main() {\n    return 0;\n}\n"
        let ns = source as NSString
        let colored = Set(highlighter.reset(text: source, language: .cpp).map { ns.substring(with: $0.range) })
        XCTAssertTrue(colored.contains("return"))
    }
}
