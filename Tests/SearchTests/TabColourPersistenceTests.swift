import XCTest
@testable import Search

@MainActor
final class TabColourPersistenceTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testSessionRoundTripsEachColourAndUncolouredTabsOnDisk() {
        let space = UUID()
        defer { Session.erase(space: space) }
        let colours: [TabColour?] = TabColour.allCases + [nil]
        let tabs = colours.enumerated().map { index, colour in
            Session.Entry(url: "https://example.test/\(index)", title: "Test", colour: colour)
        }

        Session.write(now: true, space: space, Session.Shape(tabs: tabs, active: 0))
        XCTAssertEqual(Session.read(space: space).tabs.map(\.colour), colours)
    }

    func testPinColoursRoundTripThroughPinsFileFormat() throws {
        let space = UUID()
        let pin = PinDef(id: UUID(), letter: "E", home: "https://example.test/", title: "Example", colour: .blue)
        let data = try XCTUnwrap(Pins.encode(bySpace: [space: [pin]], shared: []))
        XCTAssertEqual(Pins.decode(data)?.bySpace[space]?.first?.colour, .blue)
    }
}
