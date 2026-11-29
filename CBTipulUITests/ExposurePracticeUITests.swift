import XCTest
final class ExposurePracticeUITests: XCTestCase {
 @MainActor func testReadingEditingAndIndependentAfter() {
  let app=XCUIApplication();app.launchArguments=["-UITesting","-ExposurePracticeReview"];app.launch()
  let row=app.buttons.containing(.staticText,identifier:"לשאול שאלה קצרה בקבוצה — דוגמה").firstMatch
  XCTAssertTrue(row.waitForExistence(timeout:20));row.tap()
  XCTAssertTrue(app.buttons["עריכה"].waitForExistence(timeout:5))
  let feeling = app.staticTexts.matching(NSPredicate(format:"label CONTAINS %@", "חשש")).firstMatch
  for _ in 0..<3 { if feeling.exists { break }; app.swipeUp() }
  XCTAssertTrue(feeling.label.contains("0"))
  let reading=XCTAttachment(screenshot:app.screenshot());reading.name="exposure-ios-reading";reading.lifetime = .keepAlways;add(reading)
  app.buttons["עריכה"].tap()
  XCTAssertTrue(app.buttons["ביטול עריכה"].exists)
  let editing=XCTAttachment(screenshot:app.screenshot());editing.name="exposure-ios-editing";editing.lifetime = .keepAlways;add(editing)
  app.buttons["ביטול עריכה"].tap()
  for _ in 0..<5 { if app.buttons["אחרי"].isHittable { break }; app.swipeDown() }
  app.buttons["אחרי"].tap()
  XCTAssertTrue(app.buttons["ביטול עריכה"].exists)
  for _ in 0..<5 { if app.buttons["שמירת אחרי"].isHittable { break };app.swipeUp() }
  app.buttons["שמירת אחרי"].tap()
  XCTAssertTrue(app.buttons["עריכה"].waitForExistence(timeout:3))
 }
}
