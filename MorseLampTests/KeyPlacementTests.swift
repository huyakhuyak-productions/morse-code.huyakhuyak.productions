import SwiftUI
import Testing
import UIKit
@testable import MorseLamp

@MainActor
struct KeyPlacementTests {
    @Test(arguments: [
        (KeyPosition.high, CGFloat(874), CGFloat(34), CGFloat(0.30)),
        (KeyPosition.high, CGFloat(956), CGFloat(34), CGFloat(0.30)),
        (KeyPosition.high, CGFloat(667), CGFloat(0), CGFloat(0.30)),
        (KeyPosition.raised, CGFloat(874), CGFloat(34), CGFloat(0.21)),
        (KeyPosition.raised, CGFloat(667), CGFloat(0), CGFloat(0.21)),
    ])
    func keyCentreSitsAtItsShareOfTheScreenAboveTheBottomEdge(position: KeyPosition, screenHeight: CGFloat, bottomSafeArea: CGFloat, share: CGFloat) {
        let screen = KeyPlacement.Screen(height: screenHeight, bottomSafeArea: bottomSafeArea)
        let gap = KeyPlacement.gapBelowKey(at: position, on: screen)
        let keyCentreAboveBottomEdge = bottomSafeArea + gap + KeyPlacement.keyHeight / 2
        #expect(abs(keyCentreAboveBottomEdge / screenHeight - share) < 0.001)
    }

    @Test func highOnAnIPhone17LeavesAGapOf176Points() {
        let gap = KeyPlacement.gapBelowKey(at: .high, on: .init(height: 874, bottomSafeArea: 34))
        #expect(abs(gap - 176.2) < 0.001)
    }

    @Test(arguments: [CGFloat(667), 874, 956], [CGFloat(0), 34])
    func bottomKeepsTheOriginalMarginOnEveryScreen(screenHeight: CGFloat, bottomSafeArea: CGFloat) {
        #expect(KeyPlacement.gapBelowKey(at: .bottom, on: .init(height: screenHeight, bottomSafeArea: bottomSafeArea)) == 20)
    }

    @Test(arguments: KeyPosition.allCases)
    func gapBelowKeyNeverDropsUnderTheOriginalMargin(position: KeyPosition) {
        #expect(KeyPlacement.gapBelowKey(at: position, on: .init(height: 300, bottomSafeArea: 34)) == 20)
        #expect(KeyPlacement.gapBelowKey(at: position, on: .init()) == 20)
    }

    @Test func eachPositionSitsHigherThanThePositionBeforeIt() {
        let screen = KeyPlacement.Screen(height: 874, bottomSafeArea: 34)
        let gaps = KeyPosition.allCases.map { KeyPlacement.gapBelowKey(at: $0, on: screen) }
        #expect(KeyPosition.allCases == [.bottom, .raised, .high])
        #expect(gaps == gaps.sorted())
        #expect(Set(gaps).count == 3)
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
