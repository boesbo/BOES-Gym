import XCTest

final class BOESGymUITests: XCTestCase {
    @MainActor
    func testTimerCanStopAndExpiresAfterLeavingTheApp() throws {
        continueAfterFailure = false
        let app = isolatedApp()
        app.launch()

        let preset = app.buttons["timer-preset-0"]
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        let split = app.buttons["split-timer"]
        if !app.buttons["Crea scheda"].exists { split.tap() }
        split.tap()
        let readout = app.staticTexts["timer-readout"]
        XCTAssertFalse(app.buttons["Crea scheda"].exists)
        XCTAssertEqual(readout.frame.midX, app.frame.midX, accuracy: 3)
        XCTAssertEqual(readout.frame.midY, app.frame.midY, accuracy: 40)
        attachScreenshot("Timer centrato su iPhone 15 Pro")
        split.tap()
        let seconds = app.textFields["preset-seconds-0"]
        app.buttons["Modifica preset"].tap()
        XCTAssertTrue(seconds.waitForExistence(timeout: 5))
        replaceText(in: seconds, with: "12")
        XCTAssertEqual(seconds.value as? String, "12")
        app.buttons["Salva"].tap()

        XCTAssertTrue(app.navigationBars["Modifica preset"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(preset.label.contains("12 secondi"))
        preset.tap()
        XCTAssertTrue(preset.label.contains("Ferma"))
        preset.tap()
        XCTAssertTrue(preset.label.contains("Avvia"))
        XCTAssertEqual(app.staticTexts["timer-status"].label, "Fermato")

        let started = Date.now
        preset.tap()
        XCUIDevice.shared.press(.home)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(home.wait(for: .runningForeground, timeout: 5))
        RunLoop.current.run(until: started.addingTimeInterval(6))
        attachScreenshot("Dynamic Island con app in background")
        RunLoop.current.run(until: started.addingTimeInterval(14))
        attachScreenshot("Dynamic Island a timer scaduto")
        app.activate()
        let stopAlert = app.buttons["acknowledge-timer"]
        XCTAssertTrue(stopAlert.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["timer-readout"].label, "00:00")
        XCTAssertEqual(app.staticTexts["timer-status"].label, "Tempo scaduto")
        stopAlert.tap()
        XCTAssertFalse(stopAlert.exists)

        app.terminate()
        app.launch()
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        XCTAssertTrue(preset.label.contains("12 secondi"))
    }

    @MainActor
    func testMarkdownQuickEditChangesOnlyMatchingConfigurations() throws {
        continueAfterFailure = false
        let app = isolatedApp()
        app.launch()
        app.tabBars.buttons["Schede"].tap()
        app.buttons["new-workout"].tap()

        let source = app.textViews["markdown-source"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(source.frame.height, 520)
        source.tap()
        source.typeText("""
        # Test scheda

        | Esercizio | Serie | Ripetizioni | Peso (kg) |
        | --- | ---: | ---: | ---: |
        | Rematore | 4 | 8 | 22.5 |
        | Rematore | 3 | 8 | 22.5 |

        - **Rematore** : 4 x 8 @ 22.5 kg
        """)
        app.buttons["Anteprima"].tap()
        let first = app.buttons["exercise-row-4"]
        let different = app.buttons["exercise-row-5"]
        let duplicate = app.buttons["exercise-row-7"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        first.tap()

        let kg = app.textFields["exercise-weight"]
        XCTAssertTrue(kg.waitForExistence(timeout: 5))
        XCTAssertEqual(kg.value as? String, "22,5")
        app.buttons["Aumenta il peso di 1 kg"].tap()
        XCTAssertEqual(kg.value as? String, "23,5")
        app.buttons["Diminuisci il peso di 1 kg"].tap()
        XCTAssertEqual(kg.value as? String, "22,5")
        app.buttons["Aumenta il peso di 1 kg"].tap()
        let duplicates = app.buttons["update-duplicates"]
        duplicates.tap()
        XCTAssertEqual(duplicates.value as? String, "Sì")
        let recovery = app.textFields["exercise-recovery"]
        recovery.tap()
        recovery.typeText("90")
        XCTAssertEqual(recovery.value as? String, "90")
        attachScreenshot("Modifica rapida di un esercizio")
        app.buttons["Salva"].tap()
        XCTAssertTrue(app.navigationBars["Modifica esercizio"].waitForNonExistence(timeout: 5))

        let updatedValue = "4 serie, 8 ripetizioni, 23,5 kg, recupero 90 secondi"
        XCTAssertEqual(first.value as? String, updatedValue)
        XCTAssertEqual(different.value as? String, "3 serie, 8 ripetizioni, 22,5 kg")
        XCTAssertEqual(duplicate.value as? String, updatedValue)
        app.buttons["Salva scheda"].tap()
        XCTAssertTrue(app.buttons["edit-workout"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        app.tabBars.buttons["Schede"].tap()
        app.staticTexts["Test scheda"].firstMatch.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertEqual(first.value as? String, updatedValue)
        XCTAssertEqual(different.value as? String, "3 serie, 8 ripetizioni, 22,5 kg")
        XCTAssertEqual(duplicate.value as? String, updatedValue)
    }

    @MainActor
    func testWorkoutPreviewSplitLayoutAndRecoverySteps() throws {
        continueAfterFailure = false
        let app = isolatedApp()
        app.launch()
        app.tabBars.buttons["Schede"].tap()
        let add = app.buttons["new-workout"]
        let title = app.navigationBars["Schede"].staticTexts["Schede"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertTrue(title.exists)
        XCTAssertEqual(title.frame.midY, add.frame.midY, accuracy: 6)
        attachScreenshot("Schede e aggiungi sulla stessa riga")
        add.tap()

        let source = app.textViews["markdown-source"]
        XCTAssertTrue(source.waitForExistence(timeout: 5))
        source.tap()
        source.typeText("""
        # Allenamento

        **Obiettivo** Forza
        **Sedute** 60 minuti

        ## Giorno 1

        - Alzate laterali unilaterali al cavo basso : 2 x 12 @ 7,5 kg
          - 12-20 ripetizioni per lato - recupero 60 s dopo entrambi i lati

        ## Giorno 2

        - Rematore : 3 x 8 @ 50 kg
          - 8-12 ripetizioni - recupero 90-120 s
        """)
        app.buttons["Anteprima"].tap()
        let lateralRaise = app.buttons["exercise-row-7"]
        XCTAssertTrue(lateralRaise.waitForExistence(timeout: 5))
        XCTAssertTrue((lateralRaise.value as? String)?.contains("12–20 ripetizioni per lato, 7,5 kg, recupero 60 secondi") ?? false)
        XCTAssertFalse(app.staticTexts["12-20 ripetizioni per lato - recupero 60 s dopo entrambi i lati"].exists)
        let recovery = app.textFields["exercise-recovery"]
        let increase = app.buttons["Aumenta recupero (s) di 5 secondi"]
        let decrease = app.buttons["Diminuisci recupero (s) di 5 secondi"]
        lateralRaise.tap()
        XCTAssertEqual(recovery.value as? String, "60")
        increase.tap()
        XCTAssertEqual(recovery.value as? String, "65")
        decrease.tap()
        XCTAssertEqual(recovery.value as? String, "60")
        app.buttons["Salva"].tap()
        XCTAssertTrue(app.navigationBars["Modifica esercizio"].waitForNonExistence(timeout: 5))

        app.buttons["workout-sections"].tap()
        app.buttons["Giorno 2"].tap()

        let row = app.buttons["exercise-row-12"]
        row.tap()
        XCTAssertEqual(app.textFields["exercise-reps"].value as? String, "8–12")
        XCTAssertEqual(recovery.value as? String, "90")
        decrease.tap()
        XCTAssertEqual(recovery.value as? String, "85")
        increase.tap()
        increase.tap()
        XCTAssertEqual(recovery.value as? String, "95")
        app.buttons["Salva"].tap()
        XCTAssertTrue(app.navigationBars["Modifica esercizio"].waitForNonExistence(timeout: 5))
        XCTAssertTrue((row.value as? String)?.contains("recupero 95 secondi") ?? false)
        app.buttons["Markdown"].tap()
        XCTAssertTrue((source.value as? String)?.contains("ripetizioni - recupero 95 s") ?? false)
        app.buttons["Salva scheda"].tap()
        XCTAssertTrue(app.buttons["edit-workout"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Timer"].tap()
        let scroll = app.scrollViews["workout-preview-content"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(scroll.frame.height, app.frame.height * 0.43)
        let jump = app.buttons["workout-sections"]
        let open = app.buttons["Apri la scheda in corso"]
        XCTAssertEqual(jump.frame.midY, open.frame.midY, accuracy: 3)
        let preset = app.buttons["timer-preset-0"]
        preset.tap()
        XCTAssertTrue(preset.label.contains("Ferma"))
        preset.tap()
        XCTAssertTrue(preset.label.contains("Avvia"))
        jump.tap()
        app.buttons["Giorno 2"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        attachScreenshot("Vista divisa con più spazio per la scheda")
    }

    @MainActor
    private func isolatedApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["BOES_GYM_TEST_NAMESPACE"] = UUID().uuidString
        return app
    }

    @MainActor
    private func replaceText(in field: XCUIElement, with value: String) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        let currentValue = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: currentValue.count) + value)
    }

    @MainActor
    private func attachScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
