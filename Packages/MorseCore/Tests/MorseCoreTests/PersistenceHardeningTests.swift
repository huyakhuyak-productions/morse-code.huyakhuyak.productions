import Foundation
import Testing
@testable import MorseCore

private func decodeProgress(_ json: String) throws -> LearnerProgress {
    try JSONDecoder().decode(LearnerProgress.self, from: Data(json.utf8))
}

@Test func decodingClampsUnlockedCountIntoRange() throws {
    let high = try decodeProgress(#"{"version":1,"unlockedCount":37,"pendingUnlock":false,"records":{},"recentAcrossSet":[]}"#)
    #expect(high.unlockedCount == 36)
    #expect(high.isComplete && high.next == nil && high.newest == "4")
    let low = try decodeProgress(#"{"version":1,"unlockedCount":0,"pendingUnlock":false,"records":{},"recentAcrossSet":[]}"#)
    #expect(low.unlockedCount == 2)
    #expect(low.newest == "M")
    #expect(HomeSummary(progress: low, rule: UnlockPace.standard.rule).kind == .firstRun)
}

@Test func decodingToleratesMissingFields() throws {
    let p = try decodeProgress(#"{"unlockedCount":3}"#)
    #expect(p.unlocked == ["K", "M", "R"])
    #expect(!p.pendingUnlock)
    #expect(p.record("K", .keying) == SkillRecord())
}

@Test func decodingTrimsOversizedWindows() throws {
    let recent = Array(repeating: "true", count: 25).joined(separator: ",")
    let across = Array(repeating: "false", count: 60).joined(separator: ",")
    let p = try decodeProgress(#"{"unlockedCount":2,"records":{"K/keying":{"recent":[\#(recent)],"total":25}},"recentAcrossSet":[\#(across)]}"#)
    #expect(p.record("K", .keying).recent.count == 20)
    #expect(p.record("K", .keying).total == 25)
    #expect(!p.isSetSolid(UnlockPace.strict.rule))
}

@Test func decodingDropsRecordsForUnknownCharacters() throws {
    let p = try decodeProgress(#"{"unlockedCount":2,"records":{"k/keying":{"recent":[true],"total":1},"K/typing":{"recent":[true],"total":1}}}"#)
    #expect(!p.hasLoggedAttempts)
}

@Test func encodedKeysAreStable() throws {
    let data = try JSONEncoder().encode(LearnerProgress.initial)
    let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    #expect(Set(object?.keys.map { $0 } ?? []) == ["version", "unlockedCount", "pendingUnlock", "records", "recentAcrossSet"])
    #expect(object?["version"] as? Int == 1)
}

@Test func skillRecordInitTrimsToWindow() {
    let r = SkillRecord(recent: Array(repeating: false, count: 30), total: 30)
    #expect(r.recent.count == 20)
}

@Test func ditEstimatorClampsOnInitAndDecode() throws {
    #expect(DitEstimator(dit: 0).dit == DitEstimator.minimum)
    #expect(DitEstimator(dit: 5).dit == DitEstimator.maximum)
    let decoded = try JSONDecoder().decode(DitEstimator.self, from: Data(#"{"dit":0}"#.utf8))
    #expect(decoded.dit == DitEstimator.minimum)
    #expect(DitEstimator(dit: .nan).dit == DitEstimator.initial)
    #expect(DitEstimator(dit: .infinity).dit == DitEstimator.initial)
    let missing = try JSONDecoder().decode(DitEstimator.self, from: Data("{}".utf8))
    #expect(missing.dit == DitEstimator.initial)
}

@Test func dayLogDropsBadKeysAndNegativeCounts() throws {
    let json = #"{"version":1,"days":{"2026-11-24":{"count":12,"met":false},"nonsense":{"count":3,"met":true},"2026-11-23":{"count":-4,"met":true},"2026-11-22":{}}}"#
    let log = try JSONDecoder().decode(DayLog.self, from: Data(json.utf8))
    #expect(log.count(on: DayKey("2026-11-24")!) == 12)
    #expect(log.count(on: DayKey("2026-11-23")!) == 0)
    #expect(log.isMet(on: DayKey("2026-11-23")!))
    #expect(log.count(on: DayKey("2026-11-22")!) == 0)
    #expect(!log.isMet(on: DayKey("2026-11-22")!))
}

@Test func dayLogDecodesFromAnEmptyObject() throws {
    #expect(try JSONDecoder().decode(DayLog.self, from: Data("{}".utf8)) == DayLog())
}

@Test func dayLogSurvivesAMalformedDay() throws {
    let json = #"{"days":{"2026-11-24":"twelve","2026-11-23":{"count":5,"met":false}}}"#
    let log = try JSONDecoder().decode(DayLog.self, from: Data(json.utf8))
    #expect(log.count(on: DayKey("2026-11-24")!) == 0)
    #expect(log.count(on: DayKey("2026-11-23")!) == 5)
}

@Test func dayLogRoundTrips() throws {
    var log = DayLog()
    log.add(on: DayKey("2026-11-24")!, goal: 1)
    log.add(on: DayKey("2026-11-23")!, goal: 5)
    let data = try JSONEncoder().encode(log)
    #expect(try JSONDecoder().decode(DayLog.self, from: data) == log)
}

@Test func dayLogSurvivesDaysOfTheWrongShape() throws {
    #expect(try JSONDecoder().decode(DayLog.self, from: Data(#"{"version":1,"days":7}"#.utf8)) == DayLog())
    let json = #"{"days":{"2026-11-24":null,"2026-11-23":{"count":1.5},"2026-11-22":{"count":4}}}"#
    let log = try JSONDecoder().decode(DayLog.self, from: Data(json.utf8))
    #expect(log.count(on: DayKey("2026-11-24")!) == 0)
    #expect(log.count(on: DayKey("2026-11-23")!) == 0)
    #expect(log.count(on: DayKey("2026-11-22")!) == 4)
}

/// A count at the integer limit would trap on the next answer, on every launch.
@Test func dayLogClampsAnAbsurdCount() throws {
    let json = #"{"days":{"2026-11-24":{"count":9223372036854775807,"met":true}}}"#
    var log = try JSONDecoder().decode(DayLog.self, from: Data(json.utf8))
    #expect(log.count(on: DayKey("2026-11-24")!) == 1_000_000)
    log.add(on: DayKey("2026-11-24")!, goal: 30)
    #expect(log.count(on: DayKey("2026-11-24")!) == 1_000_001)
}
