import SwiftUI
import FolioModel

struct FolioSelectableCell: Equatable, Hashable {
    let id: String
    let line: Int
    let side: AnchorRange.Side
    let contextOldLine: Int?
    let frame: CGRect
}

final class FolioSelectableCellRegistry {
    private var cellsByID: [String: FolioSelectableCell] = [:]
    private var hiddenCellsByID: [String: FolioSelectableCell] = [:]

    var onChange: (() -> Void)?

    var cells: [FolioSelectableCell] {
        Array(cellsByID.values)
    }

    func cell(at point: CGPoint) -> FolioSelectableCell? {
        cellsByID.values.first { $0.frame.contains(point) }
    }

    func update(_ cell: FolioSelectableCell) {
        hiddenCellsByID[cell.id] = nil
        guard cellsByID[cell.id] != cell else { return }
        cellsByID[cell.id] = cell
        onChange?()
    }

    func hide(id: String) {
        guard let cell = cellsByID.removeValue(forKey: id) else { return }
        hiddenCellsByID[id] = cell
        onChange?()
    }

    func show(id: String) {
        guard cellsByID[id] == nil, let cell = hiddenCellsByID.removeValue(forKey: id) else { return }
        cellsByID[id] = cell
        onChange?()
    }
}

private struct FolioSelectableCellRegistryKey: EnvironmentKey {
    static let defaultValue: FolioSelectableCellRegistry? = nil
}

extension EnvironmentValues {
    var folioSelectableCellRegistry: FolioSelectableCellRegistry? {
        get { self[FolioSelectableCellRegistryKey.self] }
        set { self[FolioSelectableCellRegistryKey.self] = newValue }
    }
}

private struct FolioCellReporter: ViewModifier {
    let id: String
    let line: Int
    let side: AnchorRange.Side
    let contextOldLine: Int?
    let space: String

    @Environment(\.folioSelectableCellRegistry) private var registry

    func body(content: Content) -> some View {
        if let registry {
            if #available(macOS 15.0, iOS 18.0, *) {
                content
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named(space))
                    } action: { frame in
                        registry.update(cell(frame: frame))
                    }
                    .onAppear { registry.show(id: id) }
                    .onDisappear { registry.hide(id: id) }
            } else {
                content
                    .background(
                        GeometryReader { proxy in
                            let frame = proxy.frame(in: .named(space))
                            Color.clear
                                .onChange(of: frame, initial: true) { _, newFrame in
                                    registry.update(cell(frame: newFrame))
                                }
                        }
                    )
                    .onAppear { registry.show(id: id) }
                    .onDisappear { registry.hide(id: id) }
            }
        } else {
            content
        }
    }

    private func cell(frame: CGRect) -> FolioSelectableCell {
        FolioSelectableCell(id: id, line: line, side: side, contextOldLine: contextOldLine, frame: frame)
    }
}

extension View {
    @ViewBuilder
    func reportingFolioCell(
        id: String,
        line: Int?,
        side: AnchorRange.Side,
        contextOldLine: Int? = nil,
        in space: String,
        enabled: Bool = true
    ) -> some View {
        if enabled, let line {
            modifier(FolioCellReporter(
                id: id,
                line: line,
                side: side,
                contextOldLine: contextOldLine,
                space: space
            ))
        } else {
            self
        }
    }
}

extension FolioSelectionMath {
    static let coordinateSpaceName = "folio-rows"
}

enum FolioSelectionMath {
    static func cell(at point: CGPoint, in cells: [FolioSelectableCell]) -> FolioSelectableCell? {
        cells.first { $0.frame.contains(point) }
    }

    static func selection(
        from start: CGPoint,
        to current: CGPoint,
        cells: [FolioSelectableCell]
    ) -> FolioLineSelection? {
        guard let startCell = cell(at: start, in: cells) else { return nil }
        let endCell = cells
            .filter { $0.side == startCell.side }
            .min(by: { abs($0.frame.midY - current.y) < abs($1.frame.midY - current.y) })
            ?? startCell
        return FolioLineSelection(
            startLine: startCell.line,
            endLine: endCell.line,
            side: startCell.side
        )
    }
}
