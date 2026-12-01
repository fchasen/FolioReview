import SwiftUI
import FolioHighlight

struct FolioHighlightedText: View, Equatable {
    struct HangingIndent {
        let prefix: String
        let content: AttributedString
    }

    let text: String
    let lineRange: NSRange
    let runs: [FolioHighlighter.Run]
    let defaultColor: PlatformColor
    let backgroundRanges: [NSRange]
    let backgroundColor: PlatformColor?
    let themeSignature: Int

    @Environment(\.folioFontScale) private var fontScale

    var body: some View {
        let attributed = highlightedText
        Group {
            if let indent = Self.hangingIndent(of: attributed, text: text) {
                FolioHangingIndentLayout(
                    indentWidth: FolioTextMetrics.indentWidth(of: indent.prefix, pointSize: pointSize)
                ) {
                    Text(indent.content)
                }
            } else {
                Text(attributed)
            }
        }
        .foregroundColor(Color(defaultColor))
    }

    static func hangingIndent(of attributed: AttributedString, text: String) -> HangingIndent? {
        let indentCount = FolioTextMetrics.leadingIndentCount(in: text)
        guard indentCount > 0, indentCount < attributed.characters.count else { return nil }
        let split = attributed.characters.index(attributed.startIndex, offsetBy: indentCount)
        return HangingIndent(
            prefix: String(text.prefix(indentCount)),
            content: AttributedString(attributed[split...])
        )
    }

    private var pointSize: CGFloat {
        Font.TextStyle.caption.folioBaseSize * fontScale
    }

    static func == (lhs: FolioHighlightedText, rhs: FolioHighlightedText) -> Bool {
        lhs.text == rhs.text
            && lhs.lineRange == rhs.lineRange
            && lhs.runs == rhs.runs
            && lhs.backgroundRanges == rhs.backgroundRanges
            && lhs.themeSignature == rhs.themeSignature
            && (lhs.backgroundColor != nil) == (rhs.backgroundColor != nil)
    }

    private var highlightedText: AttributedString {
        var attr = FolioHighlighter.attributed(
            text: text,
            lineRange: lineRange,
            runs: runs,
            defaultColor: defaultColor
        )
        if let backgroundColor {
            for range in backgroundRanges {
                attr.applyBackground(on: text, range: range, color: backgroundColor)
            }
        }
        return attr
    }
}

extension View {
    @ViewBuilder
    func folioTextSelection(_ enabled: Bool) -> some View {
        if enabled {
            textSelection(.enabled)
        } else {
            self
        }
    }
}
