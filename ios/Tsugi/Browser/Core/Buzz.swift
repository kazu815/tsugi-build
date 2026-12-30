import UIKit

/// A little knock in the hand. Only an iPhone has what it takes; an iPad would ask a service of the
/// system each time, wait for its answer, and nothing would come of it.
@MainActor
enum Buzz {
    private static let can = UIDevice.current.userInterfaceIdiom == .phone
    static func tick() { if can { UISelectionFeedbackGenerator().selectionChanged() } }
    static func hit(_ style: UIImpactFeedbackGenerator.FeedbackStyle) { if can { UIImpactFeedbackGenerator(style: style).impactOccurred() } }
}
