import XCTest
@testable import Search

/// The panel bar starts under what the window draws across the far edge:
/// the strip of tabs and the bookmarks bar, in each of their combinations.
@MainActor
final class PanelBarTopTests: XCTestCase {
    func testTabsOnTopWithBookmarksBar() {
        XCTAssertEqual(PanelBar.top(strip: 52, bookmarksBar: true), 52 + BookmarksBar.height)
    }

    func testTabsOnTopWithoutBookmarksBar() {
        XCTAssertEqual(PanelBar.top(strip: 52, bookmarksBar: false), 52)
    }

    func testTabsDownTheSideWithBookmarksBar() {
        XCTAssertEqual(PanelBar.top(strip: 0, bookmarksBar: true), BookmarksBar.height)
    }

    func testTabsDownTheSideWithoutBookmarksBar() {
        XCTAssertEqual(PanelBar.top(strip: 0, bookmarksBar: false), 0)
    }
}
