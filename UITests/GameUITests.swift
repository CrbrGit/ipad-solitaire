import XCTest

final class GameUITests: Driver {
    private func point(_ app: XCUIApplication, _ id: String, _ y: Double = 0.1) -> XCUICoordinate {
        let wanted = element(app, id)
        XCTAssert(wanted.waitForExistence(timeout: 10), "missing: \(id)")
        return wanted.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y))
    }
    private func drag(_ app: XCUIApplication, _ card: Int, to target: XCUICoordinate) { point(app, "card-\(card)").press(forDuration: 0.05, thenDragTo: target) }

    func testStockUndoAndRestart() throws {
        let app = try launch()
        sleep(1)
        keep("play")
        tap(app, "start")
        point(app, "stock", 0.5).tap()
        sleep(1)
        keep("game")
        wait("the first card") { self.pill(app, "moves") == "1 move" }
        point(app, "stock", 0.5).tap()
        wait("the second card") { self.pill(app, "moves") == "2 moves" }
        tap(app, "undo")
        wait("one card back") { self.pill(app, "moves") == "1 move" }
        app.terminate()
        app.launchArguments.append("-keeps-data")
        app.launch()
        tap(app, "continue")
        wait("the same game") { self.pill(app, "moves") == "1 move" }
        tap(app, "options")
        sleep(1)
        keep("menu")
        tap(app, "restart")
        tap(app, "give-up")
        wait("from the start") { self.pill(app, "moves") == "0 moves" }
    }

    /// The fixture has the ten of hearts ready for the foundations, or for the jack of clubs, then the hints lead on.
    func testDraggingTappingAndHints() throws {
        let app = try launch("late")
        tap(app, "continue")
        sleep(1)
        keep("late")
        wait("132 moves") { self.pill(app, "moves") == "132 moves" }
        drag(app, 22, to: point(app, "card-49", 0.3))
        wait("onto the jack") { self.pill(app, "moves") == "133 moves" }
        tap(app, "undo")
        // Any foundation takes it.
        drag(app, 22, to: point(app, "card-7", 0.2))
        wait("onto the foundations") { self.pill(app, "moves") == "133 moves" && self.pill(app, "progress").hasPrefix("65") }
        // The nine of diamonds fits nowhere.
        point(app, "card-34").tap()
        drag(app, 34, to: point(app, "card-35", 0.3))
        XCTAssertEqual(pill(app, "moves"), "133 moves")
        tap(app, "hint")
        XCTAssert(app.descendants(matching: .any).matching(NSPredicate(format: "value == 'Hint'")).firstMatch.waitForExistence(timeout: 10), "the hint is shown")
        keep("hint")
    }

    func testTheEnding() throws {
        let app = try launch("ending", ["-showTimer", "YES"])
        tap(app, "continue")
        tap(app, "finish-game")
        XCTAssert(element(app, "finish-message").waitForExistence(timeout: 20))
        keep("won")
        keepShow("won-show")
        tap(app, "done")
        wait("the game is over") { !self.element(app, "continue").exists && self.element(app, "start").exists }
        pages(app, "Results", "Settings", shot: "en")
    }

    func testFrenchUpright() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = try launch(language: "fr")
        tap(app.buttons["Tirer trois cartes"])
        tap(app, "daily")
        point(app, "stock", 0.5).tap()
        sleep(1)
        keep("daily-fr-upright")
        wait("one move") { self.pill(app, "moves") == "1 coup" }
        tap(app, "back")
        sleep(1)
        keep("play-fr-upright")
    }
}
