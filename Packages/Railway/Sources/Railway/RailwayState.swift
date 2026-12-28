import GameCore

/// What the model railway shows for a game: the guess list's trips, and the crate on or off.
///
/// It is made from what the guess list has and nothing else, so the drawing cannot give the station away: an unknown
/// change is a platform with a "?", and the station under the crate is the same model for every puzzle.
public struct RailwayState: Sendable, Hashable {
    /// The puzzle on the table. Another puzzle's guesses are simply there; their trains are not sent again.
    var puzzle: GameKey
    var trips: [RailwayTrip]
    /// Whether the game is over, so the crate is off the station.
    var isOpen: Bool
    /// Whether the station was found. Only a win throws paper.
    var isWon: Bool

    /// - Parameters:
    ///   - puzzle: The game's puzzle.
    ///   - guesses: Every guess with its trip as the guess list shows it, oldest first.
    ///   - status: Where the game stands.
    public init(puzzle: GameKey, guesses: [GuessTrip], status: Game.Status) {
        self.puzzle = puzzle
        self.trips = RailwayLayout.trips(for: guesses)
        self.isOpen = status == .solved || status == .lost
        self.isWon = status == .solved
    }
}
