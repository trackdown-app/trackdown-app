import Foundation
import Testing
import simd

@testable import Railway

@Suite("Tilt")
struct TiltTests {
    private static let frame: Float = 1 / 30

    /// Gravity on a phone whose top is raised by `raised` degrees from lying flat and whose right side then hangs down
    /// by `turned` degrees.
    private func held(raised: Float, turned: Float = 0) -> SIMD3<Float> {
        let (up, side) = (raised * .pi / 180, turned * .pi / 180)
        return [sin(side), -sin(up) * cos(side), -cos(up) * cos(side)]
    }

    private func settled(raised: Float) -> Tilt {
        var tilt = Tilt()
        tilt.update(gravity: held(raised: raised), after: 0)
        return tilt
    }

    @Test("Looks straight on however the phone is held at first", arguments: [Float(0), 45, 80, 130])
    func startsStraight(raised: Float) {
        #expect(settled(raised: raised).lean == .zero)
    }

    @Test("Leans to the side that comes nearer", arguments: [Float(10), 45, 80])
    func leansAround(raised: Float) {
        var tilt = settled(raised: raised)
        tilt.update(gravity: held(raised: raised, turned: 15), after: Self.frame)
        #expect(tilt.lean.x > 0.4)
        #expect(abs(tilt.lean.y) < 0.15)

        tilt = settled(raised: raised)
        tilt.update(gravity: held(raised: raised, turned: -15), after: Self.frame)
        #expect(tilt.lean.x < -0.4)
    }

    @Test("Leans over the table as the top of the phone comes up", arguments: [Float(10), 45, 80, 120])
    func leansOver(raised: Float) {
        var tilt = settled(raised: raised)
        tilt.update(gravity: held(raised: raised + 15), after: Self.frame)
        #expect(tilt.lean.y > 0.4)
        #expect(abs(tilt.lean.x) < 0.01)

        tilt = settled(raised: raised)
        tilt.update(gravity: held(raised: raised - 15), after: Self.frame)
        #expect(tilt.lean.y < -0.4)
    }

    @Test("Never leans further than all the way")
    func staysInReach() {
        var tilt = settled(raised: 45)
        for turned: Float in [90, -90, 180] {
            tilt.update(gravity: held(raised: 45, turned: turned), after: Self.frame)
            #expect(abs(tilt.lean.x) <= 1 && abs(tilt.lean.y) <= 1)
        }
    }

    @Test("Takes a new grip as the rest within a few seconds")
    func settles() {
        var tilt = settled(raised: 45)
        for _ in 0..<Int(15 / Self.frame) {
            tilt.update(gravity: held(raised: 70, turned: 20), after: Self.frame)
        }
        #expect(length(tilt.lean) < 0.05)
    }

    @Test("Does not move for a hand that is never quite still")
    func ignoresTremble() {
        var tilt = settled(raised: 45)
        for step in 0..<90 {
            tilt.update(gravity: held(raised: 45, turned: step.isMultiple(of: 2) ? 0.1 : -0.1), after: Self.frame)
            #expect(tilt.lean == .zero)
        }
    }

    @Test("Has no lean without a reading of gravity across the screen")
    func onItsSide() {
        var tilt = Tilt()
        tilt.update(gravity: [1, 0, 0], after: 0)
        tilt.update(gravity: [1, -0.01, 0], after: Self.frame)
        #expect(tilt.lean.y == 0)
    }
}
