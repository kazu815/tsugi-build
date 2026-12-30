import Foundation

/// How a chosen photo lies behind everything: which point of it is in the middle, and how much
/// closer it is than it has to be. Kept in parts of the photo, so it holds for every window.
struct Placement: Codable, Equatable {
    var x = 0.5
    var y = 0.5
    var zoom = 1.0
    static let most = 5.0

    /// Where the whole photo goes so that it fills `room`. Never shows its border.
    func frame(of photo: CGSize, in room: CGSize) -> CGRect {
        guard photo.width > 0, photo.height > 0, room.width > 0, room.height > 0 else { return CGRect(origin: .zero, size: room) }
        let s = max(room.width / photo.width, room.height / photo.height) * min(max(zoom, 1), Self.most)
        let w = photo.width * s, h = photo.height * s
        return CGRect(x: min(0, max(room.width - w, room.width / 2 - x * w)), y: min(0, max(room.height - h, room.height / 2 - y * h)), width: w, height: h)
    }

    /// Moved by fingers that went `by` and spread to `spread` times their distance around `at`.
    func moved(by: CGSize, spread: Double, at: CGPoint, photo: CGSize, in room: CGSize) -> Placement {
        let old = frame(of: photo, in: room)
        guard old.width > 0, old.height > 0 else { return self }
        var new = self
        new.zoom = min(max(min(max(zoom, 1), Self.most) * spread, 1), Self.most)
        // What lay under the fingers stays under them.
        let k = new.zoom / min(max(zoom, 1), Self.most)
        let left = at.x + by.width - (at.x - old.minX) * k, top = at.y + by.height - (at.y - old.minY) * k
        let w = old.width * k, h = old.height * k
        // And it can't be pulled past its border.
        new.x = (room.width / 2 - min(0, max(room.width - w, left))) / w
        new.y = (room.height / 2 - min(0, max(room.height - h, top))) / h
        return new
    }
}
