import GameCore
import Testing

@testable import Railway

@Suite("Railway layout")
struct RailwayLayoutTests {
    private func trip(_ guess: StationCode, _ before: Int, _ change: Int, _ after: Int) -> GuessTrip {
        GuessTrip(
            guess: guess, correct: false,
            steps: [
                .ride(train: "IC", minutes: before), .change(station: nil, minutes: change),
                .ride(train: "SPR", minutes: after),
            ])
    }

    private func direct(_ guess: StationCode, _ minutes: Int) -> GuessTrip {
        GuessTrip(guess: guess, correct: false, steps: [.ride(train: "IC", minutes: minutes)])
    }

    private let found = GuessTrip(guess: "ut", correct: true, steps: [])
    private let puzzle = GameKey(network: .nl, number: 3)

    private func isClose(_ a: Float, _ b: Float) -> Bool { abs(a - b) < 0.001 }

    @Test("Runs a trip to the crate, its parts end to end")
    func endToEnd() throws {
        let laid = try #require(RailwayLayout.trips(for: [trip("mt", 60, 15, 30)]).first)
        try #require(laid.rides.count == 2 && laid.changes.count == 1)

        #expect(laid.rides[0].from == laid.start)
        #expect(laid.changes[0].from == laid.rides[0].to)
        #expect(laid.rides[1].from == laid.changes[0].to)
        #expect(laid.rides[1].to == -RailwayLayout.portalGap)
        #expect(isClose(laid.start, -RailwayLayout.portalGap - 105 / 150 * RailwayLayout.boardLength))
        #expect(laid.rides.map(\.line) == [0, 1])
        #expect(laid.changes[0].isKnown == false)
    }

    @Test("Lays a trip as long as its line in the guess list", arguments: [(40, 40.0 / 150), (3, 0.14), (400, 1)])
    func sharesTheListsScale(minutes: Int, fraction: Double) throws {
        let laid = try #require(RailwayLayout.trips(for: [direct("mt", minutes)]).first)

        #expect(isClose(laid.start, -RailwayLayout.portalGap - Float(fraction) * RailwayLayout.boardLength))
    }

    @Test("Keeps a ride and a change of a minute long enough to see")
    func leastLengths() throws {
        let laid = try #require(RailwayLayout.trips(for: [trip("asd", 1, 1, 1)]).first)

        #expect(laid.rides.allSatisfy { $0.length > 1 })
        #expect(laid.changes.allSatisfy { $0.length > 1 })
    }

    @Test("Gives every guess its own track and the correct one no trip")
    func tracks() {
        let trips = RailwayLayout.trips(for: [direct("mt", 90), direct("gn", 60), found])

        #expect(trips.map(\.guess) == ["mt", "gn"])
        #expect(trips.map(\.track) == [0, 1])
    }

    @Test("Sets the tracks out evenly around the middle")
    func trackPlaces() {
        #expect(isClose(RailwayLayout.trackZ(0), -RailwayLayout.trackZ(RailwayLayout.trackCount - 1)))
    }

    @Test("Stands a gantry at each half hour, where a trip that long starts")
    func gantries() throws {
        #expect(RailwayLayout.gantries.count == 4)
        let laid = try #require(RailwayLayout.trips(for: [direct("ut", 30)]).first)
        #expect(isClose(laid.start, -RailwayLayout.gantries[0]))
    }

    @Test("Marks a change once its station is known")
    func knownChange() throws {
        let guess = GuessTrip(
            guess: "mt", correct: false,
            steps: [
                .ride(train: "IC", minutes: 50), .change(station: "ehv", minutes: 5), .ride(train: "IC", minutes: 20),
            ])
        let laid = try #require(RailwayLayout.trips(for: [guess]).first)
        #expect(laid.changes.map(\.isKnown) == [true])
    }

    @Test(
        "Lifts the crate once the game is over, and celebrates only a win",
        arguments: [
            (Game.Status.restoring, false, false), (.playing, false, false), (.solved, true, true),
            (.lost, true, false),
        ])
    func ending(status: Game.Status, isOpen: Bool, isWon: Bool) {
        let state = RailwayState(puzzle: puzzle, guesses: [direct("mt", 90)], status: status)
        #expect(state.isOpen == isOpen)
        #expect(state.isWon == isWon)
    }
}
