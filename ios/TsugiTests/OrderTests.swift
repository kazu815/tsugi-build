import XCTest

/// Where tabs stand and how much of the width their column takes, without the app.
final class OrderTests: XCTestCase {
    func testPinnedTabsStayInFront() {
        XCTAssertEqual(Order.new(after: 0, pins: [true, true, false]), 2, "opened from a pinned one it stands after all pinned ones")
        XCTAssertEqual(Order.new(after: 2, pins: [true, true, false, false]), 3)
        XCTAssertEqual(Order.new(after: nil, pins: [true, false]), 2)
        XCTAssertEqual(Order.new(after: nil, pins: []), 0)
        XCTAssertEqual(Order.first([true, true]), 2)
        XCTAssertFalse(Order.may(2, 0, pins: [true, true, false]))
        XCTAssertTrue(Order.may(1, 0, pins: [true, true, false]))
        XCTAssertFalse(Order.may(0, 5, pins: [true]))
        XCTAssertEqual(Order.sorted([1, 2, 3, 4]) { $0 % 2 == 0 }, [2, 4, 1, 3])
    }

    /// Pages never become narrower than they'd be beside the shut column, or they keep enough room.
    func testTheColumnLeavesThePagesTheirRoom() {
        for whole in stride(from: 320.0, through: 1400, by: 7) {
            XCTAssertEqual(Side(on: false, open: true, in: whole).width, 0)
            let shut = Side(on: true, open: false, in: whole), open = Side(on: true, open: true, in: whole)
            XCTAssertFalse(shut.over)
            XCTAssertEqual(open.width > 0, whole >= Side.least)
            XCTAssertTrue(open.taken <= Side.slim || whole - open.taken >= Side.room)
            XCTAssertLessThanOrEqual(open.taken, open.width)
        }
        XCTAssertFalse(Side(on: true, open: true, in: 1180).over, "an iPad on its side has room for both")
        XCTAssertTrue(Side(on: true, open: true, in: 820).over, "upright the column lies over the page")
    }
}
