/// Cards are 0 to 51: 13 of spades, hearts, diamonds, clubs, each from ace to king.
public struct Card: Hashable, Sendable, Identifiable {
    public let number: Int
    public init(_ number: Int) { self.number = number }
    public init(suit: Int, rank: Int) { number = suit * 13 + rank }
    public var id: Int { number }
    public var suit: Int { number / 13 }
    public var rank: Int { number % 13 }
    public var isRed: Bool { (13..<39).contains(number) }
    /// Whether it may lie on `other` in a column; nil is an empty one.
    public func fits(_ other: Card?) -> Bool { other.map { rank + 1 == $0.rank && isRed != $0.isRed } ?? (rank == 12) }
}

public enum Move: Hashable, Sendable {
    /// Turns cards from the stock, or the waste over when it is empty.
    case stock
    case toFoundation(Source)
    /// The number of cards counts only between columns.
    case toColumn(Source, Int, count: Int)

    public enum Source: Hashable, Sendable { case waste, column(Int), foundation(Int) }

    public var source: Source? {
        switch self {
        case .stock: nil
        case .toFoundation(let source), .toColumn(let source, _, _): source
        }
    }

    private static let digits = Array("123456789abc"), suits = Array("ABCD")
    /// The text used by both apps: `s`, or from and to, see the specification.
    public init?(_ text: some StringProtocol) {
        let letters = Array(text)
        if letters == ["s"] { self = .stock; return }
        guard letters.count == 2 || letters.count == 3 else { return nil }
        let source: Source
        if letters[0] == "w" { source = .waste } else if let suit = Self.suits.firstIndex(of: letters[0]) { source = .foundation(suit) }
        else if let column = Self.digits.prefix(7).firstIndex(of: letters[0]) { source = .column(column) } else { return nil }
        if letters[1] == "f" {
            if case .foundation = source { return nil }
            guard letters.count == 2 else { return nil }
            self = .toFoundation(source)
            return
        }
        guard let target = Self.digits.prefix(7).firstIndex(of: letters[1]) else { return nil }
        if case .column(let from) = source {
            guard letters.count == 3, from != target, let count = Self.digits.firstIndex(of: letters[2]) else { return nil }
            self = .toColumn(source, target, count: count + 1)
        } else {
            guard letters.count == 2 else { return nil }
            self = .toColumn(source, target, count: 1)
        }
    }
    public var text: String {
        func name(_ source: Source) -> String {
            switch source {
            case .waste: "w"
            case .column(let i): String(i + 1)
            case .foundation(let suit): String(Self.suits[suit])
            }
        }
        switch self {
        case .stock: return "s"
        case .toFoundation(let source): return name(source) + "f"
        case .toColumn(let source, let target, let count):
            if case .column = source { return name(source) + String(target + 1) + String(Self.digits[count - 1]) }
            return name(source) + String(target + 1)
        }
    }
}

/// The cards on the table.
public struct Table: Hashable, Sendable {
    public struct Column: Hashable, Sendable {
        /// How many of its cards, from the first, lie face down.
        public var hidden: Int, cards: [Card]
    }
    public let draw: Int
    public var columns: [Column]
    /// The last card of each pile is the upper one.
    public var stock: [Card], waste: [Card] = []
    /// How many cards of each suit are done.
    public var done = [0, 0, 0, 0]

    public init(seed: UInt32, draw: Int) {
        var random = SeededRandom(seed: seed)
        let deck = random.shuffled((0..<52).map(Card.init))
        self.draw = draw
        columns = (0..<7).map { Column(hidden: $0, cards: []) }
        var next = 0
        for row in 0..<7 { for column in row..<7 { columns[column].cards.append(deck[next]); next += 1 } }
        stock = Array(deck[next...])
    }

    public var isWon: Bool { done == [13, 13, 13, 13] }
    /// Whether nothing lies face down any more.
    public var isOpen: Bool { columns.allSatisfy { $0.hidden == 0 } }

    /// The cards a move takes, or nil.
    public func taken(_ move: Move) -> [Card]? {
        let count = if case .toColumn(_, _, let n) = move { n } else { 1 }
        switch move.source {
        case nil: return nil
        case .waste: return waste.last.map { [$0] }
        case .foundation(let suit): return done[suit] > 0 ? [Card(suit: suit, rank: done[suit] - 1)] : nil
        case .column(let i):
            let column = columns[i]
            return count >= 1 && count <= column.cards.count - column.hidden ? Array(column.cards.suffix(count)) : nil
        }
    }
    public func allows(_ move: Move) -> Bool {
        if move == .stock { return !stock.isEmpty || !waste.isEmpty }
        guard let cards = taken(move), let first = cards.first else { return false }
        switch move {
        case .stock: return false
        case .toFoundation: return done[first.suit] == first.rank
        case .toColumn(let source, let target, _): return source != .column(target) && first.fits(columns[target].cards.last)
        }
    }
    /// Only for moves that are allowed.
    public mutating func play(_ move: Move) {
        guard let source = move.source, let cards = taken(move) else {
            if !stock.isEmpty { for _ in 0..<min(draw, stock.count) { waste.append(stock.removeLast()) } } else { stock = waste.reversed(); waste = [] }
            return
        }
        switch source {
        case .waste: waste.removeLast()
        case .foundation(let suit): done[suit] -= 1
        case .column(let i):
            columns[i].cards.removeLast(cards.count)
            if !columns[i].cards.isEmpty, columns[i].hidden == columns[i].cards.count { columns[i].hidden -= 1 }
        }
        if case .toColumn(_, let target, _) = move { columns[target].cards += cards } else { done[cards[0].suit] += 1 }
    }

    /// Moves that end the game when nothing is left to decide, or nil.
    public func ending() -> [Move]? {
        guard isOpen, !isWon else { return nil }
        var table = self, moves: [Move] = [], idle = 0
        while !table.isWon {
            let up = ((0..<7).map { Move.toFoundation(.column($0)) } + [.toFoundation(.waste)]).first(where: table.allows)
            if up != nil { idle = 0 } else {
                idle += 1
                if idle > 60 || !table.allows(.stock) { return nil }
            }
            let move = up ?? .stock
            table.play(move)
            moves.append(move)
        }
        return moves
    }

    /// All allowed moves of these cards from this place, the best first: to the foundations, onto another card, to an empty column.
    public func moves(from source: Move.Source, count: Int) -> [Move] {
        var list: [Move] = []
        if count == 1, case .foundation = source {} else if count == 1 { list.append(.toFoundation(source)) }
        list += (0..<7).filter { !columns[$0].cards.isEmpty }.map { .toColumn(source, $0, count: count) }
        list += (0..<7).filter { columns[$0].cards.isEmpty }.map { .toColumn(source, $0, count: count) }
        return list.filter(allows)
    }
    /// Where an open card lies, and the cards that go with it.
    public func origin(of card: Card) -> (source: Move.Source, cards: [Card])? {
        if waste.last == card { return (.waste, [card]) }
        if done[card.suit] - 1 == card.rank { return (.foundation(card.suit), [card]) }
        for (i, column) in columns.enumerated() { if let n = column.cards.firstIndex(of: card), n >= column.hidden { return (.column(i), Array(column.cards[n...])) } }
        return nil
    }
}
