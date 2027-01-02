import SwiftUI
import UIKit

/// A round field to look for something in a list, with the looks of the keys above it.
struct Seek: View {
    var hint: String
    @Binding var words: String
    var typing: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.quiet)
            TextField("", text: $words, prompt: Text(hint).foregroundStyle(Theme.quiet)).font(.system(size: 16)).foregroundStyle(Theme.text).tint(Theme.gold)
                .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search).focused(typing).onSubmit { typing.wrappedValue = false }
                .accessibilityIdentifier("seek")
            if !words.isEmpty {
                Button("消す", systemImage: "xmark.circle.fill") { words = "" }.labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 16)).foregroundStyle(Theme.quiet)
                    .frame(width: 40, height: 44).contentShape(.rect).accessibilityIdentifier("seekclear")
            }
        }
        .padding(.leading, 16).padding(.trailing, words.isEmpty ? 16 : 4).frame(height: 44)
        .contentShape(.capsule).onTapGesture { typing.wrappedValue = true }
        .modifier(Dress())
    }
    private struct Dress: ViewModifier {
        func body(content: Content) -> some View {
            if Theme.skin == .plain { content.background { Capsule().fill(Theme.stone) } } else { content.glassEffect(.regular, in: .capsule) }
        }
    }
}

/// While the keyboard is up, a tap beside the field only puts it away: what lies there isn't opened.
@MainActor
final class Hush {
    static let shared = Hush()
    private var at = Date.distantPast
    private init() {}
    private var up: Bool { UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.contains { Self.first($0) != nil } }
    private static func first(_ v: UIView) -> UIView? { if v.isFirstResponder, v is UITextInput { return v }; for s in v.subviews { if let f = first(s) { return f } }; return nil }
    func away() {
        guard up else { return }
        at = .now
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
    /// For a key in such a list: whether this tap was the one that put the keyboard away.
    func took() -> Bool { if up { away(); return true }; return at > .now - 0.35 }
}
extension View {
    /// Every place in it that is no key puts the keyboard away, and so does moving the list.
    func hushing() -> some View {
        scrollDismissesKeyboard(.immediately).simultaneousGesture(TapGesture().onEnded { Hush.shared.away() })
    }
    /// The same for a page that has its fields among its keys: only what is empty.
    func hushed() -> some View { background { Color.clear.contentShape(.rect).onTapGesture { Hush.shared.away() } } }
}
