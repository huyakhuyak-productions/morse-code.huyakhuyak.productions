import CoreGraphics

nonisolated enum KeyPosition: String, Codable, CaseIterable, Sendable {
    case bottom
    case raised
    case high

    var keyCentreAsShareOfScreenHeightAboveBottomEdge: CGFloat? {
        switch self {
        case .bottom: nil
        case .raised: 0.21
        case .high: 0.30
        }
    }
}

nonisolated enum KeyPlacement {
    struct Screen: Equatable, Sendable {
        var height: CGFloat = 0
        var bottomSafeArea: CGFloat = 0
    }

    static let keyHeight: CGFloat = 104
    static let smallestGapBelowKey: CGFloat = 20

    static func gapBelowKey(at position: KeyPosition, on screen: Screen) -> CGFloat {
        guard let share = position.keyCentreAsShareOfScreenHeightAboveBottomEdge else { return smallestGapBelowKey }
        return max(smallestGapBelowKey, screen.height * share - keyHeight / 2 - screen.bottomSafeArea)
    }
}
