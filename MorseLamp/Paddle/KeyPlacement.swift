import CoreGraphics

nonisolated enum KeyPlacement {
    static let keyHeight: CGFloat = 104
    static let smallestGapBelowKey: CGFloat = 20
    static let keyCentreAsShareOfScreenHeightAboveBottomEdge: CGFloat = 0.30

    static func gapBelowKey(screenHeight: CGFloat, bottomSafeArea: CGFloat) -> CGFloat {
        let keyCentreAboveBottomEdge = screenHeight * keyCentreAsShareOfScreenHeightAboveBottomEdge
        return max(smallestGapBelowKey, keyCentreAboveBottomEdge - keyHeight / 2 - bottomSafeArea)
    }
}
