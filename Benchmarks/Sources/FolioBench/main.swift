import AppKit
import SwiftUI
@testable import FolioReview
import FolioBenchSupport
import FolioHighlight
import FolioModel
import SwiftTreeSitter

let arguments = BenchArguments()
let sourcePath = arguments.string("--file", default: SourceHunk.defaultSourcePath)
let source = SourceHunk.load(path: sourcePath)
let every = arguments.int("--every", default: 20, minimum: 1)
let fileCount = arguments.int("--files", default: 8, minimum: 1)
let mode = arguments.mode()
let withSelection = arguments.string("--selection", default: "1") == "1"
let withHover = arguments.flag("--hover")
let languagePath = arguments.string("--path", default: (sourcePath as NSString).lastPathComponent)
let hunks = (0..<fileCount).map { SourceHunk.make(source: source, every: every, seed: $0) }

func benchmarkRuns() {
    let hunk = hunks[0]
    let content = FolioContent.diff(hunk, anchor: nil, mode: mode)
    for label in ["computeRuns", "computeRuns again"] {
        let start = milliseconds()
        let runs = FolioRenderArtifactBuilder.computeRuns(path: languagePath, content: content, theme: .light)
        print(String(format: "%@: %.1f ms (%d runs)", label, milliseconds() - start, runs.count))
    }

    let language = CodeLanguageRegistry.detect(path: languagePath)
    guard let tsLanguage = language.language,
          let bundle = language.bundle,
          let resource = language.queryResource else {
        fail("no tree-sitter grammar for \(languagePath)")
    }
    guard let queryURL = bundle.url(forResource: resource, withExtension: "scm", subdirectory: "Queries")
        ?? bundle.url(forResource: resource, withExtension: "scm") else {
        fail("missing highlight query \(resource).scm")
    }
    let corpus = hunk.lines.map(\.text).joined(separator: "\n")
    for _ in 0..<2 {
        do {
            let parser = Parser()
            try parser.setLanguage(tsLanguage)
            var start = milliseconds()
            guard let tree = parser.parse(corpus), let root = tree.rootNode else { fail("parse failed") }
            let parseTime = milliseconds() - start
            start = milliseconds()
            let query = try Query(language: tsLanguage, data: try Data(contentsOf: queryURL))
            let compileTime = milliseconds() - start
            start = milliseconds()
            let highlights = query.execute(node: root, in: tree).highlights()
            let highlightTime = milliseconds() - start
            print(String(
                format: "parse %.1f ms, query compile %.1f ms, highlights %.1f ms (%d)",
                parseTime, compileTime, highlightTime, highlights.count
            ))
        } catch {
            fail("tree-sitter: \(error)")
        }
    }
}

func benchmarkArtifact() {
    let start = milliseconds()
    for hunk in hunks {
        _ = FolioRenderArtifactBuilder.full(
            content: .diff(hunk, anchor: nil, mode: mode),
            contextLines: 3,
            path: languagePath,
            theme: .light
        )
    }
    let total = milliseconds() - start
    print(String(
        format: "artifact build: %.1f ms total, %.1f ms/file (%d lines/file)",
        total, total / Double(fileCount), hunks[0].lines.count
    ))
}

struct BenchRoot: View {
    let hunks: [DiffHunk]
    let path: String
    let mode: DiffViewMode
    let withSelection: Bool

    @State private var selection: FolioLineSelection?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(hunks.indices, id: \.self) { index in
                    FolioView(
                        path: path,
                        content: .diff(hunks[index], anchor: nil, mode: mode),
                        showsHeader: false,
                        cornerRadius: 0,
                        selection: withSelection ? $selection : nil,
                        onCreateComment: { _, _ in }
                    )
                }
            }
            .frame(width: 1100)
        }
    }
}

@MainActor
func benchmarkScroll() {
    let app = startAccessoryApplication()
    let viewport = NSSize(width: 1100, height: 1000)
    let offscreen = OffscreenWindow(
        rootView: BenchRoot(hunks: hunks, path: languagePath, mode: mode, withSelection: withSelection),
        size: viewport
    )
    let host = offscreen.host
    if withHover {
        offscreen.movePointerToCenter()
    }
    let start = milliseconds()
    offscreen.show()
    host.layoutSubtreeIfNeeded()
    host.display()
    let firstFrame = milliseconds() - start

    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        guard let scroll = offscreen.scrollView() else { fail("no scroll view") }
        let documentHeight = scroll.documentView?.frame.height ?? 0
        let step: CGFloat = 60
        let maxY = min(documentHeight - viewport.height, 40000)
        var times: [Double] = []
        var y: CGFloat = 0
        while y < maxY {
            y += step
            let frameStart = milliseconds()
            scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
            scroll.reflectScrolledClipView(scroll.contentView)
            host.layoutSubtreeIfNeeded()
            host.display()
            RunLoop.main.run(until: Date())
            times.append(milliseconds() - frameStart)
        }
        guard !times.isEmpty else { fail("document is shorter than the viewport") }
        times.sort()
        let average = times.reduce(0, +) / Double(times.count)
        let p95 = times[min(times.count - 1, Int(Double(times.count) * 0.95))]
        let maximum = times.last ?? 0
        let overBudget = times.filter { $0 > 16.7 }.count
        print(String(
            format: "mode=%@ sel=%d hover=%d first=%.0fms doc=%.0fpt frames=%d avg=%.2fms p95=%.2fms max=%.1fms >16.7ms=%d",
            mode.name, withSelection ? 1 : 0, withHover ? 1 : 0, firstFrame, documentHeight, times.count, average, p95, maximum, overBudget
        ))
        exit(0)
    }
    app.run()
}

if arguments.flag("--runs") {
    benchmarkRuns()
} else if arguments.flag("--artifact") {
    benchmarkArtifact()
} else {
    MainActor.assumeIsolated {
        benchmarkScroll()
    }
}
