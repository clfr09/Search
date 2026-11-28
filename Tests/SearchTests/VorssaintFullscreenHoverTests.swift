import AppKit
import XCTest
@testable import Search

final class VorssaintFullscreenHoverTests: XCTestCase {
    let primary = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let external = CGRect(x: -1920, y: -120, width: 1920, height: 1080)

    func testTracksIslandOnItsOwnFullscreenDisplay() {
        let compact = CGRect(x: 610, y: 0, width: 292, height: 33)
        let expanded = CGRect(x: -1280, y: -120, width: 640, height: 320)
        func region(_ frame: CGRect, displays: [CGRect], pid: pid_t = 17, layer: Int = 26) -> CGRect? {
            VorssaintFullscreenHover.hoverRegion(frame: frame, layer: layer, owner: pid,
                                                 owners: [17, 42], displays: displays)
        }
        let hover = region(compact, displays: [primary])
        XCTAssertEqual(hover?.minY, compact.minY)
        XCTAssertTrue(hover?.contains(CGPoint(x: 720, y: 0)) == true)
        XCTAssertTrue(hover?.contains(CGPoint(x: 720, y: 45)) == true)
        XCTAssertFalse(hover?.contains(CGPoint(x: 605, y: 0)) == true)
        XCTAssertEqual(region(expanded, displays: [primary, external], pid: 42), expanded)
        XCTAssertNil(region(expanded, displays: [primary]))
        XCTAssertNil(region(compact, displays: [primary], pid: 99))
        XCTAssertNil(region(compact, displays: [primary], layer: 0))
        XCTAssertNil(region(compact.offsetBy(dx: 0, dy: 10), displays: [primary]))
    }

    func testLeavingRestoresExactlyWhatWasInEffectOnce() {
        typealias Options = NSApplication.PresentationOptions
        var presentation = VorssaintFullscreenHover.Presentation()
        let original: Options = [.fullScreen, .autoHideDock, .autoHideMenuBar, .autoHideToolbar]
        let forced: Options = [.fullScreen, .hideDock, .hideMenuBar]
        XCTAssertNil(presentation.change(inside: false, current: original))
        XCTAssertEqual(presentation.change(inside: true, current: original), forced)
        XCTAssertNil(presentation.change(inside: true, current: forced))
        XCTAssertEqual(presentation.change(inside: false, current: forced), original)
        XCTAssertNil(presentation.change(inside: false, current: original))
        _ = presentation.change(inside: true, current: original)
        XCTAssertNil(presentation.change(inside: false, current: []),
                     "AppKit already restored the new Space's own presentation")
    }
}
