import GameCore
import SwiftUI

extension Card {
    /// As printed in the corner.
    var letter: LocalizedStringResource {
        switch rank {
        case 0: "A"
        case 10: "J"
        case 11: "Q"
        case 12: "K"
        default: "\(String(rank + 1))"
        }
    }
    private var rankName: String {
        switch rank {
        case 0: String(localized: "Ace")
        case 10: String(localized: "Jack")
        case 11: String(localized: "Queen")
        case 12: String(localized: "King")
        default: String(rank + 1)
        }
    }
    static func suitName(_ suit: Int) -> String {
        switch suit {
        case 0: String(localized: "spades")
        case 1: String(localized: "hearts")
        case 2: String(localized: "diamonds")
        default: String(localized: "clubs")
        }
    }
    var name: Text { Text("\(rankName) of \(Self.suitName(suit))") }
}

struct CardView: View {
    let card: Card
    var isOpen = true
    let width: Double
    var isHinted = false
    var hasShadow = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.08)
        ZStack(alignment: .top) {
            if isOpen {
                shape.fill(.white)
                HStack(spacing: 0) {
                    Text(card.letter).font(.system(size: width * 0.42, weight: .heavy, design: .rounded)).tracking(-width * 0.015).foregroundStyle(card.isRed ? Color(hex: 0xCF1F2E) : Color(hex: 0x1B1F27)).fixedSize()
                    Spacer(minLength: 0)
                    Image("suit-\(card.suit)").resizable().scaledToFit().frame(width: width * 0.27)
                }
                .padding(.horizontal, width * 0.06).frame(height: width * 0.42)
                if card.rank > 9 {
                    Image("\(["j", "q", "k"][card.rank - 10])-\(card.isRed ? 1 : 0)").resizable().scaledToFit().frame(width: width * 0.9).frame(maxHeight: .infinity, alignment: .bottom)
                } else {
                    Image("suit-\(card.suit)").resizable().scaledToFit().frame(width: width * 0.54).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, width * 0.14)
                }
            } else { Image("back").resizable() }
        }
        .frame(width: width, height: width * 1.4)
        .clipShape(shape)
        .overlay { shape.strokeBorder(isHinted ? Color(hex: 0xFFC400) : .black.opacity(0.28), lineWidth: isHinted ? width * 0.05 : 1) }
        .shadow(color: isHinted ? Color(hex: 0xFFC400) : .black.opacity(hasShadow ? 0.25 : 0), radius: isHinted ? 12 : 2, y: isHinted ? 0 : 1)
    }
}
