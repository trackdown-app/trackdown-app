import Testing

@testable import Railway

@Suite("Railway timeline")
@MainActor
struct TimelineTests {
    /// Keeps every progress a movement was put at.
    private final class Recorder {
        var values: [Float] = []
    }

    @Test("Moves a part from start to end after its delay, then rests")
    func movesThenRests() throws {
        let timeline = Timeline()
        let part = Recorder()
        timeline.add(delay: 1, duration: 2, easing: .linear) { part.values.append($0) }
        #expect(part.values == [0])

        timeline.advance(by: 0.5)
        #expect(part.values == [0])
        timeline.advance(by: 1.5)
        #expect(part.values.last == 0.5)
        #expect(timeline.isMoving)
        timeline.advance(by: 5)
        #expect(part.values.last == 1)
        #expect(!timeline.isMoving)
    }

    @Test("Goes straight to the end for less motion, for what is moving too")
    func still() {
        let timeline = Timeline()
        let moving = Recorder()
        timeline.add(duration: 2, easing: .linear) { moving.values.append($0) }
        timeline.isStill = true
        #expect(moving.values.last == 1)

        let later = Recorder()
        timeline.add(duration: 2, easing: .linear) { later.values.append($0) }
        #expect(later.values == [1])
        #expect(!timeline.isMoving)
    }

    @Test("Ends what is moving for another puzzle, and moves what comes after")
    func finishAll() {
        let timeline = Timeline()
        let lifting = Recorder()
        timeline.add(duration: 2, easing: .linear) { lifting.values.append($0) }
        timeline.finishAll()
        #expect(lifting.values == [0, 1])

        let next = Recorder()
        timeline.add(duration: 2, easing: .linear) { next.values.append($0) }
        timeline.advance(by: 1)
        #expect(next.values.last == 0.5)
        #expect(lifting.values == [0, 1])
    }

    @Test("Every easing starts at nothing and ends exactly at its end", arguments: Easing.allCases)
    func easings(easing: Easing) {
        #expect(abs(easing(0)) < 0.001)
        #expect(abs(easing(1) - 1) < 0.001)
    }
}
