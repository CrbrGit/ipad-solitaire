import GameCore
import SwiftUI

/// What the shared screens have to know about this game.
enum GameOptions {
    static let defaults: [String: Setting] = ["table": .text("felt"), "drawThree": .flag(false), "tapMoves": .flag(true)]
    static let toggles = [Option(id: "tapMoves", title: "Tap to Move", detail: "A tap moves a card to the best place. Dragging always works.")]
    static let hasUndo = true
    static let goOn: LocalizedStringResource = "Continue"

    static func fresh(draw: Int) -> Game? { deals.randomElement().flatMap { try? Game(seed: $0, draw: draw) } }
    static func again(_ game: Game) -> Game? { fresh(draw: game.draw) }
    static func restart(_ game: Game) -> Game? { try? Game(day: game.day, seed: game.seed, draw: game.draw) }
}

extension Session {
    var status: [Pill] { [Pill(id: "moves", text: "\(game.moves.count) moves"), Pill(id: "progress", text: "\(game.progress.percent)")] }
}

/// SwiftUI has a type of this name too.
typealias Table = GameCore.Table
