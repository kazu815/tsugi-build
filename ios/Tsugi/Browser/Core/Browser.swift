import SwiftUI
import WebKit

/// Something was stopped. Says so for a few seconds, with a button to go there anyway.
struct Notice: Identifiable, Equatable {
    enum Kind { case ad, move, app, word }
    let id = UUID()
    var kind: Kind
    var place = ""
    var url: URL?
    var tab: UUID?
    var words = ""
    /// For a moment what was done can be taken back.
    var undo: (@MainActor () -> Void)?
    static func == (a: Notice, b: Notice) -> Bool { a.id == b.id }
}

/// A page's own box: alert, confirm or prompt.
struct Question: Identifiable {
    enum Kind { case tell, confirm, text(String) }
    let id = UUID()
    var host: String
    var text: String
    var kind: Kind
}

@MainActor @Observable
final class Browser {
    static let shared = Browser()

    private(set) var tabs: [Tab] = []
    /// The page that the bar and the menu are about.
    private(set) var current: UUID?
    var tab: Tab? { tabs.first { $0.id == current } }
    /// The pages that share the screen; `current` is one of them.
    private(set) var panes: Panes?
    /// Split screens that were put away as they stood.
    private(set) var kept: [Panes] = []
    /// The pages that share a screen with this one, now or as soon as it is looked at.
    func band(_ t: UUID) -> Panes? { if let p = panes, p.split, p.has(t) { p } else { kept.first { $0.has(t) } } }
    var seen: [Tab] { (panes?.all ?? [current].compactMap { $0 }).compactMap { id in tabs.first { $0.id == id } } }
    /// Those whose pages stand right below the bar.
    var upper: [Tab] { (panes?.columns.compactMap(\.tabs.first) ?? [current].compactMap { $0 }).compactMap { id in tabs.first { $0.id == id } } }
    /// Whether the pages on top are bright, where their colour lies behind the bar. The one in use
    /// decides; nil where the look's own colours hold.
    var above: ColorScheme? {
        guard bare || Wish.on(Wish.roof, true), !overview else { return nil }
        // One plain row lies over both. On an iPhone it is below, and the clock on the page.
        if Panes.plain, !Phone.on, !bare, panes?.split == true { return nil }
        let up = upper.filter { !$0.empty }
        return (up.first { $0.id == current } ?? up.first)?.roof.map { $0.bright ? .light : .dark }
    }
    /// One of them is bright and the other dark: what lies across both needs a ground.
    var parted: Bool { Set(upper.compactMap { $0.empty ? nil : $0.roof?.bright }).count > 1 }
    /// The folders.
    private(set) var shelf = Shelf()
    /// The folder that is asked a name for.
    var naming: UUID?
    /// The tab or folder that would take in what the finger carries.
    private(set) var nest: UUID?
    @ObservationIgnored private var over: (id: UUID, from: Double, done: Bool, wait: Task<Void, Never>)?
    /// What a finger carries over the screen, and where it would land.
    private(set) var carried: Carried?
    var landing: Panes.Landing?
    /// The tabs of the kind on screen.
    var secret = false
    var shown: [Tab] { tabs.filter { $0.secret == secret } }

    var overview = false
    var typing = false
    var bare: Bool {
        get { Look.shared.skin == .plain ? away && !start : put }
        set { if Look.shared.skin == .plain { hide(newValue) } else { put = newValue } }
    }
    private var put = false { didSet { if !Self.posing { UserDefaults.standard.set(put, forKey: Wish.bare) } } }

    // MARK: The plain look

