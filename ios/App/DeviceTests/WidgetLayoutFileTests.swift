import XCTest
import ReelDimCore
@testable import ReelDim

final class WidgetLayoutFileTests: XCTestCase {
    private var url: URL!

    override func setUp() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("widget-\(UUID().uuidString).json")
        WidgetLayoutFile.testURL = url
    }

    override func tearDown() {
        WidgetLayoutFile.testURL = nil
        try? FileManager.default.removeItem(at: url)
    }

    func testSavedLayoutComesBack() {
        var layout = WidgetLayout()
        layout.set(.app("com.example.app"), at: 2)
        layout.set(.empty, at: 7)
        XCTAssertTrue(WidgetLayoutFile.save(layout))
        XCTAssertEqual(WidgetLayoutFile.load(), layout)
    }

    func testMissingOrDamagedFileIsTheDefault() throws {
        XCTAssertEqual(WidgetLayoutFile.load(), WidgetLayout())
        try Data("garbage".utf8).write(to: url)
        XCTAssertEqual(WidgetLayoutFile.load(), WidgetLayout())
        try Data("[\"all\",\"add\"]".utf8).write(to: url)
        XCTAssertEqual(WidgetLayoutFile.load(), WidgetLayout())
    }
}
