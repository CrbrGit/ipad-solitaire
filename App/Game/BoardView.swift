import GameCore
import SwiftUI

/// What the table shows besides the cards: a drag, hints, questions.
@Observable
final class BoardState {
    struct Drag { let source: Move.Source, cards: [Card]; var offset = CGSize.zero, isFar = false }
    enum Mark: Hashable { case card(Card), stock, base(Int), column(Int) }
    enum Verdict { case lost, unknown }

    fileprivate(set) var drag: Drag?
    /// Cards that travel lie above all others.
    fileprivate(set) var moving: Set<Card> = []
    fileprivate(set) var hinted: Set<Mark> = []
    fileprivate(set) var refused: Mark?
    fileprivate(set) var refusals = 0
    fileprivate(set) var isBusy = false
    fileprivate var verdict: Verdict?
    /// The way found by the last hint. Following it leads to the end; a new one might lead back.
    @ObservationIgnored private var plan: [Move] = []
    @ObservationIgnored private var landing: Task<Void, Never>?

    func undone(_ session: Session) { plan = [] }

    fileprivate func raise(_ cards: [Card]) {
        landing?.cancel()
        moving = Set(cards)
        landing = Task {
            try? await Task.sleep(for: .seconds(0.24))
            if !Task.isCancelled { moving = [] }
        }
    }
    fileprivate func refuse(_ mark: Mark) { (refused, refusals) = (mark, refusals + 1) }

    @discardableResult fileprivate func make(_ move: Move, _ session: Session) -> Bool {
        let taken = session.game.table.taken(move) ?? []
        guard !session.isOver, session.game.table.allows(move) else { return false }
        withAnimation(.easeOut(duration: 0.2)) {
            session.game.play(move)
            raise(move == .stock ? Array(session.game.table.waste.suffix(session.game.draw)) : taken)
        }
        plan = plan.first == move ? Array(plan.dropFirst()) : []
        hinted = []
        Sounds.play(.snap)
        session.changed()
        if session.game.isWon {
            Task {
                try? await Task.sleep(for: .seconds(0.35))
                session.complete("You won in \(session.game.moves.count) moves.", figures: [(session.game.moves.count.formatted(), "Moves")])
            }
        }
        return true
    }
    fileprivate func finish(_ session: Session) {
        guard !isBusy, let moves = session.game.table.ending() else { return }
        isBusy = true
        Task {
            for move in moves where make(move, session) { try? await Task.sleep(for: .seconds(0.095)) }
            isBusy = false
        }
    }

    // MARK: Hints

    func hint(_ session: Session) {
        guard !isBusy, !session.isOver, !session.game.isWon else { return }
        guard plan.first.map(session.game.table.allows) == true else {
            isBusy = true
            let table = session.game.table
            Task {
                let answer = await Self.solve(table, limit: 12_000)
                isBusy = false
                guard table == session.game.table else { return }
                switch answer {
                case .way(let moves):
                    plan = moves
                    point(session)
                case .lost: verdict = .lost
                case .unknown: verdict = .unknown
                }
            }
            return
        }
        point(session)
    }
    @concurrent private nonisolated static func solve(_ table: Table, limit: Int) async -> Solver.Answer { Solver.solve(table, limit: limit) }

    private func point(_ session: Session) {
        guard let move = plan.first else { return }
        session.game.hints += 1
        session.changed()
        let table = session.game.table
        var marks = Set((table.taken(move) ?? []).map(Mark.card))
        switch move {
        case .stock: marks = [table.stock.last.map(Mark.card) ?? .stock]
        case .toFoundation:
            if let card = table.taken(move)?.first { marks.insert(card.rank > 0 ? .card(Card(suit: card.suit, rank: card.rank - 1)) : .base(card.suit)) }
        case .toColumn(_, let column, _): marks.insert(table.columns[column].cards.last.map(Mark.card) ?? .column(column))
        }
        hinted = marks
        Task {
            try? await Task.sleep(for: .seconds(2.4))
            if hinted == marks { hinted = [] }
        }
    }
    /// Whoever can win now could also win before, so halving finds the last position that can be won.
    fileprivate func goBack(_ session: Session) {
        isBusy = true
        let past = session.game.past
        Task {
            let good = await Self.lastGood(past)
            withAnimation(.easeOut(duration: 0.25)) { while session.game.past.count > good, session.game.undo() {} }
            plan = []
            session.changed()
            isBusy = false
        }
    }
    @concurrent private nonisolated static func lastGood(_ past: [Table]) async -> Int {
        var good = 0, bad = past.count
        while bad - good > 1 {
            let middle = (good + bad) / 2
            if case .way = Solver.solve(past[middle]) { good = middle } else { bad = middle }
        }
        return good
    }
}

struct BoardButtons: View {
    let session: Session
    var body: some View { BarButton(title: "Hint", symbol: "lightbulb", id: "hint") { session.board.hint(session) }.disabled(session.isOver) }
}

