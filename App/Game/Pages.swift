import GameCore
import SwiftUI

struct PlayPage: View {
    @Environment(Store.self) private var store
    @Environment(Navigator.self) private var navigator
    @AppStorage("drawThree") private var drawsThree = false

    private func state(_ game: Game) -> Text { Text("\(game.progress.percent) · \(String(localized: "\(game.moves.count) moves"))") }

    var body: some View {
        let day = Day.number(), saved = store.games["daily"], daily = saved?.day == day ? saved : nil, isWon = store.results.contains { $0.day == day && $0.won }
        return ScrollView {
            VStack(spacing: 20) {
                DailyCard(title: "Deal of the Day", state: isWon ? Text("Won") : daily.map(state) ?? Text("Play"), isDone: isWon) {
                    if let daily { navigator.open(daily) } else { navigator.begin(try? Game(day: day, seed: Game.dailySeed(day), draw: drawsThree ? 3 : 1)) }
                } picture: {
                    HStack(spacing: -34) { ForEach(Array([25, 11, 36].enumerated()), id: \.offset) { CardView(card: Card($1), width: 84).rotationEffect(.degrees(Double($0 - 1) * 9)) } }
                }
                if let game = store.games["free"] {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Game").font(.title2.bold())
                            state(game).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Continue") { navigator.open(game) }.buttonStyle(.borderedProminent).accessibilityIdentifier("continue")
                    }
                    .panel()
                }
                VStack(alignment: .leading, spacing: 16) {
                    Text("New Game").font(.title2.bold())
                    HStack(spacing: 18) {
                        Picker("Cards", selection: $drawsThree) {
                            Text("Turn one card").tag(false)
                            Text("Turn three cards").tag(true)
                        }
                        .pickerStyle(.segmented)
                        Button("New Game") { navigator.begin(GameOptions.fresh(draw: drawsThree ? 3 : 1)) }.buttonStyle(.borderedProminent).accessibilityIdentifier("start")
                    }
                    Text("Every deal can be won.").font(.subheadline).foregroundStyle(.secondary)
                }
                .panel()
            }
            .controlSize(.large).buttonBorderShape(.capsule)
            .padding(20)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Solitaire")
    }
}

struct ResultsPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        let results = store.results, won = results.filter(\.won), best = won.map(\.seconds).min()
        return ResultsLayout(
            figures: [Figure(value: results.count.formatted(), label: "Games played"), Figure(value: "\(won.count.formatted()) (\((Double(won.count) / Double(max(1, results.count))).percent))", label: "Games won")]
                + (best.map { [Figure(value: TimeText.clock($0), label: "Best time")] } ?? []) + [Figure(value: TimeText.spent(results.reduce(0) { $0 + $1.seconds }), label: "Time spent")],
            milestones: [Milestone(title: "First game won", isReached: !won.isEmpty), Milestone(title: "10 games won", isReached: won.count >= 10), Milestone(title: "100 games won", isReached: won.count >= 100),
                         Milestone(title: "Turn-three game won", isReached: won.contains { $0.draw == 3 }), Milestone(title: "Won without undoing", isReached: won.contains { $0.undos == 0 }), Milestone(title: "Deal of the day won", isReached: won.contains { $0.day != nil })],
            head: ["Result", "Cards", "Moves", "Time"],
            rows: results.map { .init(id: $0.id, date: $0.finishedAt, cells: [$0.won ? Text("Won").bold().foregroundStyle(.green) : Text("Given up"), Text($0.draw, format: .number), Text($0.moves, format: .number), Text(verbatim: TimeText.clock($0.seconds))]) })
    }
}