    /// Its rows are put away. The first page always has them.
    private(set) var away = UserDefaults.standard.bool(forKey: Wish.away)
    var start: Bool { panes?.split != true && tab?.empty != false }
    /// For a moment after that: the page doesn't move with them.
    @ObservationIgnored private var turned = Date.distantPast
    var turning: Bool { turned > .now - 0.7 }
    private func hide(_ on: Bool) {
        guard on != away else { return }
        turned = .now
        away = on
        if !Self.posing { UserDefaults.standard.set(on, forKey: Wish.away) }
    }
    /// All tabs in one row, whatever folder they are in; those that share a screen together.
    var line: [[Tab]] {
        var done: Set<UUID> = [], out: [[Tab]] = []
        for t in tabs where !done.contains(t.id) {
            let mine = those(band(t.id)?.all ?? [t.id])
            done.formUnion(mine.map(\.id))
            out.append(mine)
        }
        return out
    }
    /// The page in use gets the whole screen; the others are tabs of their own again.
    func unsplit() {
        guard let p = panes, p.split, let t = tab else { return }
        for o in seen where o !== t { Task { await o.snap() } }
        withAnimation(.spring(duration: 0.35, bounce: 0.1)) { panes = Panes(t.id); kept.drop(p.all) }
        keepSoon()
    }
    /// An empty tab, the one that is there already if there is one.
    func fresh(secret: Bool) {
        if let t = tabs.first(where: { $0.empty && $0.secret == secret && !$0.pinned && band($0.id) == nil }) { show(t) } else { open(nil, secret: secret) }
    }
    /// Another place in the row; off the screen it shared with others, if it did.
    func set(_ id: UUID, before other: UUID?) {
        guard let t = tabs.first(where: { $0.id == id }), other != id else { return }
        if band(id) != nil { if panes?.has(id) == true { leave(t) } else { kept.drop([id]) } }
        guard let a = tabs.firstIndex(where: { $0 === t }) else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0.15)) {
            tabs.remove(at: a)
            let pins = tabs.filter(\.pinned).count, b = other.flatMap { o in tabs.firstIndex { $0.id == o } } ?? tabs.count
            tabs.insert(t, at: t.pinned ? min(b, pins) : max(b, pins))
        }
        keepSoon()
    }
    /// From one of the other looks to the plain one, or back.
    func reshape() {
        overview = false
        if Bed.shared.on { Bed.shared.toggle() }
        if Memo.shared.open { Memo.shared.show(false) }
        for t in tabs { t.follow(); if Panes.plain, t.rapid != nil { t.tapping(false) } }
        beat += 1
    }
    var signer = false
    private(set) var notice: Notice?
    /// A link's page that floats over the one it was opened from.
    private(set) var floated: Tab?
    /// What a code said that isn't an address.
    var read: String?
    var scanning = false
    /// Where each tab stands in the row or the column, on the whole screen; where the column and an iPhone's row are.
    @ObservationIgnored var spots: [UUID: CGRect] = [:]
    @ObservationIgnored var rail = CGRect.zero
    @ObservationIgnored var row = CGRect.zero
    /// The same for folders, the names over pages side by side and the cards of the overview.
    @ObservationIgnored var folds: [UUID: (at: CGRect, node: Shelf.Node)] = [:]
    @ObservationIgnored var heads: [UUID: CGRect] = [:]
    @ObservationIgnored var cards: [UUID: CGRect] = [:]
    /// Who said so last: a tab may stand in two places for the moment in which one of them goes.
    @ObservationIgnored var tellers: [UUID: UUID] = [:]
    /// The lists themselves, as far as they can be seen.
    enum Reel { case rail, strip, pocket }
    @ObservationIgnored var reels: [Reel: CGRect] = [:]
    /// Shuts the window in which a folder shows what is in it.
    @ObservationIgnored var shutPocket: (() -> Void)?
    /// Where tabs stand beside each other in an iPhone's bar, and in the plain look everywhere; and whether there are more than fit.
    @ObservationIgnored var strand = CGRect.zero
    @ObservationIgnored var flowing = false
    /// What is open over the page in the plain look, for the tests to read.
    @ObservationIgnored var opened = "-"
    /// An iPhone held sideways.
    var lying = false
    private(set) var question: Question?
    let loads = Loads()
    /// Closed tabs, to bring back.
    private(set) var closed: [SavedTab] = []

    @ObservationIgnored private var answer: CheckedContinuation<String?, Never>?
    @ObservationIgnored private var keeping: Task<Void, Never>?
    /// The page whose sound may stop others.
    @ObservationIgnored private var lead: UUID?
    @ObservationIgnored private var hiding: Task<Void, Never>?
    @ObservationIgnored private var tending: Task<Void, Never>?

    /// Shown for pictures and tests: then nothing is remembered.
    private static var posing: Bool {
        #if targetEnvironment(simulator)
        Bench.on || Demo.on
        #else
        false
        #endif
    }

    private init() {
        // Before anything asks for a wish: the plain look has its own.
        _ = Look.shared
        #if targetEnvironment(simulator)
        if Bench.on || Demo.on { tabs = [Tab(self)]; current = tabs[0].id; panes = Panes(tabs[0].id); return }
        #endif
        if Wish.on(Wish.restore, true) {
            let s = Memory.shared.session()
            tabs = Order.sorted(s.tabs, { $0.pinned == true }).map { Tab(self, id: $0.id, url: $0.url, title: $0.title, state: $0.state, pinned: $0.pinned == true) }
            current = s.current
            let open = Set(tabs.map(\.id))
            panes = s.panes.flatMap { Panes($0, among: open) }
            for p in s.kept ?? [] { if let p = Panes(p, among: open), p.split { kept.drop(p.all); kept.append(p) } }
            if let p = panes, p.split { kept.drop(p.all) }
            shelf = (s.shelf ?? Shelf()).sound(Set(tabs.filter { !$0.pinned }.map(\.id)))
        }
        if tab == nil { current = tabs.last?.id }
        if let current, panes?.has(current) != true { panes = Panes(current) }
        if tabs.isEmpty { open(nil) }
        // A page to look at without the bar; an empty one is of no use without it.
        put = UserDefaults.standard.bool(forKey: Wish.bare) && tab?.empty == false
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Browser.shared.rest(1) }
        }
    }

    // MARK: Tabs

    func show(_ t: Tab) {
        if let old = tab, old !== t { Task { await old.snap() } }
        secret = t.secret
        // On screen already: it gets the bar. Otherwise it comes with those it belongs to, or alone.
        kept.show(t.id, on: &panes)
        current = t.id
        if !t.empty { t.wake() }
        rest(6)
        keepSoon()
    }

    @discardableResult
    func open(_ url: URL?, secret: Bool? = nil, behind: Bool = false) -> Tab {
        let t = Tab(self, secret: secret ?? self.secret)
        add(t, near: url != nil)
        if let url { t.load(url) }
        if !behind { show(t) } else { say(Notice(kind: .word, words: "裏で開きました")) }
        return t
    }

    /// New tabs stand beside the one they came from, and in its folder. An empty one is in none.
    private func add(_ t: Tab, near: Bool = true) {
        if near, let tab, tab.secret == t.secret, let f = shelf.place[tab.id] { shelf.put([t.id], in: f) }
        tabs.insert(t, at: Order.new(after: tabs.firstIndex { $0.id == current }, pins: tabs.map(\.pinned)))
    }

    /// Pinned tabs stand in front, in the order they were pinned.
    func pin(_ t: Tab, _ on: Bool) {
        guard t.pinned != on, let i = tabs.firstIndex(where: { $0 === t }) else { return }
        tabs.remove(at: i)
        t.pinned = on
        if on { shelf.forget(t.id) }
        tabs.insert(t, at: Order.first(tabs.map(\.pinned)))
        keepSoon()
    }

    /// A window a page may open: a tab of its own, tied to that page as WebKit wants it.
    func window(for opener: Tab, _ settings: WKWebViewConfiguration) -> WKWebView? {
        let t = Tab(self, secret: opener.secret)
        // Asked for by a page that only floats: that one becomes a tab first.
        if opener === floated { settleHover() }
        t.opener = opener.id
        add(t)
        let web = t.wake(settings)
        show(t)
        return web
    }

    func close(_ t: Tab) {
        if t === floated { return unfloat() }
        guard let i = tabs.firstIndex(where: { $0 === t }) else { return }
        if !t.secret, let url = t.url {
            closed.append(SavedTab(id: UUID(), url: url, title: t.title, state: t.state, pinned: t.pinned))
            if closed.count > 20 { closed.removeFirst() }
        }
        if current == t.id { Hand.shared.give(nil) }
        t.drop()
        tabs.remove(at: i)
        if lead == t.id { lead = nil }
        kept.drop([t.id])
        shelf.forget(t.id)
        if let p = panes, p.has(t.id), p.split {
            // A sign-in window gives its place back to the page that asked for it.
            if let o = t.opener, tabs.contains(where: { $0.id == o }), !p.has(o) { panes?.replace(t.id, with: o); if current == t.id { current = o } } else { panes?.remove(t.id) }
            if current == t.id { current = panes?.all.first; if let tab { secret = tab.secret } }
            seen.forEach { if !$0.empty { $0.wake() } }
        }
        if t.secret, !tabs.contains(where: \.secret) { Tab.forget(); shelf.hush() }
        if current == t.id {
            // A sign-in window gives back the page that asked for it.
            if let o = t.opener, let asker = tabs.first(where: { $0.id == o }) { show(asker); return }
            let same = tabs.enumerated().filter { $0.element.secret == t.secret }
            if let next = same.min(by: { abs($0.offset - i) < abs($1.offset - i) })?.element { show(next) } else {
                secret = false
                if let other = tabs.last { show(other) } else { open(nil, secret: false) }
            }
        }
        keepSoon()
    }

    // MARK: A link's page over this one

    func float(_ url: URL, secret: Bool) {
        if floated != nil { unfloat() }
        let t = Tab(self, secret: secret)
        t.hovering = true
        t.load(url)
        withAnimation(.spring(duration: 0.38, bounce: 0.2)) { floated = t }
    }
    func unfloat() {
        guard let t = floated else { return }
        withAnimation(.easeOut(duration: 0.18)) { floated = nil }
        // Until the picture of it has gone.
        Task { try? await Task.sleep(for: .milliseconds(240)); if !tabs.contains(where: { $0 === t }) { t.drop() } }
    }
    /// It becomes a tab as it stands, with all that was done in it.
    func settleHover() {
        guard let t = floated else { return }
        t.hovering = false
        withAnimation(.easeOut(duration: 0.18)) { floated = nil }
        add(t)
        show(t)
    }
    /// The page below goes there instead.
    func here() {
        guard let t = floated else { return }
        let to = t.url
        unfloat()
        if let to { tab?.load(to) }
    }

    /// A link that was carried to the tabs: it opens there, and the page on screen stays.
    func drop(_ url: URL, secret: Bool, before: UUID?) {
        let t = Tab(self, secret: secret)
        let pins = tabs.filter(\.pinned).count
        withAnimation(.spring(duration: 0.4, bounce: 0.25)) {
            if let before, let i = tabs.firstIndex(where: { $0.id == before }) {
                if let f = shelf.place[before], tabs[i].secret == secret { shelf.put([t.id], in: f) }
                tabs.insert(t, at: max(pins, i))
            } else { tabs.append(t) }
        }
        t.load(url)
        keepSoon()
        say(Notice(kind: .word, words: "別のタブで開きました"))
    }

    // MARK: Side by side

    enum Carried: Equatable {
        case tab(UUID), link(URL, secret: Bool), folder(UUID)
    }
    @ObservationIgnored private var bands: [UUID: [UUID]] = [:]
    @ObservationIgnored private var carrier = UUID()
    @ObservationIgnored private var since = Date.distantPast

    func carry(_ c: Carried) { carried = c; carrier = UUID(); since = .now }
    func letGo() {
        withAnimation(.spring(duration: 0.35)) { emptyHand() }
        glance()
    }
    private func emptyHand() {
        if landing != nil { landing = nil }
        if nest != nil { nest = nil }
        if carried != nil { carried = nil }
        if outing { outing = false }
        over?.wait.cancel()
        over = nil
    }
    /// Counts up to have the bar, the column and the panes drawn anew.
    private(set) var beat = 0
    @ObservationIgnored private var glancing: Task<Void, Never>?
    /// Should the screen have missed a change, it looks once more a moment later.
    private func glance() {
        glancing?.cancel()
        glancing = Task { try? await Task.sleep(for: .milliseconds(160)); if !Task.isCancelled { beat += 1 } }
    }
    /// What is carried comes from a folder and hangs over an empty place among the tabs.
    var outing = false
    var mayOut: Bool {
        switch carried {
        case .tab(let id)?: carrying && shelf.place[id] != nil
        case .folder(let f)?: carrying && shelf.folder(f)?.parent != nil
        default: false
        }
    }
    func out() {
        guard mayOut, let carried else { return letGo() }
        Buzz.hit(.light)
        withAnimation(.spring(duration: 0.4, bounce: 0.2)) {
            switch carried {
            case .tab(let id):
                let all = together(id)
                shelf.put(all, in: nil)
                // Behind all others, where the finger let it go.
                let moved = tabs.filter { all.contains($0.id) }
                tabs.removeAll { all.contains($0.id) }
                tabs.append(contentsOf: moved)
            case .folder(let f): shelf.put(folder: f, in: nil)
            default: break
            }
            outing = false
            emptyHand()
        }
        keepSoon()
    }
    /// A link that was pressed but never lifted is forgotten.
    var carrying: Bool { carried != nil && since > .now - 60 }
    /// The tab a finger carries.
    var lifted: UUID? { if carrying, case .tab(let id)? = carried { id } else { nil } }

    /// Which page would land. The only one on screen dragged onto itself comes twice.
    private var lander: UUID? {
        // A folder goes among the tabs only, not beside a page.
        if case .folder? = carried { return nil }
        guard case .tab(let id)? = carried else { return carrier }
        if Panes.plain { return id }
        return panes?.all == [id] ? carrier : id
    }

    func hover(_ p: CGPoint, in size: CGSize) {
        guard carrying, let lander, let new = panes?.landing(lander, at: p, in: size) else { return landing = nil }
        if new.frame != landing?.frame {
            Buzz.tick()
            withAnimation(.spring(duration: 0.38, bounce: 0.22)) { landing = new }
        }
    }

    func land() {
        guard let l = landing, let lander, let carried else { return letGo() }
        var t = tabs.first { $0.id == lander }
        if t == nil {
            switch carried {
            case .tab(let id): if let old = tabs.first(where: { $0.id == id }) { t = Tab(self, id: lander, secret: old.secret, url: old.url, title: old.title, state: old.state) }
            case .link(let url, let secret): t = Tab(self, id: lander, secret: secret); t?.load(url)
            case .folder: break
            }
            if let t { add(t) }
        }
        if let t { settle(l.after, on: t) }
        letGo()
    }

    private func settle(_ p: Panes, on t: Tab) {
        Pulse.shared.at("分割")
        Buzz.hit(.medium)
        withAnimation(.spring(duration: 0.5, bounce: 0.24)) {
            // Together with the new places. As a change of its own right after this one it was lost
            // to the screen: SwiftUI, finishing the first, looked at the mark while it was just
            // being taken away, saw the old one, and was never told again.
            emptyHand()
            panes = p
            kept.drop(p.all)
            gather(p)
            current = t.id
            secret = t.secret
        }
        seen.forEach { if !$0.empty { $0.wake() } }
        rest(6)
        keepSoon()
    }

    /// In the row, too, they stand next to each other.
    private func gather(_ p: Panes) {
        guard p.split, let first = tabs.first(where: { p.has($0.id) }) else { return }
        let mine = p.all.compactMap { id in tabs.first { $0.id == id && $0.pinned == first.pinned } }
        guard let at = tabs.firstIndex(where: { $0 === first }) else { return }
        let before = tabs[..<at].filter { t in !mine.contains { $0 === t } }.count
        tabs.removeAll { t in mine.contains { $0 === t } }
        tabs.insert(contentsOf: mine, at: before)
        if !first.pinned { shelf.put(mine.filter { $0.secret == first.secret }.map(\.id), in: shelf.place[first.id]) }
    }

    /// The row of tabs: single ones and those that share a screen, as they stand there.
    var rows: [[Tab]] {
        var done: Set<UUID> = [], out: [[Tab]] = []
        for t in shown where !done.contains(t.id) {
            let mine = (band(t.id)?.all ?? [t.id]).compactMap { id in shown.first { $0.id == id } }
            done.formUnion(mine.map(\.id))
            out.append(mine)
        }
        return out
    }

    /// Opens beside the page in use; without an address, the same page once more.
    func beside(_ url: URL?, secret: Bool? = nil) {
        guard let tab, let p = panes else { return }
        let t = Tab(self, secret: secret ?? tab.secret, url: url == nil ? tab.url : nil, title: url == nil ? tab.title : "", state: url == nil ? tab.state : nil)
        if let url { t.load(url) }
        place(t, from: tab, p)
    }

    // MARK: Sets

    /// The pages on screen, their places and how much room each has. False: there is only one, or one of them is empty.
    @discardableResult
    func keepSet() -> Bool {
        guard let p = panes, p.split else { return false }
        let pages = Dictionary(uniqueKeysWithValues: seen.compactMap { t in t.url.flatMap { $0.scheme?.hasPrefix("http") == true ? (t.id, $0) : nil } })
        guard p.all.allSatisfy({ pages[$0] != nil }) else { say(Notice(kind: .word, words: "空のページがある並びは保存できません")); return false }
        let name = seen.map { $0.host.replacing(#/^(www|m)\./#, with: "").components(separatedBy: ".")[0] }.joined(separator: "＋")
        let set = Band(name: name, columns: p.columns.map { Band.Column(pages: $0.tabs.compactMap { pages[$0] }, part: $0.part) }, part: p.part)
        // The same pages in the same places: only the room they have is new.
        if let i = Memory.shared.sets.firstIndex(where: { $0.columns.map(\.pages) == set.columns.map(\.pages) }) {
            (Memory.shared.sets[i].columns, Memory.shared.sets[i].part) = (set.columns, set.part)
            bands[Memory.shared.sets[i].id] = p.all
        } else {
            Memory.shared.sets.append(set)
            bands[set.id] = p.all
        }
        say(Notice(kind: .word, words: "並びを保存しました。新しいタブのページか、メニューから開けます"))
        return true
    }
    /// What was opened from a set and is still together comes back as it is.
    func open(_ s: Band) {
        if let ids = bands[s.id], let t = tabs.first(where: { $0.id == ids.first }), let b = band(t.id), Set(b.all) == Set(ids) { return show(t) }
        let blank = panes?.split != true && tab?.empty == true ? tab : nil
        var all: [Tab] = []
        let columns = s.columns.map { c in
            Panes.Column(tabs: c.pages.map { url in
                let t = Tab(self, secret: false)
                tabs.append(t)
                t.load(url)
                all.append(t)
                return t.id
            }, part: c.part)
        }
        guard let first = all.first, let p = Panes(columns, part: s.part) else { return }
        bands[s.id] = p.all
        if p.split { kept.append(p) }
        withAnimation(.spring(duration: 0.5, bounce: 0.2)) { show(first) }
        all.dropFirst().forEach { $0.wake() }
        // The empty page it was asked for on has done its work.
        if let blank, !blank.pinned { close(blank) }
        keepSoon()
    }

    func beside(_ t: Tab) { if let tab, let p = panes, t !== tab { place(t, from: tab, p) } }

    private func place(_ t: Tab, from tab: Tab, _ p: Panes) {
        if !tabs.contains(where: { $0 === t }) { add(t) }
        // Beside it, else below it, else below the other one; with four already, in its place.
        if Phone.on, p.all.count > 1, let after = p.dropped(t.id, on: p.all.first { $0 != tab.id } ?? tab.id, .middle) { return settle(after, on: t) }
        var after = p.dropped(t.id, on: tab.id, .right) ?? p.dropped(t.id, on: tab.id, .bottom)
        for other in p.all where after == nil && other != tab.id { after = p.dropped(t.id, on: other, .bottom) }
        guard let after = after ?? p.dropped(t.id, on: tab.id, .middle) else { return }
        settle(after, on: t)
    }

    func focus(_ t: Tab) {
        guard current != t.id, panes?.has(t.id) == true else { return }
        withAnimation(.easeOut(duration: 0.2)) { current = t.id; secret = t.secret }
    }

    /// Only this one on the whole screen for a while; its tab brings the others back.
    func alone(_ t: Tab) {
        withAnimation(.spring(duration: 0.45, bounce: 0.18)) { kept.enlarge(t.id, on: &panes); current = t.id; secret = t.secret }
        keepSoon()
    }

    /// Takes a page off the screen; it stays open as a tab.
    func leave(_ t: Tab) {
        guard panes?.split == true, panes?.has(t.id) == true else { return }
        Task { await t.snap() }
        withAnimation(.spring(duration: 0.45, bounce: 0.2)) {
            panes?.remove(t.id)
            if current == t.id { current = panes?.all.first; if let tab { secret = tab.secret } }
        }
        keepSoon()
    }

    func swap(_ t: Tab) {
        guard let p = panes, let other = p.columns.count == 2 ? p.columns.first(where: { !$0.tabs.contains(t.id) })?.tabs.first : p.all.first(where: { $0 != t.id }) else { return }
        withAnimation(.spring(duration: 0.55, bounce: 0.25)) { panes?.replace(t.id, with: other) }
        keepSoon()
    }

    func pull(_ p: Panes) { panes = p; keepSoon() }
    /// On an iPhone two pages stand above each other, and beside each other when it is held sideways.
    func fold(_ flat: Bool) { if let p = panes?.folded(flat), p != panes { panes = p } }

    // MARK: Folders

    func those(_ ids: [UUID]) -> [Tab] { ids.compactMap { id in tabs.first { $0.id == id } } }
    /// A tab and those that share a screen with it, as they stand in the row.
    func together(_ t: UUID) -> [UUID] { rows.first { $0.contains { $0.id == t } }.map { r in r.filter { !$0.pinned }.map(\.id) } ?? [t] }
    /// Tabs and folders without the pinned tabs: all of them, or those in one folder.
    private func all(in f: UUID? = nil) -> [Shelf.Node] { shelf.tree(rows.map { r in r.filter { !$0.pinned }.map(\.id) }.filter { !$0.isEmpty }, in: f, secret: secret) }
    var nodes: [Shelf.Node] { all().filter { $0.folder?.pinned != true } }
    /// The folders that stand in front.
    var fronts: [Shelf.Node] { all().filter { $0.folder?.pinned == true } }
    func nodes(in f: UUID) -> [Shelf.Node] { all(in: f) }

    /// The tabs a finger carries, alone or in their folder. Pinned ones keep to themselves.
    var loaded: [UUID]? {
        guard carrying else { return nil }
        switch carried {
        case .tab(let id): return tabs.first { $0.id == id }.map { $0.pinned ? [id] : together(id) }
        case .folder(let f): return shown.map(\.id).filter { shelf.holds(f, shelf.place[$0]) }
        default: return nil
        }
    }

    /// `at`: how far along the thing the finger is, from 0 to 1.
    func nesting(over n: Shelf.Node, _ at: Double) {
        guard let loaded, !loaded.contains(where: n.tabs.contains) else { return }
        if case .folder(let f)? = carried, f == n.id { return }
        let t = those(loaded).first, there = those(n.tabs).first
        if t?.pinned == true || (there?.pinned == true && n.folder == nil) {
            if t?.pinned == true, let there, there.pinned, case .tab(let id)? = carried { withAnimation(.spring(duration: 0.35, bounce: 0.2)) { move(id, before: there.id) } }
            return
        }
        if over?.id != n.id {
            over?.wait.cancel()
            over = (n.id, at < 0.5 ? 0 : 1, false, Task { [weak self] in
                if case .tabs = n { try? await Task.sleep(for: .milliseconds(450)) } else { try? await Task.sleep(for: .milliseconds(120)) }
                guard let self, !Task.isCancelled, self.takes(n) else { return }
                Buzz.tick()
                withAnimation(.easeOut(duration: 0.18)) { self.nest = n.id }
                // A shut folder opens for a finger that waits on it.
                guard case .folder(let f, _) = n, !f.open else { return }
                try? await Task.sleep(for: .milliseconds(800))
                if !Task.isCancelled, self.nest == n.id { withAnimation(.spring(duration: 0.32)) { self.shelf.turn(f.id, open: true) } }
            })
        }
        guard let o = over, !o.done, abs(at - o.from) > 0.8 else { return }
        o.wait.cancel()
        over?.done = true
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { nest = nil; shift(to: n) }
    }
    func nesting(off n: Shelf.Node) {
        guard over?.id == n.id else { return }
        over?.wait.cancel()
        over = nil
        if nest == n.id { withAnimation(.easeOut(duration: 0.18)) { nest = nil } }
    }
    func nested(_ n: Shelf.Node) {
        withAnimation(.spring(duration: 0.35, bounce: 0.2)) { if nest == n.id { tuck(into: n) } else if over?.done == false { shift(to: n) }; emptyHand() }
        letGo()
    }

    /// Whether what is carried may go in there.
    private func takes(_ n: Shelf.Node) -> Bool {
        switch (carried, n) {
        case (.folder(let f), .folder(let to, _)): shelf.may(f, into: to.id)
        case (.tab, .folder): true
        case (.tab, .tabs(let t)): shelf.depth(shelf.place[t[0]]) < Shelf.deepest
        default: false
        }
    }

    private func tuck(into n: Shelf.Node) {
        guard let loaded, takes(n) else { return }
        Buzz.hit(.medium)
        sort(Order.moved(tabs.map(\.id), loaded, to: n.tabs))
        switch (carried, n) {
        case (.folder(let f), .folder(let to, _)): shelf.put(folder: f, in: to.id)
        case (_, .folder(let to, _)): shelf.put(loaded, in: to.id)
        case (_, .tabs(let t)): shelf.make(fresh(t + loaded), around: t + loaded, secret: secret)
        }
        keepSoon()
    }

    /// What is carried takes the place of something else, in the folder where that is.
    private func shift(to n: Shelf.Node) {
        guard let loaded else { return }
        let home = n.folder.map(\.parent) ?? n.tabs.first.flatMap { shelf.place[$0] }
        if case .folder(let f)? = carried { guard shelf.put(folder: f, in: home) else { return } } else { shelf.put(loaded, in: home) }
        sort(Order.moved(tabs.map(\.id), loaded, to: n.tabs))
        keepSoon()
    }

    /// On the overview: a card takes the place of another one.
    func place(_ id: UUID, at other: UUID) {
        guard let a = tabs.firstIndex(where: { $0.id == id }), let b = tabs.firstIndex(where: { $0.id == other }), Order.may(a, b, pins: tabs.map(\.pinned)) else { return }
        sort(Order.moved(tabs.map(\.id), [id], to: [other]))
        keepSoon()
    }

    private func sort(_ ids: [UUID]) {
        let by = Dictionary(uniqueKeysWithValues: tabs.map { ($0.id, $0) })
        tabs = ids.compactMap { by[$0] }
    }

    /// The site's name where all are from one, else a number.
    private func fresh(_ ids: [UUID]) -> String {
        let hosts = Set(those(ids).map(\.host)), had = Set(shelf.folders.map(\.name))
        if hosts.count == 1, let h = hosts.first, !h.isEmpty, !had.contains(h) { return h }
        return ["フォルダ"].first { !had.contains($0) } ?? (2...).lazy.map { "フォルダ \($0)" }.first { !had.contains($0) }!
    }

    func wrap(_ t: Tab) {
        let ids = together(t.id)
        if let f = shelf.make(fresh(ids), around: ids, secret: t.secret) { naming = f; keepSoon() }
    }
    func put(_ t: Tab, in f: UUID?) { shelf.put(together(t.id), in: f); keepSoon() }
    func turn(_ f: UUID) {
        guard let now = shelf.folder(f)?.open else { return }
        shelf.turn(f, open: !now)
        // Shut away, its pages needn't take up memory. One that plays goes on.
        if now { for t in tabs where shelf.holds(f, shelf.place[t.id]) && !seen.contains(where: { $0 === t }) { t.sleep() } }
        keepSoon()
    }
    func name(_ f: UUID, _ s: String) { shelf.name(f, s); keepSoon() }
    func dress(_ f: UUID, icon: String?, tint: Int?) { shelf.dress(f, icon: icon, tint: tint); keepSoon() }
    func pin(folder f: UUID, _ on: Bool) { shelf.pin(f, on); keepSoon() }
    /// An empty folder, and its card to give it a name and a picture.
    func folder() { if let f = shelf.new(fresh([]), secret: secret) { naming = f; keepSoon() } }
    func lift(_ f: UUID) { shelf.put(folder: f, in: shelf.folder(shelf.folder(f)?.parent)?.parent); keepSoon() }
    func undo(_ f: UUID) { shelf.undo(f); keepSoon() }
    func clear(_ f: UUID) {
        let gone = tabs.filter { shelf.holds(f, shelf.place[$0.id]) }
        // First to another page, so that none of these is shown on the way.
        if gone.contains(where: { $0.id == current }) {
            if let next = shown.last(where: { t in !gone.contains { $0 === t } }) { show(next) } else { open(nil) }
        }
        gone.forEach { close($0) }
        shelf.remove(f)
        keepSoon()
    }

    // MARK: Several sounds at once

    /// iOS lets one sound stop another unless that one says it plays along. So exactly one page
    /// leads, and the rest are told beforehand to play along.
    func conduct() {
        guard Wish.on(Wish.mix, true) else { return }
        let loud = tabs.filter(\.noisy)
        let old = lead
        if !loud.contains(where: { $0.id == lead }) { lead = (loud.first { $0.playing?.big == true } ?? loud.first)?.id }
        guard lead != old else { return }
        for t in tabs { t.mix(lead == nil || t.id == lead ? "auto" : "ambient") }
    }

    /// Whether this page has to play along with another one.
    func follows(_ t: Tab) -> Bool { lead != nil && lead != t.id && Wish.on(Wish.mix, true) }

    func reopen() {
        guard let s = closed.popLast() else { return }
        let t = Tab(self, url: s.url, title: s.title, state: s.state)
        add(t)
        if s.pinned == true { pin(t, true) }
        show(t)
    }

    func step(_ by: Int) {
        guard let i = shown.firstIndex(where: { $0.id == current }), shown.indices.contains(i + by) else { return }
        show(shown[i + by])
    }

    func move(_ id: UUID, before other: UUID) {
        guard id != other, let a = tabs.firstIndex(where: { $0.id == id }), let b = tabs.firstIndex(where: { $0.id == other }), Order.may(a, b, pins: tabs.map(\.pinned)) else { return }
        let t = tabs.remove(at: a)
        tabs.insert(t, at: b)
        keepSoon()
    }

    /// Words or an address, as typed.
    func enter(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard let url = Self.address(text) ?? Wish.search.url(text) else { return }
        typing = false
        (tab ?? open(nil)).load(url)
    }

    nonisolated static func address(_ text: String) -> URL? {
        guard !text.contains(where: \.isWhitespace) else { return nil }
        if text.lowercased().hasPrefix("http://") || text.lowercased().hasPrefix("https://") { return URL(string: text) }
        let host = text.split(whereSeparator: { "/?#".contains($0) }).first.map(String.init) ?? ""
        let bare = host.split(separator: ":").first.map(String.init) ?? ""
        let parts = bare.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count > 1, parts.allSatisfy({ !$0.isEmpty }), let last = parts.last else { return nil }
        let number = parts.count == 4 && parts.allSatisfy { Int($0).map { $0 < 256 } ?? false }
        guard number || last.count > 1 && last.allSatisfy(\.isLetter) else { return nil }
        return URL(string: (number ? "http://" : "https://") + text)
    }

    /// Lets pages go that haven't been looked at for long.
    private func rest(_ most: Int) {
        let awake = tabs.filter { $0.web != nil && $0.id != current && panes?.has($0.id) != true }.sorted { $0.used > $1.used }
        for t in awake.dropFirst(max(0, most - 1)) { t.sleep() }
    }

    #if targetEnvironment(simulator)
    func replace(with t: Tab) { kept = []; tabs = [t]; current = t.id; panes = Panes(t.id) }
    #endif

    // MARK: Remembering

    func keepSoon() {
        glance()
        #if targetEnvironment(simulator)
        if Bench.on || Demo.on { return }
        #endif
        keeping?.cancel()
        keeping = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { keep() }
        }
    }

    func keep() {
        #if targetEnvironment(simulator)
        if Bench.on || Demo.on { return }
        #endif
        Pulse.shared.at("タブの保存")
        let open = tabs.filter { !$0.secret }
        Memory.shared.keep(Session(tabs: open.map { SavedTab(id: $0.id, url: $0.url, title: $0.title, state: $0.state, pinned: $0.pinned) },
                                   current: open.contains { $0.id == current } ? current : open.last?.id,
                                   panes: panes, kept: kept, shelf: shelf.plain.sound(Set(open.map(\.id)))))
    }

    // MARK: Leaving and coming back

    func leaving() { tabs.forEach { $0.parting() }; keep(); tending?.cancel(); tending = nil; letGo(); Diary.shared.leaving() }
    func returned() {
        Pulse.shared.at("戻った時")
        glance()
        Diary.shared.returned()
        tabs.forEach { $0.rouse(); $0.rejoin() }
        Shield.shared.renewIfOld()
        tending?.cancel()
        tending = Task {
            while !Task.isCancelled {
                seen.forEach { $0.tend() }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    // MARK: Saying and asking

    func say(_ n: Notice) {
        #if targetEnvironment(simulator)
        Bench.said.append(n.url?.absoluteString ?? n.words)
        #endif
        withAnimation(.spring(duration: 0.4, bounce: 0.25)) { notice = n }
        hiding?.cancel()
        #if targetEnvironment(simulator)
        // A test needs a while to look for the key.
        if n.undo != nil { hiding = Task { try? await Task.sleep(for: .seconds(25)); if !Task.isCancelled { quiet() } }; return }
        #endif
        hiding = Task {
            try? await Task.sleep(for: .seconds(n.undo != nil ? 5 : n.kind == .word ? 2 : 7))
            if !Task.isCancelled { quiet() }
        }
    }

    func quiet() { withAnimation(.easeIn(duration: 0.25)) { notice = nil } }

    func ask(_ q: Question) async -> String? {
        guard question == nil else { return nil }
        withAnimation(.spring(duration: 0.35)) { question = q }
        return await withCheckedContinuation { answer = $0 }
    }

    func reply(_ text: String?) {
        withAnimation(.easeOut(duration: 0.2)) { question = nil }
        answer?.resume(returning: text)
        answer = nil
    }
}

// MARK: - Downloads

struct Load: Identifiable {
    let id = UUID()
    var name: String
    var file: URL?
    var fraction = 0.0
    var state = State.running
    enum State { case running, done, failed }
}

/// Files a page hands over. They go to Tsugi's "Downloads" folder in Files, a folder down from
/// the one where Tsugi looks for its own connection file, so nothing from the web is taken for it.
@MainActor @Observable
final class Loads: NSObject, WKDownloadDelegate {
    private(set) var all: [Load] = []
    @ObservationIgnored private var running: [ObjectIdentifier: (id: UUID, watch: NSKeyValueObservation, load: WKDownload)] = [:]
    var busy: Bool { !running.isEmpty }

    static let folder = URL.documentsDirectory.appending(path: "Downloads", directoryHint: .isDirectory)

    override init() {
        super.init()
        look()
    }

    func look() {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func date(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
        all = files.filter { !$0.lastPathComponent.hasPrefix(".") }.sorted { date($0) > date($1) }.map { Load(name: $0.lastPathComponent, file: $0, fraction: 1, state: .done) }
    }

    func take(_ d: WKDownload) {
        d.delegate = self
        let item = Load(name: "ダウンロード")
        all.insert(item, at: 0)
        let watch = d.progress.observe(\.fractionCompleted) { [weak self] p, _ in
            let f = p.fractionCompleted
            Task { @MainActor in self?.change(item.id) { $0.fraction = f } }
        }
        running[ObjectIdentifier(d)] = (item.id, watch, d)
    }

    private func change(_ id: UUID, _ how: (inout Load) -> Void) {
        if let i = all.firstIndex(where: { $0.id == id }) { how(&all[i]) }
    }

    /// A plain name: no folders, no dots in front, not too long.
    nonisolated static func plain(_ name: String) -> String {
        let last = name.split(whereSeparator: { "/\\:\0".contains($0) }).last.map(String.init) ?? ""
        let clean = String(last.drop { $0 == "." || $0 == " " }.filter { !$0.isNewline })
        guard !clean.isEmpty else { return "file" }
        let url = URL(filePath: clean), end = url.pathExtension.prefix(24)
        let stem = url.deletingPathExtension().lastPathComponent.prefix(80)
        return end.isEmpty ? String(stem) : "\(stem).\(end)"
    }

    func download(_ d: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        let files = FileManager.default
        try? files.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let name = Self.plain(suggestedFilename), whole = URL(filePath: name)
        var file = Self.folder.appending(path: name), n = 2
        while files.fileExists(atPath: file.path(percentEncoded: false)) {
            let end = whole.pathExtension
            file = Self.folder.appending(path: "\(whole.deletingPathExtension().lastPathComponent) \(n)" + (end.isEmpty ? "" : ".\(end)"))
            n += 1
        }
        if let id = running[ObjectIdentifier(d)]?.id { change(id) { $0.name = file.lastPathComponent; $0.file = file } }
        Browser.shared.say(Notice(kind: .word, words: "ダウンロードしています：\(file.lastPathComponent)"))
        return file
    }

    func downloadDidFinish(_ d: WKDownload) { end(d, .done) }
    func download(_ d: WKDownload, didFailWithError error: Error, resumeData: Data?) { end(d, .failed) }

    private func end(_ d: WKDownload, _ state: Load.State) {
        guard let r = running.removeValue(forKey: ObjectIdentifier(d)) else { return }
        change(r.id) { $0.state = state; if state == .done { $0.fraction = 1 } }
        Browser.shared.say(Notice(kind: .word, words: state == .done ? "ダウンロードが終わりました" : "ダウンロードできませんでした"))
    }

    func remove(_ item: Load) {
        if let r = running.first(where: { $0.value.id == item.id }) {
            r.value.load.cancel()
            running[r.key] = nil
        }
        if let file = item.file { try? FileManager.default.removeItem(at: file) }
        all.removeAll { $0.id == item.id }
    }
}
