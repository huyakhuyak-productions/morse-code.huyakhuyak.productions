import SwiftUI
import Testing
import MorseCore
@testable import MorseLamp

struct HomeModelTests {
    @Test func cellStates() {
        var p = LearnerProgress.initial
        #expect(HomeCells.state(of: "K", in: p, nextFraction: 0) == .unlocked(.new))
        #expect(HomeCells.state(of: "R", in: p, nextFraction: 0) == .next(fraction: 0))
        #expect(HomeCells.state(of: "R", in: p, nextFraction: 0.666) == .next(fraction: 0.666))
        #expect(HomeCells.state(of: "Q", in: p, nextFraction: 0) == .locked)
        #expect(HomeCells.accessibilityLabel("R", .next(fraction: 0)) == "R, unlocks next")
        #expect(HomeCells.accessibilityLabel("R", .next(fraction: 0.666)) == "R, unlocks next, 60% there")
        #expect(HomeCells.accessibilityLabel("K", .unlocked(.nearly)) == "K, nearly there")
        #expect(HomeCells.accessibilityLabel("Q", .locked) == "Q, locked")
        for _ in 0..<34 { _ = p.unlockNext() }
        #expect(Morse.gridOrder.allSatisfy {
            if case .next = HomeCells.state(of: $0, in: p, nextFraction: 1) { false } else { true }
        })
    }

    @Test func sheetLinesCountRecentAttempts() {
        var p = LearnerProgress.initial
        for i in 0..<7 { p.log("K", .keying, correct: i < 4, rule: UnlockPace.standard.rule) }
        #expect(HomeCells.skillLine(.keying, record: p.record("K", .keying)) == "Keying: 4 of 7 so far. Learning.")
        for _ in 0..<20 { p.log("M", .listening, correct: true, rule: UnlockPace.standard.rule) }
        #expect(HomeCells.skillLine(.listening, record: p.record("M", .listening)) == "Listening: 20 of the last 20. Mastered.")
        #expect(HomeCells.skillLine(.listening, record: p.record("K", .listening)) == "Listening: 0 of 0 so far. New.")
    }

    @Test func captions() {
        #expect(HomeCells.caption(for: .listenMore("M")) == .init(skill: .listening, text: "M needs your ear"))
        #expect(HomeCells.caption(for: .keyMore("M")) == .init(skill: .keying, text: "M needs your hand"))
        #expect(HomeCells.caption(for: .steady(["K"])) == nil)
        #expect(HomeCells.caption(for: .almost) == nil)
        #expect(HomeCells.caption(for: .complete) == nil)
    }

    /// The smallest iPhone that runs the app is 375 x 667 pt, 647 pt under the status bar. Home
    /// has no scrolling, so it has to fit: it once stood 36 pt taller, with its header under the
    /// status bar and the caption cut off at the bottom.
    /// With codes on, the widest code (five dashes, 66 pt) is wider than a cell: the page must
    /// still ask for no more than the screen, or the row's columns stop lining up.
    @MainActor @Test(arguments: [DynamicTypeSize.large, .xxLarge], [false, true])
    func homeFitsTheSmallestPhone(typeSize: DynamicTypeSize, showsCodes: Bool) {
        let app = AppModel(
            store: MemoryStateStore(),
            launch: .init(arguments: ["MorseLamp", "--fixture", "goalAlmostMet", "--now", "2026-11-24T12:00:00", "--silent-audio"])
        )
        app.state.settings.showsCodes = showsCodes
        let home = HomeView(path: .constant([]))
            .environment(app)
            .environment(app.lamp)
            .environment(\.palette, .dark)
            .dynamicTypeSize(typeSize)
        let smallest = CGSize(width: 375, height: 647)
        let wanted = UIHostingController(rootView: home).sizeThatFits(in: smallest)
        // The measurement rounds text heights up to a whole pixel, a third of a point at most.
        let pixel = 0.5
        #expect(wanted.height <= smallest.height + pixel, "wants \(wanted)")
        #expect(wanted.width <= smallest.width + pixel, "wants \(wanted)")
    }

    /// Six rows of six, every character once, in the grid's order.
    @Test func gridRowsCoverEveryCharacterInOrder() {
        #expect(HomeGrid.rows.count == 6)
        #expect(HomeGrid.rows.allSatisfy { $0.count == 6 })
        #expect(HomeGrid.rows.flatMap { $0 } == Morse.gridOrder)
    }
}
