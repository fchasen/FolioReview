import Foundation
import SwiftTreeSitter

public final class FolioHighlighter {
    public struct Run: Sendable, Hashable {
        public let range: NSRange
        public let color: PlatformColor

        public init(range: NSRange, color: PlatformColor) {
            self.range = range
            self.color = color
        }
    }

    public struct EditResult: Sendable {
        public let invalidatedRange: NSRange
        public let newRuns: [Run]

        public init(invalidatedRange: NSRange, newRuns: [Run]) {
            self.invalidatedRange = invalidatedRange
            self.newRuns = newRuns
        }
    }

    public struct RangeRuns: Sendable, Equatable {
        public let range: NSRange
        public let runs: [Run]

        public init(range: NSRange, runs: [Run]) {
            self.range = range
            self.runs = runs
        }
    }

    public final class Session: @unchecked Sendable {
        public let utf16Length: Int

        private let tree: MutableTree
        private let query: Query
        private let theme: HighlightTheme
        private let lock = NSLock()

        fileprivate init(tree: MutableTree, query: Query, theme: HighlightTheme, utf16Length: Int) {
            self.tree = tree
            self.query = query
            self.theme = theme
            self.utf16Length = utf16Length
        }

        public func runs(in ranges: [NSRange]) -> [RangeRuns] {
            let merged = FolioHighlighter.mergedRanges(ranges, clampedTo: utf16Length)
            guard !merged.isEmpty else { return [] }
            return lock.withLock {
                guard let root = tree.rootNode else {
                    return merged.map { RangeRuns(range: $0, runs: []) }
                }
                return merged.map { range in
                    let cursor = query.execute(node: root, in: tree)
                    cursor.setByteRange(range: UInt32(range.location * 2)..<UInt32(NSMaxRange(range) * 2))
                    let runs = cursor.highlights().compactMap { FolioHighlighter.run(from: $0, theme: theme) }
                    return RangeRuns(range: range, runs: runs)
                }
            }
        }
    }

    public var theme: HighlightTheme

    private var parser: Parser?
    private var tree: MutableTree?
    private var query: Query?
    private var configuredLanguage: CodeLanguage?
    private var currentText: String = ""

    public init(theme: HighlightTheme) {
        self.theme = theme
    }

    public func runs(for snippetText: String, language: CodeLanguage) -> [Run] {
        guard language.id != CodeLanguage.plain.id,
              let tsLanguage = language.language,
              let query = Self.compiledQuery(for: language, tsLanguage: tsLanguage) else {
            return []
        }

        let parser = Parser()
        do {
            try parser.setLanguage(tsLanguage)
        } catch {
            return []
        }

        guard let tree = parser.parse(snippetText) else { return [] }
        guard let root = tree.rootNode else { return [] }

        let cursor = query.execute(node: root, in: tree)
        let highlights = cursor.highlights()

        return highlights.compactMap { Self.run(from: $0, theme: theme) }
    }

    public func reset(text: String, language: CodeLanguage) -> [Run] {
        currentText = text
        configuredLanguage = language

        guard language.id != CodeLanguage.plain.id,
              let tsLanguage = language.language,
              let query = Self.compiledQuery(for: language, tsLanguage: tsLanguage) else {
            parser = nil
            tree = nil
            query = nil
            return []
        }

        let parser = Parser()
        do {
            try parser.setLanguage(tsLanguage)
        } catch {
            self.parser = nil
            self.tree = nil
            self.query = nil
            return []
        }

        guard let tree = parser.parse(text) else {
            self.parser = nil
            self.tree = nil
            self.query = nil
            return []
        }

        self.parser = parser
        self.tree = tree
        self.query = query

        guard let root = tree.rootNode else { return [] }
        let cursor = query.execute(node: root, in: tree)
        return cursor.highlights().compactMap { Self.run(from: $0, theme: theme) }
    }

    public func didEdit(replacedRange: NSRange, replacement: String, in newText: String) -> EditResult {
        guard let parser, let oldTree = tree, let query, let language = configuredLanguage else {
            currentText = newText
            return EditResult(
                invalidatedRange: NSRange(location: 0, length: (newText as NSString).length),
                newRuns: []
            )
        }

        let edit = makeInputEdit(replacing: replacedRange, with: replacement, in: currentText)
        oldTree.edit(edit)

        guard let newTree = parser.parse(tree: oldTree, string: newText) else {
            let runs = reset(text: newText, language: language)
            return EditResult(
                invalidatedRange: NSRange(location: 0, length: (newText as NSString).length),
                newRuns: runs
            )
        }

        let changedTSRanges = newTree.changedRanges(from: oldTree)
        tree = newTree
        currentText = newText

        let editStart = replacedRange.location
        let editEnd = replacedRange.location + (replacement as NSString).length
        var lower = editStart
        var upper = editEnd
        for r in changedTSRanges {
            let lo = Int(r.bytes.lowerBound) / 2
            let hi = Int(r.bytes.upperBound) / 2
            lower = Swift.min(lower, lo)
            upper = Swift.max(upper, hi)
        }
        let documentLength = (newText as NSString).length
        upper = Swift.min(upper, documentLength)
        lower = Swift.max(0, Swift.min(lower, upper))
        let invalidated = NSRange(location: lower, length: upper - lower)

        guard let root = newTree.rootNode else {
            return EditResult(invalidatedRange: invalidated, newRuns: [])
        }
        let cursor = query.execute(node: root, in: newTree)
        cursor.setByteRange(range: UInt32(lower * 2)..<UInt32(upper * 2))
        let runs = cursor.highlights().compactMap { Self.run(from: $0, theme: theme) }

        return EditResult(invalidatedRange: invalidated, newRuns: runs)
    }

