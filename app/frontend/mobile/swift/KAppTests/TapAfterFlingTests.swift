import Testing
@testable import KApp

/// A touch that stops a moving canvas only stops it; the next one selects (#311).
struct TapAfterFlingTests {

    /// A whole touch that ends as a tap: down, up, and the tap's answer.
    private func tap(_ taps: inout TapAfterFling, flingActive: Bool) -> Bool {
        taps.fingerDown(flingActive: flingActive)
        taps.fingerUp()
        return taps.tapSelects()
    }

    @Test func aTapWithNothingMovingSelects() {
        var taps = TapAfterFling()
        let result1 = tap(&taps, flingActive: false)
        #expect(result1)
    }

    @Test func aTapThatStopsAFlingOnlyStopsIt() {
        var taps = TapAfterFling()
        let result1 = tap(&taps, flingActive: true)
        #expect(!result1)
    }

    @Test func theTapAfterThatOneSelects() {
        var taps = TapAfterFling()
        let result1 = tap(&taps, flingActive: true)
        #expect(!result1)
        let result2 = tap(&taps, flingActive: false)
        #expect(result2)
    }

    @Test func aFingerThatRestsAndLiftsLeavesNothingForTheNextTouch() {
        var taps = TapAfterFling()
        // It stopped a fling and rested: no tap was ever reported for it.
        taps.fingerDown(flingActive: true)
        taps.fingerUp()
        let result1 = tap(&taps, flingActive: false)
        #expect(result1)
    }

    @Test func aDragReportsOnEveryMoveButOnlyItsFirstEventCounts() {
        var taps = TapAfterFling()
        taps.fingerDown(flingActive: true)
        taps.fingerDown(flingActive: false)   // the same touch, moving: the fling was already stopped by then
        taps.fingerUp()
        let result1 = taps.tapSelects()
        #expect(!result1)
    }

    @Test func aTapIsConsumedOnlyOnce() {
        var taps = TapAfterFling()
        taps.fingerDown(flingActive: true)
        taps.fingerUp()
        let result1 = taps.tapSelects()
        #expect(!result1)
        let result2 = taps.tapSelects()
        #expect(result2)
    }
}
