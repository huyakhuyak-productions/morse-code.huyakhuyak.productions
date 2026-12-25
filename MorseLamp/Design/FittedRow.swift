import SwiftUI

/// A row of elements at their nominal widths, one gap apart, that never asks for more width
/// than it is offered: a row too long for its place shrinks every element and gap alike.
/// The height it reports stays the nominal one, so nothing around the row moves when it shrinks.
struct FittedRow: Layout {
    let height: CGFloat
    let spacing: CGFloat

    /// How much a row of these widths has to shrink to fit `available`: 1 when it already fits.
    nonisolated static func scale(widths: [CGFloat], spacing: CGFloat, available: CGFloat) -> CGFloat {
        let natural = naturalWidth(widths: widths, spacing: spacing)
        guard natural > 0, available.isFinite else { return 1 }
        return min(1, max(0, available) / natural)
    }

    nonisolated static func naturalWidth(widths: [CGFloat], spacing: CGFloat) -> CGFloat {
        widths.reduce(0, +) + spacing * CGFloat(max(0, widths.count - 1))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let natural = Self.naturalWidth(widths: subviews.map { $0[NominalWidth.self] }, spacing: spacing)
        return CGSize(width: min(natural, proposal.width ?? natural), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = subviews.map { $0[NominalWidth.self] }
        let scale = Self.scale(widths: widths, spacing: spacing, available: bounds.width)
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(
                at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                proposal: ProposedViewSize(width: width * scale, height: height * scale)
            )
            x += (width + spacing) * scale
        }
    }
}

nonisolated private struct NominalWidth: LayoutValueKey {
    static let defaultValue: CGFloat = 0
}

extension View {
    /// The width this element takes in a `FittedRow` that has room for all of its elements.
    func nominalWidth(_ width: CGFloat) -> some View {
        layoutValue(key: NominalWidth.self, value: width)
    }
}
