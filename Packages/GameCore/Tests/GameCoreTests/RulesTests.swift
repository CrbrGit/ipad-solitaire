import Foundation
import Testing
@testable import GameCore

struct Deal: Decodable { let seed: UInt32, columns: [[Int]], stock: [Int] }
struct Way: Decodable { let seed: UInt32, draw: Int, moves: String }

@Test func sameDealsAsTheWebApp() throws {
    for deal in try decoded("deals", as: [Deal].self) {
        let table = Table(seed: deal.seed, draw: 1)
        #expect(table.columns.map { $0.cards.map(\.number) } == deal.columns)
        #expect(table.stock.map(\.number) == deal.stock)
    }
    for day in try decoded("days", as: [[Int]].self) { #expect(Int(Game.dailySeed(day[0])) == day[1]) }
    #expect(Set(deals).count == 3000)
}

@Test func gamesOfTheWebAppAreWonAndTheSolverFindsTheSameWay() throws {
    for way in try decoded("ways", as: [Way].self) {
        let game = try Game(seed: way.seed, draw: way.draw, moves: way.moves)
        #expect(game.isWon)
        #expect(game.moves.map(\.text).joined(separator: " ") == way.moves)
        guard case .way(let found) = Solver.solve(Table(seed: way.seed, draw: way.draw)) else { Issue.record("no way for \(way.seed)"); continue }
        #expect(found == game.moves)
    }
}

@Test func lostGamesAreKnown() {
    #expect(Solver.solve(Table(seed: 25, draw: 3)) == .lost)
    #expect(Solver.solve(Table(seed: 102, draw: 1)) == .lost)
}

@Test func movesAsText() {
    for text in ["s", "wf", "w3", "2f", "251", "13c", "A7"] { #expect(Move(text)?.text == text) }
    for text in ["", "x", "ss", "11", "111", "12", "120", "12d", "Af", "w31", "8f", "w8", "Ab"] { #expect(Move(text) == nil, "\(text)") }
}

@Test func undoAndEnding() throws {
    let way = try decoded("ways", as: [Way].self)[0]
    var game = try Game(seed: way.seed, draw: way.draw, moves: way.moves)
    game.undo()
    #expect(!game.isWon && game.undos == 1)
    let ending = try #require(game.table.ending())
    for move in ending { game.play(move) }
    #expect(game.isWon)
    #expect(Table(seed: 1, draw: 1).ending() == nil)
    #expect(throws: Failure.self) { try Game(seed: 1, draw: 1, moves: "s zz") }
}
