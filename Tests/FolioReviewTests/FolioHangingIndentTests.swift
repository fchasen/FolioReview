import XCTest
import SwiftUI
import FolioHighlight
@testable import FolioReview

#if canImport(AppKit)
private typealias ForegroundColorKey = AttributeScopes.AppKitAttributes.ForegroundColorAttribute
#elseif canImport(UIKit)
private typealias ForegroundColorKey = AttributeScopes.UIKitAttributes.ForegroundColorAttribute
#endif

final class FolioHangingIndentTests: XCTestCase {
    func testContentProposalRemovesOffsetFromWidth() {
        XCTAssertEqual(FolioHangingIndentLayout.contentProposal(width: 400, offset: 80).width, 320)
        XCTAssertNil(FolioHangingIndentLayout.contentProposal(width: 400, offset: 80).height)
    }

    func testContentProposalNeverGoesNegative() {
        XCTAssertEqual(FolioHangingIndentLayout.contentProposal(width: 40, offset: 80).width, 0)
    }

    func testContentProposalKeepsUnspecifiedWidth() {
        XCTAssertNil(FolioHangingIndentLayout.contentProposal(width: nil, offset: 80).width)
    }

    func testCappedOffsetIsProposedRemainingWidth() {
        let offset = FolioHangingIndentLayout.contentOffset(indentWidth: 300, availableWidth: 400)
        XCTAssertEqual(FolioHangingIndentLayout.contentProposal(width: 400, offset: offset).width, 200)
    }

    func testUnindentedLineHasNoHangingIndent() {
        let text = "let value = 1;"
        XCTAssertNil(FolioHighlightedText.hangingIndent(of: AttributedString(text), text: text))
    }

    func testWhitespaceOnlyLineHasNoHangingIndent() {
        let text = " \t  "
        XCTAssertNil(FolioHighlightedText.hangingIndent(of: AttributedString(text), text: text))
    }

    func testHangingIndentSplitsLeadingWhitespace() throws {
        let text = "\t  return value;"
        let indent = try XCTUnwrap(FolioHighlightedText.hangingIndent(of: AttributedString(text), text: text))
        XCTAssertEqual(indent.prefix, "\t  ")
        XCTAssertEqual(String(indent.content.characters), "return value;")
    }

    func testSlicedContentKeepsHighlightAndBackgroundOnSameCharacters() throws {
        let text = "    let total = count;"
        let lineStart = 100
        let keyword = PlatformColor.red
        let identifier = PlatformColor.blue
        let runs = [
            FolioHighlighter.Run(range: NSRange(location: lineStart + 4, length: 3), color: keyword),
            FolioHighlighter.Run(range: NSRange(location: lineStart + 16, length: 5), color: identifier)
        ]
        var attributed = FolioHighlighter.attributed(
            text: text,
            lineRange: NSRange(location: lineStart, length: (text as NSString).length),
            runs: runs,
            defaultColor: .gray
        )
        attributed.applyBackground(on: text, range: NSRange(location: 8, length: 5), color: .green)

        let indent = try XCTUnwrap(FolioHighlightedText.hangingIndent(of: attributed, text: text))
        let content = indent.content

        XCTAssertEqual(substrings(of: content, where: ForegroundColorKey.self, equals: keyword), ["let"])
        XCTAssertEqual(substrings(of: content, where: ForegroundColorKey.self, equals: identifier), ["count"])
        XCTAssertEqual(
            substrings(of: content, where: AttributeScopes.SwiftUIAttributes.BackgroundColorAttribute.self, equals: Color(PlatformColor.green)),
            ["total"]
        )
    }

    @MainActor
    func testIndentWidthMeasuresMonospacedPrefix() {
        let single = FolioTextMetrics.indentWidth(of: " ", pointSize: 10)
        let four = FolioTextMetrics.indentWidth(of: "    ", pointSize: 10)
        XCTAssertGreaterThan(single, 0)
        XCTAssertEqual(four, single * 4, accuracy: 0.001)
        XCTAssertGreaterThan(FolioTextMetrics.indentWidth(of: "    ", pointSize: 20), four)
    }

    @MainActor
    func testIndentWidthIsCachedPerPrefixAndSize() {
        let first = FolioTextMetrics.indentWidth(of: "\t", pointSize: 12)
        XCTAssertEqual(FolioTextMetrics.indentWidth(of: "\t", pointSize: 12), first)
        XCTAssertEqual(first, FolioTextMetrics.measuredWidth(of: "\t", pointSize: 12))
    }

    private func substrings<K: AttributedStringKey>(
        of attributed: AttributedString,
        where key: K.Type,
        equals value: K.Value
    ) -> [String] where K.Value: Equatable {
        attributed.runs[key].compactMap { runValue, range in
            runValue == value ? String(attributed[range].characters) : nil
        }
    }
}
