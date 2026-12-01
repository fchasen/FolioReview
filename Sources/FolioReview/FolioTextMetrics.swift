import CoreGraphics
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

enum FolioTextMetrics {
    private struct IndentWidthKey: Hashable {
        let prefix: String
        let pointSize: CGFloat
    }

    private static let indentWidthCacheLimit = 512
    @MainActor private static var indentWidths: [IndentWidthKey: CGFloat] = [:]

    static func lineCount(in text: String) -> Int {
        var count = 1
        for unit in text.utf8 where unit == 0x0A {
            count += 1
        }
        return count
    }

    static func leadingIndentCount(in text: String) -> Int {
        var count = 0
        for character in text {
            guard character == " " || character == "\t" else { return count }
            count += 1
        }
        return count
    }

    @MainActor
    static func indentWidth(of prefix: String, pointSize: CGFloat) -> CGFloat {
        let key = IndentWidthKey(prefix: prefix, pointSize: pointSize)
        if let cached = indentWidths[key] {
            return cached
        }
        let width = measuredWidth(of: prefix, pointSize: pointSize)
        if indentWidths.count >= indentWidthCacheLimit {
            indentWidths.removeAll(keepingCapacity: true)
        }
        indentWidths[key] = width
        return width
    }

    static func measuredWidth(of prefix: String, pointSize: CGFloat) -> CGFloat {
        #if canImport(AppKit)
        let font = NSFont.monospacedSystemFont(ofSize: pointSize, weight: .regular)
        #elseif canImport(UIKit)
        let font = UIFont.monospacedSystemFont(ofSize: pointSize, weight: .regular)
        #endif
        return (prefix as NSString).size(withAttributes: [.font: font]).width
    }
}
