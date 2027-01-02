import XCTest

/// Two fingers along lines of their own. XCTest's own pinch goes where it likes, and hardly moves sideways in a low row.
enum Fingers {
    static func drag(_ ways: [(CGPoint, CGPoint)], for seconds: Double = 0.4) {
        guard let path = NSClassFromString("XCPointerEventPath") as? NSObject.Type, let record = NSClassFromString("XCSynthesizedEventRecord") as? NSObject.Type else { return XCTFail("no fingers here") }
        typealias First = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Unmanaged<AnyObject>
        typealias Move = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Void
        typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
        typealias Named = @convention(c) (AnyObject, Selector, NSString, Int) -> Unmanaged<AnyObject>
        typealias Play = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> Bool
        func call<T>(_ type: NSObject.Type, _ name: String, _ as: T.Type) -> (Selector, T)? {
            let s = NSSelectorFromString(name)
            guard let m = class_getInstanceMethod(type, s) else { XCTFail("no " + name); return nil }
            return (s, unsafeBitCast(method_getImplementation(m), to: T.self))
        }
        func fresh(_ type: NSObject.Type) -> AnyObject { (type as AnyObject).perform(NSSelectorFromString("alloc")).takeUnretainedValue() }
        guard let first = call(path, "initForTouchAtPoint:offset:", First.self), let move = call(path, "moveToPoint:atOffset:", Move.self), let lift = call(path, "liftUpAtOffset:", Lift.self),
              let named = call(record, "initWithName:interfaceOrientation:", Named.self), let play = call(record, "synthesizeWithError:", Play.self) else { return }
        let all = named.1(fresh(record), named.0, "fingers", UIInterfaceOrientation.portrait.rawValue).takeUnretainedValue()
        for (a, b) in ways {
            let p = first.1(fresh(path), first.0, a, 0).takeUnretainedValue()
            for i in 1...24 { let k = Double(i) / 24; move.1(p, move.0, CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k), 0.05 + seconds * k) }
            lift.1(p, lift.0, seconds + 0.08)
            _ = all.perform(NSSelectorFromString("addPointerEventPath:"), with: p)
        }
        var wrong: NSError?
        XCTAssert(play.1(all, play.0, &wrong), wrong?.localizedDescription ?? "")
    }
    /// The row below, torn in the middle.
    static func tear(_ app: XCUIApplication, _ row: CGRect) {
        let w = app.windows.firstMatch.frame.width, y = row.midY
        drag([(CGPoint(x: w / 2 - 25, y: y), CGPoint(x: w * 0.08, y: y)), (CGPoint(x: w / 2 + 25, y: y), CGPoint(x: w * 0.92, y: y))])
    }
}
