#if os(macOS)
import SwiftUI
import FolioModel
import FolioHighlight

@Observable
final class FolioCommentHoverTracker {
    private(set) var hoveredCell: FolioSelectableCell?

    @ObservationIgnored private var pointer: CGPoint?
    @ObservationIgnored private var origin: CGPoint?
    @ObservationIgnored private weak var registry: FolioSelectableCellRegistry?

    func pointerMoved(to point: CGPoint, in registry: FolioSelectableCellRegistry) {
        if self.registry !== registry {
            self.registry = registry
            registry.onChange = { [weak self] in self?.refresh() }
        }
        pointer = point
        refresh()
    }

    func pointerExited() {
        pointer = nil
        if hoveredCell != nil {
            hoveredCell = nil
        }
    }

    func originChanged(to origin: CGPoint) {
        self.origin = origin
        refresh()
    }

    private func refresh() {
        guard let pointer, let origin, let registry else { return }
        let cell = registry.cell(at: CGPoint(x: pointer.x - origin.x, y: pointer.y - origin.y))
        if cell != hoveredCell {
            hoveredCell = cell
        }
    }
}

struct FolioCommentHover: ViewModifier {
    let registry: FolioSelectableCellRegistry
    let theme: HighlightTheme
    let slotLeading: CGFloat
    let marks: FolioCommentMarkIndex
    let onCreate: (Int, AnchorRange.Side) -> Void

    @State private var tracker = FolioCommentHoverTracker()

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                FolioCommentHoverOverlay(
                    tracker: tracker,
                    theme: theme,
                    slotLeading: slotLeading,
                    marks: marks,
                    onCreate: onCreate
                )
            }
            .modifier(GlobalOriginReporter { origin in
                tracker.originChanged(to: origin)
            })
            .onContinuousHover(coordinateSpace: .global) { phase in
                switch phase {
                case let .active(point):
                    tracker.pointerMoved(to: point, in: registry)
                case .ended:
                    tracker.pointerExited()
                }
            }
    }
}

private struct FolioCommentHoverOverlay: View {
    let tracker: FolioCommentHoverTracker
    let theme: HighlightTheme
    let slotLeading: CGFloat
    let marks: FolioCommentMarkIndex
    let onCreate: (Int, AnchorRange.Side) -> Void

    var body: some View {
        if let cell = tracker.hoveredCell, !marks.hasMark(for: cell) {
            CommentSlot(
                mark: nil,
                theme: theme,
                onMarkTap: nil,
                onCreate: { onCreate(cell.line, cell.side) }
            )
            .frame(height: cell.frame.height)
            .offset(x: cell.frame.minX + slotLeading, y: cell.frame.minY)
        }
    }
}

private struct GlobalOriginReporter: ViewModifier {
    let action: (CGPoint) -> Void

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content
                .onGeometryChange(for: CGPoint.self) { proxy in
                    proxy.frame(in: .global).origin
                } action: { origin in
                    action(origin)
                }
        } else {
            content
                .background(
                    GeometryReader { proxy in
                        let origin = proxy.frame(in: .global).origin
                        Color.clear
                            .onChange(of: origin, initial: true) { _, newOrigin in
                                action(newOrigin)
                            }
                    }
                )
        }
    }
}

extension View {
    @ViewBuilder
    func folioCommentHover(
        registry: FolioSelectableCellRegistry,
        theme: HighlightTheme,
        slotLeading: CGFloat,
        marks: FolioCommentMarkIndex,
        onCreate: ((Int, AnchorRange.Side) -> Void)?
    ) -> some View {
        if let onCreate {
            modifier(FolioCommentHover(
                registry: registry,
                theme: theme,
                slotLeading: slotLeading,
                marks: marks,
                onCreate: onCreate
            ))
        } else {
            self
        }
    }
}

extension FolioCommentMarkIndex {
    func hasMark(for cell: FolioSelectableCell) -> Bool {
        if mark(side: cell.side, line: cell.line) != nil {
            return true
        }
        guard let contextOldLine = cell.contextOldLine else { return false }
        return mark(side: .oldFile, line: contextOldLine) != nil
    }
}
#endif