/// Where everything lies, for one size of the screen.
private struct Places {
    struct Spot { let card: Card; var point: CGPoint, level: Double, isOpen: Bool, isPlayable: Bool, isCovered = false }
    let width: Double, height: Double, gap: Double, left: Double, room: Double
    let table: Table

    init(_ table: Table, in size: CGSize) {
        self.table = table
        width = max(20, min((size.width - 24) / (7 + 6 * 0.14), (size.height - 14) / 1.4 / 3.4)).rounded(.down)
        height = width * 1.4
        gap = width * 0.14
        left = (size.width - 7 * width - 6 * gap) / 2
        room = size.height - 10
    }
    func x(_ column: Int) -> Double { left + Double(column) * (width + gap) }
    let top = 4.0
    var second: Double { top + height + gap * 1.6 }

    /// The upper left corner of each card of a column, squeezed together when it would not fit.
    func column(_ i: Int) -> [CGPoint] {
        let column = table.columns[i]
        let steps = column.cards.indices.map { $0 == 0 ? 0 : ($0 <= column.hidden ? 0.13 : 0.3) * height }, total = steps.reduce(0, +), space = room - second - height - 6
        let squeeze = total > space ? space / total : 1
        var y = second
        return steps.map { step in
            y += step * squeeze
            return CGPoint(x: x(i), y: y)
        }
    }
    var spots: [Spot] {
        var all: [Spot] = []
        for (i, card) in table.stock.enumerated() { all.append(Spot(card: card, point: CGPoint(x: x(0), y: top), level: Double(i), isOpen: false, isPlayable: false, isCovered: i < table.stock.count - 1)) }
        let fanned = table.draw == 3 ? min(3, table.waste.count) : 1
        for (i, card) in table.waste.enumerated() {
            let place = i - table.waste.count + fanned
            all.append(Spot(card: card, point: CGPoint(x: x(1) + Double(max(0, place)) * 0.3 * width, y: top), level: Double(i), isOpen: true, isPlayable: i == table.waste.count - 1, isCovered: place < 0))
        }
        for suit in 0..<4 { for rank in 0..<table.done[suit] {
            all.append(Spot(card: Card(suit: suit, rank: rank), point: CGPoint(x: x(3 + suit), y: top), level: Double(rank), isOpen: true, isPlayable: rank == table.done[suit] - 1, isCovered: rank < table.done[suit] - 1))
        } }
        for i in 0..<7 { for (n, point) in column(i).enumerated() {
            let isOpen = n >= table.columns[i].hidden
            all.append(Spot(card: table.columns[i].cards[n], point: point, level: Double(n), isOpen: isOpen, isPlayable: isOpen))
        } }
        return all.sorted { $0.card.number < $1.card.number }
    }
    func frame(_ point: CGPoint) -> CGRect { CGRect(origin: point, size: CGSize(width: width, height: height)) }
    /// Where a move puts its first card.
    func target(_ move: Move) -> CGPoint {
        switch move {
        case .stock: CGPoint(x: x(1), y: top)
        case .toFoundation: CGPoint(x: x(3 + (table.taken(move)?.first?.suit ?? 0)), y: top)
        case .toColumn(_, let i, _): column(i).last ?? CGPoint(x: x(i), y: second)
        }
    }
}

struct BoardView: View {
    let session: Session
    @AppStorage("tapMoves") private var tapMoves = true
    private var board: BoardState { session.board }

    var body: some View {
        GeometryReader { space in
            let places = Places(session.game.table, in: space.size), table = session.game.table
            ZStack(alignment: .topLeading) {
                slot(places, .stock, places.x(0), places.top) { Image(systemName: "arrow.clockwise").opacity(table.waste.isEmpty && table.stock.isEmpty ? 0.3 : 1) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(table.stock.isEmpty && table.waste.isEmpty ? Text("Out of Cards") : Text("Stock"))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { turn() }
                    .accessibilityIdentifier("stock")
                ForEach(0..<4, id: \.self) { suit in
                    slot(places, .base(suit), places.x(3 + suit), places.top) { Image("suit-\(suit)").resizable().scaledToFit().frame(width: places.width * 0.5).opacity(0.22) }
                        .accessibilityHidden(true)
                }
                ForEach(0..<7, id: \.self) { slot(places, .column($0), places.x($0), places.second) { EmptyView() }.accessibilityHidden(true) }
                ForEach(places.spots, id: \.card) { card($0, places) }
            }
            .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { dragged($0, places) }.onEnded { dropped($0, places) })
            .overlay(alignment: .bottom) {
                if table.ending() != nil, !board.isBusy, !session.isOver {
                    Button("Finish Game") { board.finish(session) }.buttonStyle(.borderedProminent).controlSize(.extraLarge).buttonBorderShape(.capsule).padding(.bottom, 18).accessibilityIdentifier("finish-game")
                }
            }
        }
        .alert(board.verdict == .unknown ? "No way to win was found from here" : "This game can no longer be won", isPresented: Binding { board.verdict != nil } set: { if !$0 { board.verdict = nil } }) {
            Button("Keep Playing", role: .cancel) {}
            Button("Go Back") { board.goBack(session) }.accessibilityIdentifier("go-back")
        } message: { Text("Would you like to go back to the last position that can be won?") }
    }

