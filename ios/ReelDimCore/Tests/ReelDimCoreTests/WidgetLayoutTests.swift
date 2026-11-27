import Foundation
import Testing
@testable import ReelDimCore

@Suite struct WidgetLayoutRule {
    let apps = ["a", "b", "c", "d", "e", "f", "g", "h"]

    @Test func allAutomaticIsTodaysWidget() {
        #expect(WidgetLayout().items(count: 4, apps: ["a", "b"], quiet: false) == [.all, .app("a"), .app("b"), .add])
        #expect(WidgetLayout().items(count: 4, apps: apps, quiet: true) == [.all, .app("a"), .app("b"), .quiet])
        #expect(WidgetLayout().items(count: 8, apps: ["a"], quiet: true)
            == [.all, .app("a"), .add, .add, .add, .add, .add, .quiet])
        #expect(WidgetLayout().items(count: 8, apps: [], quiet: false) == [.all] + Array(repeating: .add, count: 7))
    }

    @Test func chosenSlotsStayAndAutomaticFillsAround() {
        var layout = WidgetLayout()
        layout.set(.app("c"), at: 0)
        layout.set(.all, at: 3)
        #expect(layout.items(count: 4, apps: apps, quiet: false) == [.app("c"), .app("a"), .app("b"), .all])
    }

    @Test func removedAppBecomesAutomatic() {
        var layout = WidgetLayout()
        layout.set(.app("gone"), at: 1)
        #expect(layout.items(count: 4, apps: ["a"], quiet: false) == [.all, .app("a"), .add, .add])
    }

    @Test func chosenQuietShowsWithoutProAndOnlyOnce() {
        var layout = WidgetLayout()
        layout.set(.quiet, at: 1)
        #expect(layout.items(count: 4, apps: ["a", "b", "c"], quiet: false) == [.all, .quiet, .app("a"), .app("b")])
        #expect(layout.items(count: 4, apps: ["a", "b", "c"], quiet: true) == [.all, .quiet, .app("a"), .app("b")])
    }

    @Test func nothingAutomaticForcesNothing() {
        let layout = WidgetLayout(codes: ["app:a", "app:a", "empty", "add", "all", "quiet", "empty", "empty"])
        #expect(layout.items(count: 4, apps: apps, quiet: true) == [.app("a"), .app("a"), .empty, .add])
    }

    @Test func damagedInputIsTheDefault() throws {
        #expect(WidgetLayout(codes: ["all", "nope"]) == WidgetLayout())
        #expect(WidgetLayout(codes: Array(repeating: "wat", count: 8)) == WidgetLayout())
        #expect(try JSONDecoder().decode(WidgetLayout.self, from: Data("[\"all\"]".utf8)) == WidgetLayout())
    }

    @Test func oneWidgetCanDiffer() {
        var base = WidgetLayout()
        base.set(.app("b"), at: 0)
        let overrides: [WidgetSlot?] = [nil, .empty, nil, nil, nil, nil, nil, nil]
        #expect(base.overlaid(by: overrides).codes == ["app:b", "empty", "auto", "auto", "auto", "auto", "auto", "auto"])
        #expect(base.overlaid(by: [.all]) == base)
    }

    @Test func roundTrip() throws {
        var base = WidgetLayout()
        base.set(.app("b"), at: 0)
        #expect(WidgetLayout(codes: base.codes) == base)
        #expect(try JSONDecoder().decode(WidgetLayout.self, from: JSONEncoder().encode(base)) == base)
        #expect(!base.isDefault && WidgetLayout().isDefault)
    }
}
