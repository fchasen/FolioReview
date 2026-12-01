import AppKit
import SwiftUI
import FolioBenchSupport
import FolioModel
import FolioReview

let arguments = BenchArguments()
guard let outputPath = arguments.positional().first else {
    fail("usage: FolioSnapshot [--mode split|unified] [--file <path>] [--every <n>] [--path <name>] [--width <pt>] [--height <pt>] <output.png>")
}
let mode = arguments.mode()
let width = arguments.int("--width", default: 900, minimum: 1)
let height = arguments.int("--height", default: 1400, minimum: 1)
let hunk: DiffHunk
let languagePath: String
if let sourcePath = arguments.string("--file") {
    let every = arguments.int("--every", default: 20, minimum: 1)
    hunk = SourceHunk.make(source: SourceHunk.load(path: sourcePath), every: every, seed: 0)
    languagePath = arguments.string("--path", default: (sourcePath as NSString).lastPathComponent)
} else {
    hunk = SourceHunk.synthetic(lineCount: 420, changes: [137, 160, 175, 260, 348, 381])
    languagePath = arguments.string("--path", default: "test.js")
}

@MainActor
func snapshot() {
    let app = startAccessoryApplication()
    let root = ScrollView {
        FolioView(
            path: languagePath,
            content: .diff(hunk, anchor: nil, mode: mode),
            showsHeader: false,
            cornerRadius: 0
        )
        .frame(width: CGFloat(width))
    }
    .frame(width: CGFloat(width), height: CGFloat(height))
    let offscreen = OffscreenWindow(rootView: root, size: NSSize(width: width, height: height))
    offscreen.show()

    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
        guard let data = offscreen.pngData() else { fail("cannot render snapshot") }
        do {
            try data.write(to: URL(fileURLWithPath: outputPath))
        } catch {
            fail("cannot write \(outputPath): \(error.localizedDescription)")
        }
        print("mode=\(mode.name) lines=\(hunk.lines.count) size=\(width)x\(height) wrote \(outputPath)")
        exit(0)
    }
    app.run()
}

MainActor.assumeIsolated {
    snapshot()
}
