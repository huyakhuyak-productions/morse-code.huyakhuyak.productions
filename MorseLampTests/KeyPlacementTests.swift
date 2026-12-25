import SwiftUI
import Testing
import UIKit
@testable import MorseLamp

@MainActor
struct KeyPlacementTests {
    @Test(arguments: [
        (CGFloat(874), CGFloat(34), CGFloat(176.2)),
        (CGFloat(956), CGFloat(34), CGFloat(200.8)),
        (CGFloat(667), CGFloat(0), CGFloat(148.1)),
    ])
    func keyCentreSitsThreeTenthsOfTheScreenAboveTheBottomEdge(screenHeight: CGFloat, bottomSafeArea: CGFloat, gap: CGFloat) {
        let measured = KeyPlacement.gapBelowKey(screenHeight: screenHeight, bottomSafeArea: bottomSafeArea)
        #expect(abs(measured - gap) < 0.001)
        let keyCentreAboveBottomEdge = bottomSafeArea + measured + KeyPlacement.keyHeight / 2
        #expect(abs(keyCentreAboveBottomEdge / screenHeight - 0.30) < 0.001)
    }

    @Test func gapBelowKeyNeverDropsUnderTheOldMargin() {
        #expect(KeyPlacement.gapBelowKey(screenHeight: 300, bottomSafeArea: 34) == 20)
        #expect(KeyPlacement.gapBelowKey(screenHeight: 0, bottomSafeArea: 0) == 20)
    }

    @Test(arguments: [DynamicTypeSize.large, .xxLarge], [false, true])
    func keyingFitsTheSmallestPhoneWithTwoLinesOfStatusAndTheSmallestGap(typeSize: DynamicTypeSize, showsPreviousLetter: Bool) {
        let app = AppModel(
            store: MemoryStateStore(),
            launch: .init(arguments: ["MorseLamp", "--fixture", "tenUnlocked", "--first-target", "P", "--silent-audio"])
        )
        app.state.settings.showsPreviousLetter = showsPreviousLetter
        let model = KeyingModel(app: app, tone: app.tone, haptics: app.haptics)
        let keying = KeyingView(practice: nil, path: .constant([]), model: model)
            .environment(app)
            .environment(app.lamp)
            .environment(\.palette, .dark)
            .dynamicTypeSize(typeSize)
        let smallest = CGSize(width: 375, height: 647)
        let wanted = UIHostingController(rootView: keying).sizeThatFits(in: smallest)
        let pixel = 0.5
        #expect(wanted.height <= smallest.height + pixel, "wants \(wanted)")
        #expect(wanted.width <= smallest.width + pixel, "wants \(wanted)")
    }
}
