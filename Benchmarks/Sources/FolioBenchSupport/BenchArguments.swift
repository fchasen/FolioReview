import Foundation
import FolioReview

public struct BenchArguments {
    public let values: [String]

    public init(_ values: [String] = Array(CommandLine.arguments.dropFirst())) {
        self.values = values
    }

    public func flag(_ name: String) -> Bool {
        values.contains(name)
    }

    public func string(_ name: String) -> String? {
        guard let index = values.firstIndex(of: name) else { return nil }
        guard index + 1 < values.count else { fail("\(name) requires a value") }
        return values[index + 1]
    }

    public func string(_ name: String, default fallback: String) -> String {
        string(name) ?? fallback
    }

    public func int(_ name: String, default fallback: Int, minimum: Int = 0) -> Int {
        guard let raw = string(name) else { return fallback }
        guard let value = Int(raw), value >= minimum else {
            fail("\(name) expects an integer >= \(minimum), got \(raw)")
        }
        return value
    }

    public func mode() -> DiffViewMode {
        switch string("--mode", default: "split") {
        case "split":
            return .split
        case "unified":
            return .unified
        case let other:
            fail("--mode expects split or unified, got \(other)")
        }
    }

    public func positional(flags: Set<String> = []) -> [String] {
        var result: [String] = []
        var index = 0
        while index < values.count {
            let value = values[index]
            if value.hasPrefix("--") {
                index += flags.contains(value) ? 1 : 2
            } else {
                result.append(value)
                index += 1
            }
        }
        return result
    }
}

public func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(64)
}

public func milliseconds() -> Double {
    CFAbsoluteTimeGetCurrent() * 1000
}

extension DiffViewMode {
    public var name: String {
        switch self {
        case .split:
            return "split"
        case .unified:
            return "unified"
        }
    }
}