    public func makeSession(for text: String, language: CodeLanguage) -> Session? {
        guard language.id != CodeLanguage.plain.id,
              let tsLanguage = language.language,
              let query = Self.compiledQuery(for: language, tsLanguage: tsLanguage) else {
            return nil
        }

        let parser = Parser()
        do {
            try parser.setLanguage(tsLanguage)
        } catch {
            return nil
        }

        guard let tree = parser.parse(text) else { return nil }
        return Session(
            tree: tree,
            query: query,
            theme: theme,
            utf16Length: (text as NSString).length
        )
    }

    public func runs(for text: String, language: CodeLanguage, in ranges: [NSRange]) -> [RangeRuns] {
        makeSession(for: text, language: language)?.runs(in: ranges) ?? []
    }

    public static func mergedRanges(_ ranges: [NSRange], clampedTo length: Int = .max) -> [NSRange] {
        let clamped = ranges.compactMap { range -> NSRange? in
            let lower = Swift.max(0, range.location)
            let upper = Swift.min(length, range.location + range.length)
            guard upper > lower else { return nil }
            return NSRange(location: lower, length: upper - lower)
        }
        .sorted { $0.location < $1.location }

        var merged: [NSRange] = []
        for range in clamped {
            if let last = merged.last, range.location <= NSMaxRange(last) {
                let upper = Swift.max(NSMaxRange(last), NSMaxRange(range))
                merged[merged.count - 1] = NSRange(location: last.location, length: upper - last.location)
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    fileprivate static func run(from named: NamedRange, theme: HighlightTheme) -> Run? {
        guard let color = color(forCaptureName: named.nameComponents, theme: theme) else { return nil }
        let lo = Int(named.tsRange.bytes.lowerBound) / 2
        let hi = Int(named.tsRange.bytes.upperBound) / 2
        guard hi >= lo else { return nil }
        return Run(range: NSRange(location: lo, length: hi - lo), color: color)
    }

    private static func color(forCaptureName components: [String], theme: HighlightTheme) -> PlatformColor? {
        let full = components.joined(separator: ".")
        if let color = CaptureMapping.color(for: full, theme: theme) { return color }
        guard let head = components.first else { return nil }
        return CaptureMapping.color(for: head, theme: theme)
    }

    private static let queryCache = QueryCache()

    private static func compiledQuery(for language: CodeLanguage, tsLanguage: Language) -> Query? {
        queryCache.query(for: language.id) {
            guard let data = queryData(for: language) else { return nil }
            return try? Query(language: tsLanguage, data: data)
        }
    }

    private static func queryData(for language: CodeLanguage) -> Data? {
        guard let own = querySource(for: language) else { return nil }
        var sources = [own]
        var visited: Set<String> = [language.id]
        var parentID = language.parentID
        while let id = parentID, visited.insert(id).inserted,
              let parent = CodeLanguageRegistry.all.first(where: { $0.id == id }) {
            if let source = querySource(for: parent) { sources.insert(source, at: 0) }
            parentID = parent.parentID
        }
        return Data(sources.joined(separator: "\n").utf8)
    }

    private static func querySource(for language: CodeLanguage) -> String? {
        guard let bundle = language.bundle, let resource = language.queryResource,
              let url = bundle.url(forResource: resource, withExtension: "scm", subdirectory: "Queries")
                ?? bundle.url(forResource: resource, withExtension: "scm")
        else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private func makeInputEdit(replacing nsRange: NSRange, with replacement: String, in oldText: String) -> InputEdit {
        let startByte = UInt32(nsRange.location * 2)
        let oldEndByte = UInt32((nsRange.location + nsRange.length) * 2)
        let replacementUtf16 = (replacement as NSString).length
        let newEndByte = startByte + UInt32(replacementUtf16 * 2)

        let startPoint = point(forUTF16: nsRange.location, in: oldText)
        let oldEndPoint = point(forUTF16: nsRange.location + nsRange.length, in: oldText)

        var newRow = startPoint.row
        var newColumn = startPoint.column
        for codeUnit in replacement.utf16 {
            if codeUnit == 0x0A {
                newRow += 1
                newColumn = 0
            } else {
                newColumn += 2
            }
        }
        let newEndPoint = Point(row: newRow, column: newColumn)

        return InputEdit(
            startByte: startByte,
            oldEndByte: oldEndByte,
            newEndByte: newEndByte,
            startPoint: startPoint,
            oldEndPoint: oldEndPoint,
            newEndPoint: newEndPoint
        )
    }

    private func point(forUTF16 utf16Offset: Int, in text: String) -> Point {
        var row: UInt32 = 0
        var lineStartUtf16 = 0
        var i = 0
        for codeUnit in text.utf16 {
            if i >= utf16Offset { break }
            if codeUnit == 0x0A {
                row += 1
                lineStartUtf16 = i + 1
            }
            i += 1
        }
        let column = UInt32((utf16Offset - lineStartUtf16) * 2)
        return Point(row: row, column: column)
    }
}

private final class QueryCache: @unchecked Sendable {
    private final class Entry: @unchecked Sendable {
        let lock = NSLock()
        var isResolved = false
        var query: Query?
    }

    private let lock = NSLock()
    private var entries: [String: Entry] = [:]

    func query(for id: String, build: () -> Query?) -> Query? {
        let entry = lock.withLock {
            if let existing = entries[id] { return existing }
            let created = Entry()
            entries[id] = created
            return created
        }

        return entry.lock.withLock {
            if !entry.isResolved {
                entry.query = build()
                entry.isResolved = true
            }
            return entry.query
        }
    }
}
