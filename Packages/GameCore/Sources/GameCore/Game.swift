import Foundation

/// A game of Klondike. Stored are only the deal and the moves; the table follows from playing them again.
public struct Game: Sendable, Codable, Identifiable {
    public static let app = "solitaire"

    public var facts: Facts
    /// Only for the deal of the day.
    public let day: Int?
    public let seed: UInt32, draw: Int
    public private(set) var table: Table, moves: [Move] = [], past: [Table] = []
    public var undos: Int, hints: Int

    public init(facts: Facts? = nil, day: Int? = nil, seed: UInt32, draw: Int, moves: String = "", undos: Int = 0, hints: Int = 0) throws {
        guard draw == 1 || draw == 3, undos >= 0, hints >= 0 else { throw Failure.notAGame }
        self.facts = try facts ?? Facts()
        (self.day, self.seed, self.draw, self.undos, self.hints) = (day, seed, draw, undos, hints)
        table = Table(seed: seed, draw: draw)
        for text in moves.split(separator: " ") { guard let move = Move(text), play(move) else { throw Failure.notAGame } }
    }
    /// The same deal for everybody on the same day.
    public static func dailySeed(_ day: Int) -> UInt32 {
        var random = SeededRandom(seed: mixed(Day.seed, day))
        return deals[random.below(deals.count)]
    }

    public var id: String { facts.id }
    public var slot: String { day == nil ? "free" : "daily" }
    public var isWon: Bool { table.isWon }
    public var started: Bool { !moves.isEmpty }
    public var canUndo: Bool { !past.isEmpty }
    public var progress: Double { Double(table.done.reduce(0, +)) / 52 }

    @discardableResult public mutating func play(_ move: Move) -> Bool {
        guard table.allows(move) else { return false }
        past.append(table)
        table.play(move)
        moves.append(move)
        return true
    }
    @discardableResult public mutating func undo() -> Bool {
        guard let last = past.popLast() else { return false }
        table = last
        moves.removeLast()
        undos += 1
        return true
    }

    public func outcome(finishedAt: Double = Facts.now()) -> Outcome {
        Outcome(id: id, slot: slot, day: day, won: isWon, draw: draw, moves: moves.count, undos: undos, hints: hints, seconds: facts.seconds, finishedAt: finishedAt)
    }

    // MARK: Storing

    private enum Key: String, CodingKey { case id, day, seed, draw, moves, undos, hints, seconds, updatedAt }
    public init(from decoder: any Decoder) throws {
        let r = try decoder.container(keyedBy: Key.self)
        let facts = try Facts(id: r.decode(String.self, forKey: .id), seconds: r.decode(Double.self, forKey: .seconds), updatedAt: r.decode(Double.self, forKey: .updatedAt))
        try self.init(facts: facts, day: r.decodeIfPresent(Int.self, forKey: .day), seed: r.decode(UInt32.self, forKey: .seed), draw: r.decode(Int.self, forKey: .draw),
                      moves: r.decode(String.self, forKey: .moves), undos: r.decode(Int.self, forKey: .undos), hints: r.decode(Int.self, forKey: .hints))
    }
    public func encode(to encoder: any Encoder) throws {
        var r = encoder.container(keyedBy: Key.self)
        try r.encode(id, forKey: .id)
        try r.encode(day, forKey: .day)
        try r.encode(seed, forKey: .seed)
        try r.encode(draw, forKey: .draw)
        try r.encode(moves.map(\.text).joined(separator: " "), forKey: .moves)
        try r.encode(undos, forKey: .undos)
        try r.encode(hints, forKey: .hints)
        try r.encode(facts.seconds, forKey: .seconds)
        try r.encode(facts.updatedAt, forKey: .updatedAt)
    }
}

/// How a game ended.
public struct Outcome: Codable, Identifiable, Equatable, Sendable {
    public var id: String, slot: String, day: Int?, won: Bool, draw: Int, moves: Int, undos: Int, hints: Int, seconds: Double, finishedAt: Double
    var isUsable: Bool { ["free", "daily"].contains(slot) && [1, 3].contains(draw) && [moves, undos, hints].allSatisfy { $0 >= 0 } }

    private enum Key: String, CodingKey { case id, slot, day, won, draw, moves, undos, hints, seconds, finishedAt }
    /// Written out because the web app wants `day` even when it is null.
    public func encode(to encoder: any Encoder) throws {
        var r = encoder.container(keyedBy: Key.self)
        try r.encode(id, forKey: .id)
        try r.encode(slot, forKey: .slot)
        try r.encode(day, forKey: .day)
        try r.encode(won, forKey: .won)
        try r.encode(draw, forKey: .draw)
        try r.encode(moves, forKey: .moves)
        try r.encode(undos, forKey: .undos)
        try r.encode(hints, forKey: .hints)
        try r.encode(seconds, forKey: .seconds)
        try r.encode(finishedAt, forKey: .finishedAt)
    }
}