    private func slot(_ places: Places, _ mark: BoardState.Mark, _ x: Double, _ y: Double, @ViewBuilder content: () -> some View) -> some View {
        let isHinted = board.hinted.contains(mark)
        return RoundedRectangle(cornerRadius: places.width * 0.08)
            .fill(.black.opacity(0.09))
            .strokeBorder(isHinted ? AnyShapeStyle(Color(hex: 0xFFC400)) : AnyShapeStyle(.secondary.opacity(0.5)), lineWidth: isHinted ? places.width * 0.05 : 2)
            .overlay { content().font(.system(size: places.width * 0.4)).foregroundStyle(.secondary) }
            .frame(width: places.width, height: places.height)
            .offset(x: x, y: y)
    }

    private func card(_ spot: Places.Spot, _ places: Places) -> some View {
        let index = board.drag?.isFar == true ? board.drag?.cards.firstIndex(of: spot.card) : nil, offset = index == nil ? .zero : board.drag?.offset ?? .zero
        let isRaised = board.moving.contains(spot.card), mark = BoardState.Mark.card(spot.card)
        return CardView(card: spot.card, isOpen: spot.isOpen, width: places.width, isHinted: board.hinted.contains(mark), hasShadow: !spot.isCovered)
            .modifier(Shake(trigger: board.refused == mark ? board.refusals : 0))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spot.isOpen ? spot.card.name : Text("Stock"))
            .accessibilityValue(board.hinted.contains(mark) ? Text("Hint") : Text(verbatim: ""))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tap(spot.card) }
            .accessibilityIdentifier("card-\(spot.card.number)")
            .accessibilityHidden(!spot.isPlayable && !board.hinted.contains(mark))
            .offset(x: spot.point.x + offset.width, y: spot.point.y + offset.height)
            .zIndex(index.map { 300 + Double($0) } ?? (isRaised ? 100 : 0) + spot.level + 1)
    }

    // MARK: Touch

    private func turn() { if !board.make(.stock, session) { board.refuse(.stock) } }

    /// A tap takes the card to the best place.
    private func tap(_ card: Card) {
        guard tapMoves, !board.isBusy, let origin = session.game.table.origin(of: card) else { return }
        guard let move = session.game.table.moves(from: origin.source, count: origin.cards.count).first else { return board.refuse(.card(card)) }
        board.make(move, session)
    }

    private func dragged(_ touch: DragGesture.Value, _ places: Places) {
        guard !board.isBusy, !session.isOver else { return }
        if board.drag == nil {
            // The uppermost card there, by where it belongs: some may still be travelling.
            guard let spot = places.spots.filter({ $0.isPlayable && places.frame($0.point).contains(touch.startLocation) }).max(by: { $0.level < $1.level }),
                  let origin = session.game.table.origin(of: spot.card) else { return }
            board.drag = BoardState.Drag(source: origin.source, cards: origin.cards)
        }
        board.drag?.offset = touch.translation
        if hypot(touch.translation.width, touch.translation.height) > 9 { board.drag?.isFar = true }
    }

    private func dropped(_ touch: DragGesture.Value, _ places: Places) {
        guard !board.isBusy, !session.isOver else { board.drag = nil; return }
        guard let drag = board.drag else {
            if places.frame(CGPoint(x: places.x(0), y: places.top)).contains(touch.startLocation) { turn() }
            return
        }
        guard drag.isFar else {
            board.drag = nil
            return tap(drag.cards[0])
        }
        guard let start = places.spots.first(where: { $0.card == drag.cards[0] })?.point else { return }
        let point = CGPoint(x: start.x + touch.translation.width, y: start.y + touch.translation.height)
        /// How much of its place the card covers.
        func covered(_ move: Move) -> Double {
            let target = places.target(move)
            return max(0, places.width - abs(point.x - target.x)) * max(0, places.height * 1.3 - abs(point.y - target.y))
        }
        let moves = session.game.table.moves(from: drag.source, count: drag.cards.count)
        // Any foundation will do, and there it goes before the column below.
        let isAbove = point.y < places.top + places.height * 0.7 && point.x > places.x(3) - places.width * 0.6
        let best = (isAbove ? moves.first { if case .toFoundation = $0 { true } else { false } } : nil) ?? moves.filter { covered($0) > 0 }.max { covered($0) < covered($1) }
        withAnimation(.easeOut(duration: 0.2)) {
            board.raise(drag.cards)
            board.drag = nil
            if let best { board.make(best, session) }
        }
    }
}

struct Shake: ViewModifier {
    let trigger: Int
    func body(content: Content) -> some View {
        content.phaseAnimator([0, -6, 6, 0], trigger: trigger) { $0.offset(x: $1) } animation: { _ in .linear(duration: 0.07) }
    }
}
