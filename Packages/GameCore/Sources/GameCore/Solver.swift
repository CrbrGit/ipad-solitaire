/// Looks for a way to win from any position, for the hints. The same way as the web app, `site/js/solver.js`.
public enum Solver {
    public enum Answer: Equatable, Sendable {
        case way([Move])
        /// It is certain that no way leads to a win.
        case lost
        /// The limit gave no answer.
        case unknown
    }

    public static func solve(_ table: Table, limit: Int = 4000) -> Answer {
        if table.isWon { return .way([]) }
        let quick = search(table, limit, all: false)
        if case .way = quick { return quick }
        return search(table, limit, all: true)
    }

    private struct Choice { var weight: Double, turns: Int, move: Move }
    private struct Key: Hashable { var columns: Set<Table.Column>, done: [Int], turned: Int }
    private struct Place { var table: Table, list: [Choice], next = 0, steps: Int }

    /// The cards that can come to the top of the waste, each with the number of turns of the stock that brings it there.
    private static func reachable(_ table: Table) -> [(Card, Int)] {
        var found: [(Card, Int)] = [], seen = Set<Card>(), turns = 0, began = false
        var stock = table.stock, waste = table.waste
        guard !stock.isEmpty || !waste.isEmpty else { return [] }
        while true {
            if let top = waste.last, seen.insert(top).inserted { found.append((top, turns)) }
            // From the first full round on, everything repeats.
            if stock.isEmpty {
                if began { return found }
                began = true
                stock = waste.reversed()
                waste = []
            } else { for _ in 0..<min(table.draw, stock.count) { waste.append(stock.removeLast()) } }
            turns += 1
        }
    }

    /// All moves worth trying, the most promising first. With `all`, really all.
    private static func choices(_ table: Table, all: Bool) -> [Choice] {
        let columns = table.columns, done = table.done
        var list: [Choice] = []
        func low(_ red: Bool) -> Int { red ? min(done[1], done[2]) : min(done[0], done[3]) }
        // Nothing on the table can need such a card any more.
        func spare(_ card: Card) -> Bool { card.rank <= min(low(!card.isRed) + 1, low(card.isRed) + 2) }
        let ends = columns.map(\.cards.last), empty = columns.firstIndex { $0.cards.isEmpty }
        for i in 0..<7 {
            let hidden = columns[i].hidden, cards = columns[i].cards
            guard let top = cards.last else { continue }
            if done[top.suit] == top.rank {
                let move = Move.toFoundation(.column(i))
                if spare(top) { return [Choice(weight: 0, turns: 0, move: move)] }
                list.append(Choice(weight: cards.count - 1 == hidden && hidden > 0 ? 90 : 55, turns: 0, move: move))
            }
            for start in hidden..<cards.count {
                let card = cards[start], whole = start == hidden, count = cards.count - start
                for j in 0..<7 where j != i && card.fits(ends[j]) {
                    if ends[j] == nil, j != empty || (whole && hidden == 0) { continue }
                    var weight = 0.0
                    if whole { weight = hidden > 0 ? 80 + Double(hidden) : 60 } else if done[cards[start - 1].suit] == cards[start - 1].rank { weight = 45 }
                    if weight > 0 || all { list.append(Choice(weight: weight, turns: 0, move: .toColumn(.column(i), j, count: count))) }
                }
            }
        }
        for (card, turns) in reachable(table) {
            let late = Double(turns) / 100
            if done[card.suit] == card.rank {
                if spare(card), table.draw == 1 { return [Choice(weight: 0, turns: turns, move: .toFoundation(.waste))] }
                list.append(Choice(weight: 70 - late, turns: turns, move: .toFoundation(.waste)))
            }
            for j in 0..<7 where card.fits(ends[j]) && (ends[j] != nil || j == empty) {
                list.append(Choice(weight: (ends[j] == nil ? 58 : 50) - late, turns: turns, move: .toColumn(.waste, j, count: 1)))
            }
        }
        if all {
            for suit in 0..<4 where done[suit] > 0 {
                let card = Card(suit: suit, rank: done[suit] - 1)
                for j in 0..<7 where card.fits(ends[j]) && (ends[j] != nil || j == empty) { list.append(Choice(weight: -1, turns: 0, move: .toColumn(.foundation(suit), j, count: 1))) }
            }
        }
        return list.enumerated().sorted { ($1.element.weight, $0.offset) < ($0.element.weight, $1.offset) }.map(\.element)
    }

    private static func key(_ table: Table) -> Key {
        // Empty columns are alike, all others differ in their cards.
        Key(columns: Set(table.columns), done: table.done, turned: table.draw == 1 ? 0 : table.waste.count)
    }

    private static func search(_ start: Table, _ limit: Int, all: Bool) -> Answer {
        var seen: Set = [key(start)], path: [Move] = [], open = [Place(table: start, list: choices(start, all: all), steps: 0)], looked = 0
        while let here = open.last {
            if here.next == here.list.count {
                open.removeLast()
                path.removeLast(here.steps)
                continue
            }
            open[open.count - 1].next += 1
            let choice = here.list[here.next]
            var table = here.table
            for _ in 0..<choice.turns { table.play(.stock) }
            table.play(choice.move)
            guard seen.insert(key(table)).inserted else { continue }
            path += Array(repeating: .stock, count: choice.turns) + [choice.move]
            if table.isWon { return .way(path) }
            looked += 1
            if looked >= limit { return .unknown }
            open.append(Place(table: table, list: choices(table, all: all), steps: choice.turns + 1))
        }
        return .lost
    }
}
