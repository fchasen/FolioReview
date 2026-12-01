import SwiftUI

struct FolioHangingIndentLayout: Layout {
    static let maximumIndentFraction: CGFloat = 0.5

    let indentWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let offset = Self.contentOffset(indentWidth: indentWidth, availableWidth: proposal.width)
        let size = content.sizeThatFits(Self.contentProposal(width: proposal.width, offset: offset))
        return CGSize(width: offset + size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        let offset = Self.contentOffset(indentWidth: indentWidth, availableWidth: bounds.width)
        content.place(
            at: CGPoint(x: bounds.minX + offset, y: bounds.minY),
            proposal: Self.contentProposal(width: bounds.width, offset: offset)
        )
    }

    static func contentOffset(indentWidth: CGFloat, availableWidth: CGFloat?) -> CGFloat {
        guard let availableWidth, availableWidth.isFinite else { return indentWidth }
        return min(indentWidth, max(0, availableWidth) * maximumIndentFraction)
    }

    static func contentProposal(width: CGFloat?, offset: CGFloat) -> ProposedViewSize {
        ProposedViewSize(width: width.map { max(0, $0 - offset) }, height: nil)
    }
}
