import XCTest

/// The rules of the ring, without the app: what starts a renewal and what doesn't.
final class SpinTests: XCTestCase {
    private func ready() -> Spin {
        var s = Spin()
        s.armed = true
        return s
    }

    /// Lets the ring go on for `seconds` with `grip` on it and returns how often it caught fire.
    private func go(_ s: inout Spin, _ seconds: Double, grip: Double? = nil) -> Int {
        s.grip = grip
        var fires = 0
        for _ in 0..<Int(seconds * 120) where s.step(1 / 120) { fires += 1 }
        return fires
    }

    func testATouchOrASlowDragDoesNothing() {
        var s = ready()
        XCTAssertEqual(go(&s, 0.3, grip: 0), 0)
        XCTAssertEqual(go(&s, 20, grip: 5), 0)
        XCTAssertEqual(s.charge, 0)
        XCTAssertEqual(go(&s, 20), 0)
        XCTAssertEqual(s.angle, 0, "it goes back home")
        XCTAssertTrue(s.still)
    }

    func testOneShortFlickIsNotEnough() {
        for speed in [14.0, 60] {
            var s = ready()
            XCTAssertEqual(go(&s, 0.12, grip: speed) + go(&s, 25), 0)
            XCTAssertTrue(s.still)
        }
    }

    /// A brisk circle takes a finger about half a second; one in a second is still brisk.
    func testOneBriskTurnIsEnough() {
        for (speed, seconds) in [(12.0, 0.5), (-12, 0.5), (6.3, 1), (20, 0.3)] {
            var s = ready()
            XCTAssertEqual(go(&s, seconds, grip: speed) + go(&s, 2), 1, "\(speed)")
            XCTAssertEqual(s.mode, .running)
        }
        // Half of one isn't, and two halves with a rest between aren't either.
        var s = ready()
        XCTAssertEqual(go(&s, 0.25, grip: 12) + go(&s, 4) + go(&s, 0.25, grip: 12) + go(&s, 25), 0)
        XCTAssertTrue(s.still)
    }

    func testFlickAfterFlickCatchesFireOnce() {
        for direction in [1.0, -1.0] {
            var s = ready()
            var fires = 0
            for _ in 0..<8 { fires += go(&s, 0.15, grip: 20 * direction) + go(&s, 0.35) }
            XCTAssertEqual(fires, 1)
            XCTAssertEqual(s.mode, .running)
            // It goes on turning the way it was spun, and more spinning changes nothing.
            XCTAssertEqual(go(&s, 5, grip: 25 * direction), 0)
            XCTAssertGreaterThan(s.speed * direction, 3)
            s.finish()
            XCTAssertEqual(go(&s, 3), 0)
            XCTAssertEqual(s.angle, 0)
            XCTAssertTrue(s.still)
        }
    }

    func testWithoutBeingArmedItOnlyTurns() {
        var s = Spin()
        XCTAssertEqual(go(&s, 10, grip: 28), 0)
        XCTAssertEqual(s.charge, 0)
        XCTAssertEqual(go(&s, 20), 0)
        XCTAssertTrue(s.still)
    }

    func testTheButtonTurnsItToo() {
        var s = ready()
        s.run()
        XCTAssertEqual(go(&s, 4), 0)
        XCTAssertGreaterThan(s.speed, 3)
        s.finish()
        _ = go(&s, 3)
        XCTAssertTrue(s.still)
    }

    func testComingHomeHasNoJumps() {
        var s = ready()
        s.run()
        _ = go(&s, 4)
        s.finish()
        var before = s.speed
        for _ in 0..<(120 * 2) {
            _ = s.step(1 / 120)
            XCTAssertLessThan(abs(s.speed - before), 1.2)
            before = s.speed
        }
    }
}
