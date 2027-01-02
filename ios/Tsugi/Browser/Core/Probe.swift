#if targetEnvironment(simulator)
import SwiftUI
import WebKit

/// How a real page takes a real finger, in numbers and in the names of its parts. Nothing of what it
/// shows or says is written down.
@MainActor enum Probe {
    nonisolated static let hears = UserDefaults.standard.string(forKey: "probe") != "built"
    /// For finding out which part of Tsugi has a hand in something: a test runs without it.
    nonisolated static func without(_ name: String) -> Bool { (UserDefaults.standard.string(forKey: "without") ?? "").split(separator: ",").contains { $0 == name } }
    static let shots = "/tmp/tsugi-shots/"
    private static var said: [String] = []
    static func tell(_ s: String) { said.append(s); try? said.joined(separator: "\n").write(toFile: shots + "probe.txt", atomically: true, encoding: .utf8) }
    static func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    static func ask(_ tab: Tab?, _ js: String, _ world: WKContentWorld = .page) async -> String {
        do { return "\(try await tab?.web?.callAsyncJavaScript("try{return JSON.stringify(await(async()=>{\(js)})())}catch(e){return 'error '+e}", arguments: [:], in: nil, contentWorld: world) ?? "none")" } catch { return "failed \((error as NSError).code)" }
    }
    /// The names of what can be seen, and where it is.
    static let outline = "const out=[],walk=(e,d)=>{if(out.length>LIMIT||!(e instanceof Element))return;const r=e.getBoundingClientRect(),s=getComputedStyle(e);const c=typeof e.className==='string'?e.className.trim().split(/\\s+/).slice(0,5).join('.'):'';if(!/^(script|style|path|svg|g|defs)$/.test(e.localName)&&(HIDDEN||r.width*r.height>0))out.push(' '.repeat(d)+e.localName+(e.id?'#'+e.id:'')+(c?'.'+c:'')+' '+[r.left,r.top,r.width,r.height].map(Math.round)+(s.position!=='static'?' '+s.position:'')+(s.opacity!=='1'?' o'+s.opacity:'')+(s.pointerEvents==='none'?' through':'')+(s.display==='none'?' none':'')+(e.getAttribute('href')?' href':'')+(e.getAttribute('aria-label')?' label':''));for(const k of e.children)walk(k,d+1)};walk(document.querySelector('ROOT'),0);return out"
    static func look(_ tab: Tab?, _ name: String, _ root: String, _ limit: Int, hidden: Bool = false) async {
        let js = outline.replacingOccurrences(of: "LIMIT", with: "\(limit)").replacingOccurrences(of: "HIDDEN", with: hidden ? "true" : "false").replacingOccurrences(of: "ROOT", with: root)
        let got = await ask(tab, js)
        let list = (try? JSONDecoder().decode([String].self, from: Data(got.utf8))) ?? [got]
        try? list.joined(separator: "\n").write(toFile: shots + "outline-\(name).txt", atomically: true, encoding: .utf8)
    }
    /// What becomes of a finger: each event as it comes in and as the page leaves it.
    static let ears = "(()=>{if(window.probed||window!==window.top)return 0;window.probed=[];const t0=performance.now(),n=e=>{const t=e.composedPath().find(x=>x instanceof Element);return t?t.localName+(t.id?'#'+t.id:'')+(typeof t.className==='string'&&t.className?'.'+t.className.split(/\\s+/)[0]:''):'-'};for(const k of ['touchstart','touchend','touchcancel','mousemove','mouseover','mousedown','mouseup','pointerdown','pointercancel','pointermove','click','dblclick'])for(const c of [true,false])window.addEventListener(k,e=>{if(window.probed.length<400)window.probed.push(Math.round(performance.now())+(c?' > ':' < ')+k+(e.isTrusted?'':' made')+(e.defaultPrevented?' stopped':'')+(c?' '+n(e):''))},{capture:c,passive:true});document.addEventListener('click',e=>{if(!window.stay)return;e.preventDefault();e.stopImmediatePropagation();history.replaceState(history.state,'','/results?search_query=nature&n='+Math.round(performance.now()))},true);return 1})()"
    static let heard = "const p=window.probed||[];window.probed=p.length?[]:p;return p.slice(0,60)"
    static let code = "const words=WORDS,out=[];const js=[...new Set(performance.getEntriesByType('resource').filter(e=>/\\.js(\\?|$)|\\/js\\//.test(e.name)).map(e=>e.name).concat([...document.scripts].map(s=>s.src).filter(Boolean)))];for(const u of js){let t='';try{t=await(await fetch(u)).text()}catch(e){out.push('no '+u.split('/').pop().slice(0,40));continue}out.push('== '+u.split('/').slice(-2).join('/').slice(0,80)+' '+t.length);for(const w of words){let i=-1,n=0;while((i=t.indexOf(w,i+1))>=0&&n<ROUNDS){n++;out.push('-- '+w+' @'+i+'\\n'+t.slice(Math.max(0,i-BEFORE),i+AFTER));i+=AFTER}}}return out"
    static func read(_ tab: Tab?, _ name: String, _ words: [String], rounds: Int = 5, before: Int = 350, after: Int = 700) async {
        let js = code.replacingOccurrences(of: "WORDS", with: ShieldCore.json(words)).replacingOccurrences(of: "ROUNDS", with: "\(rounds)").replacingOccurrences(of: "BEFORE", with: "\(before)").replacingOccurrences(of: "AFTER", with: "\(after)")
        let got = await ask(tab, js)
        let list = (try? JSONDecoder().decode([String].self, from: Data(got.utf8))) ?? [got]
        try? list.joined(separator: "\n").write(toFile: shots + "code-\(name).txt", atomically: true, encoding: .utf8)
    }

    static func run(_ browser: Browser, _ show: String) async {
        let list = "https://www.youtube.com/results?search_query=nature"
        func go(_ s: String, _ seconds: Double) async { browser.tab?.load(URL(string: s)!); await wait(4); for _ in 0..<20 where browser.tab?.loading == true { await wait(1) }; await wait(seconds) }
        if show == "built" {
            await go(list, 8); await look(browser.tab, "list", "body", 260)
            await go("https://www.youtube.com/watch?v=aqz-KE-bpKQ", 9)
            await look(browser.tab, "watch", "body", 420, hidden: true)
            tell("play " + (await ask(browser.tab, "const p=window.ytInitialPlayerResponse?.playabilityStatus;return [p?.status,document.querySelectorAll('video').length]")))
            await read(browser.tab, "player", ["player-control-overlay player-controls-middle", "\"on:pointermove\":b", "class:\"player-controls-content"], rounds: 1, before: 6500, after: 6500)
            await read(browser.tab, "more", ["playerState===-1", "toggleFullscreen", "fullscreenrequest", "player-controls-top", "sticky-player"], rounds: 4, before: 700, after: 900)
            for id in ["jNQXAC9IVRw", "9bZkp7q19f0"] { await go("https://www.youtube.com/watch?v=" + id, 6); tell("play " + (await ask(browser.tab, "const p=window.ytInitialPlayerResponse?.playabilityStatus;return [p?.status,document.querySelectorAll('video').length]"))) }
            await go("https://www.youtube.com/shorts", 9); await look(browser.tab, "short", "body", 320)
            tell("short " + (await ask(browser.tab, "const v=document.querySelector('video'),p=window.ytInitialPlayerResponse?.playabilityStatus;return [p?.status,v?.readyState,v?.currentTime,v?.paused,v?.error?.code]")))
            await go("https://www.youtube.com/", 8); await look(browser.tab, "home", "body", 200)
            tell("done"); return
        }
        if show == "mini" || show == "again" || show == "panels" {
            // A film opened from a list, made small, and the next one opened from there: what stands on the page all the while.
            let stands = "const D=document,H=D.documentElement,R=e=>{if(!e)return null;const r=e.getBoundingClientRect();return [r.left,r.top,r.width,r.height].map(Math.round).join()},n=e=>e?e.localName+(e.id?'#'+e.id:''):'-',pl=D.querySelector('#movie_player'),chain=[];for(let e=pl;e&&chain.length<14;e=e.parentElement){const c=getComputedStyle(e);if(c.display==='none'||c.visibility==='hidden'||c.opacity!=='1')chain.push(n(e)+':'+[c.display,c.visibility,c.opacity].join('/'))}return [location.pathname,'y'+Math.round(scrollY),[...H.attributes].map(a=>a.name.replace('data-tsugi-','~')+(a.name.startsWith('data-tsugi')&&a.value?'='+a.value:'')).filter(x=>!/^(style|lang|class|system|typography|standard)/.test(x)).join(' '),'body '+R(D.body)+' '+getComputedStyle(D.body).overflow,'browse '+R(D.querySelector('ytd-browse:not([hidden])')),'flexy '+R(D.querySelector('ytd-watch-flexy'))+(D.querySelector('ytd-watch-flexy')?.hidden?' hidden':''),'player '+R(pl)+' in '+(pl?.closest('ytd-miniplayer')?'mini':pl?.closest('ytd-watch-flexy')?'watch':'-')+' '+chain.join(' '),'mini '+R(D.querySelector('ytd-miniplayer'))+(D.querySelector('ytd-miniplayer')?.hasAttribute('active')?' active':''),'h1 '+R(D.querySelector('ytd-watch-metadata h1')),'on top '+[...H.children].filter(e=>e.localName==='div').map(e=>(e.className||'plain')+' '+R(e)).join('; '),[[.2,.3],[.5,.3],[.3,.6],[.6,.75],[.85,.5]].map(([x,y])=>n(D.elementFromPoint(innerWidth*x,innerHeight*y))).join(' ')].join(' | ')"
            func follow(_ name: String, _ seconds: Double) async {
                let start = Date.now; var was = ""
                while Date.now.timeIntervalSince(start) < seconds {
                    let page = await ask(browser.tab, stands), v = browser.tab?.web, q = v?.scrollView
                    let got = page + " view \(v.map { "\($0.frame.integral) in \($0.superview.map { String(describing: type(of: $0)) } ?? "-") hidden \($0.isHidden) alpha \($0.alpha) off \($0.transform.isIdentity ? "-" : "turned")" } ?? "-") roll \(Int(q?.contentOffset.y ?? 0)) of \(Int(q?.contentSize.height ?? 0)) zoom \(String(format: "%.2f", q?.zoomScale ?? 0)) layers \(Cinema.shared.room?.subviews.count ?? 0)"
                    if got != was { was = got; tell("\(name) \(Int(Date.now.timeIntervalSince(start) * 1000)) \(Cinema.shared.stand) \(got)") }
                    await wait(0.06)
                }
            }
            func aim(_ k: Int, _ which: Int) async { await point(k, "const a=[...document.querySelectorAll('ytd-browse a[href*=\"/watch\"]')].map(a=>[a,a.getBoundingClientRect()]).filter(([a,r])=>r.width>120&&r.height>80&&r.top>60&&r.bottom<innerHeight-70)[\(which)];if(!a)return null;const r=a[1];return [r.left+r.width*.4,r.top+r.height*.5]") }
            func point(_ k: Int, _ where_: String) async {
                let got = await ask(browser.tab, where_)
                guard let p = try? JSONDecoder().decode([Double].self, from: Data(got.utf8)), p.count == 2, let w = browser.tab?.web as? PageView else { tell("nothing to tap \(got)"); return }
                let at = w.convert(CGPoint(x: p[0], y: p[1] + w.lift), to: nil)
                tell("aim \(k) \(Int(at.x)) \(Int(at.y))"); try? "\(k) \(Int(at.x)) \(Int(at.y))".write(toFile: shots + "aim.txt", atomically: true, encoding: .utf8)
                let start = Date.now
                while Date.now < start + 40, (try? String(contentsOfFile: shots + "tapped.txt", encoding: .utf8)).map({ $0.hasPrefix("\(k) ") }) != true { await wait(0.02) }
            }
            if show == "panels" {
                await go("https://www.youtube.com/watch?v=aqz-KE-bpKQ", 10)
                let state = "const D=document,R=e=>{if(!e)return null;const r=e.getBoundingClientRect();return [r.left,r.top,r.width,r.height].map(Math.round).join()},h=D.querySelector('.tsugi-head'),open=D.querySelector('[data-tsugi-talk=\"open\"]');const s=D.querySelector('#secondary'),q=s&&s.getBoundingClientRect();return [h?getComputedStyle(h).display:'none',open?open.localName+'#'+open.id+' '+R(open):'-','seen '+(open&&q?[.15,.4,.7].map(k=>open.contains(D.elementFromPoint(q.left+q.width*.4,Math.max(0,q.top)+120+(innerHeight-140)*k))?1:0).join(''):'-'),'owner '+R(D.querySelector('#owner #avatar'))+' '+R(D.querySelector('#owner #upload-info ytd-channel-name'))+' subs '+(D.querySelector('#owner-sub-count')?.getAttribute('data-tsugi-many')??'-'),'text '+(D.querySelector('ytd-comments')?.querySelectorAll('ytd-comment-thread-renderer').length??-1)+' '+(D.querySelector('ytd-watch-metadata #description')?.textContent.trim().length??-1)].join(' | ')"
                let middle = { (q: String) in "const e=document.querySelector('\(q)');if(!e)return null;const r=e.getBoundingClientRect();return [r.left+Math.min(60,r.width/2),r.top+r.height/2]" }
                var k = 0
                for (name, q) in [("about", ".tsugi-meta"), ("shut", ""), ("title", "ytd-watch-metadata #title h1"), ("shut", ""), ("talk", ".tsugi-door"), ("shut", ""), ("talk", ".tsugi-door")] {
                    k += 1
                    // The cross is in the corner of the sheet.
                    await point(k, q.isEmpty ? "const s=document.querySelector('#secondary').getBoundingClientRect();return [s.right-30,Math.max(0,s.top)+34]" : middle(q)); await wait(1.1)
                    tell("\(name) \(await ask(browser.tab, state))")
                }
                tell("gear " + (await ask(browser.tab, "const m=document.querySelector('.ytp-settings-menu');return m?[getComputedStyle(m).display,getComputedStyle(m).opacity]:null")))
                await go("https://www.youtube.com/results?search_query=python+full+course", 8)
                let list = await ask(browser.tab, "return [...document.querySelectorAll('ytd-video-renderer a#video-title')].slice(0,4).map(a=>new URL(a.href).searchParams.get('v'))")
                for id in (try? JSONDecoder().decode([String].self, from: Data(list.utf8))) ?? [] {
                    await go("https://www.youtube.com/watch?v=\(id)", 6)
                    let all = await browser.tab?.chapters(of: id) ?? []
                    tell("chapters \(all.count) first \((all.first?["at"] as? Double) ?? -1) pictures \(all.filter { ($0["pic"] as? String)?.isEmpty == false }.count) line " + (await ask(browser.tab, "const b=document.querySelector('ytd-watch-metadata #actions');return b?[...b.querySelectorAll('button')].filter(x=>x.offsetWidth).map(x=>Math.round(x.getBoundingClientRect().width)):null")))
                    if all.count > 1 { break }
                }
                tell("done"); return
            }
            await go("https://www.youtube.com/@YouTube/videos", 8); _ = await ask(browser.tab, "scrollTo(0,420);return 0"); await wait(2)
            await aim(1, 0); await follow("open", 9)
            tell("film \((browser.tab?.web as? PageView)?.film != nil)")
            if let t = browser.tab { Cinema.shared.go("small", t) }
            await follow("small", 4)
            tell("said \(Cinema.shared.said)")
            // Large and small over and over, as fast as it takes the keys.
            if show == "again", let t = browser.tab {
                for k in 0..<8 {
                    Cinema.shared.go("grow", t); await follow("grow \(k)", 1.7)
                    Cinema.shared.go("small", t); await follow("small \(k)", 1.7)
                }
                await follow("rest", 3)
            }
            await aim(2, 1); await follow("second", 9)
            await look(browser.tab, "second", "body", 260)
            tell("done"); return
        }
        if show == "acts" {
            // The row of buttons below a film: what changes it, and how often; and how YouTube's own page fills it.
            await go("https://www.youtube.com/watch?v=aqz-KE-bpKQ", 9)
            let row = "const row=document.querySelector('ytd-watch-metadata #actions');if(!row)return 'no row';const sig=()=>[...row.querySelectorAll('button')].filter(b=>b.offsetWidth).map(b=>Math.round(b.getBoundingClientRect().width)+(b.textContent.trim()?'t':'')+(b.hasAttribute('data-tsugi-word')?'w':'')).join(' ')+' | '+['#actions-inner','#menu','ytd-menu-renderer'].map(q=>Math.round(row.querySelector(q)?.getBoundingClientRect().width??-1))+' in '+Math.round(row.getBoundingClientRect().width);"
            for k in 0..<3 {
                tell("row \(k) " + (await ask(browser.tab, row + "const out=[];let was='',n=0;const t0=performance.now(),seen={};const o=new MutationObserver(l=>{for(const m of l){const k=m.type+' '+m.target.localName+(m.target.id?'#'+m.target.id:'')+' '+(m.attributeName??[...m.addedNodes].map(e=>e.localName??'text').join()+'/'+[...m.removedNodes].map(e=>e.localName??'text').join());seen[k]=(seen[k]??0)+1}});o.observe(row,{subtree:true,childList:true,attributes:true,characterData:true});while(performance.now()-t0<2500){const s=sig();if(s!==was){was=s;n++;if(out.length<14)out.push(Math.round(performance.now()-t0)+': '+s)}await new Promise(r=>requestAnimationFrame(r))}o.disconnect();return {n,out,seen}")))
                if k == 0 { _ = await ask(browser.tab, "document.querySelector('#movie_player')?.focus();return innerWidth") }
                await wait(2)
            }
            await look(browser.tab, "acts", "ytd-watch-metadata #actions", 200, hidden: true)
            tell("gear " + (await ask(browser.tab, "const p=document.querySelector('#movie_player');return p&&{pops:[...p.querySelectorAll('.ytp-popup')].map(e=>e.className+' '+getComputedStyle(e).display+' '+e.offsetHeight),gear:!!p.querySelector('.ytp-settings-button')}")))
            await read(browser.tab, "flexible", ["has-flexible-items", "flexibleItems", "lexibleMenu", "flexible-item-buttons"], rounds: 4, before: 900, after: 1600)
            tell("done"); return
        }
        if show == "code" {
            // Only what the test asks for: how YouTube's own page does a thing.
            await go("https://www.youtube.com/watch?v=aqz-KE-bpKQ", 7)
            for (k, w) in (UserDefaults.standard.string(forKey: "words") ?? "").split(separator: ";").enumerated() { await read(browser.tab, "asked-\(k)", [String(w)], rounds: 6, before: 900, after: 1100) }
            // What its sheets say of the parts that are to stand elsewhere, and how the comments come up.
            let rules = await ask(browser.tab, "const out=[];const walk=(l,m)=>{for(const r of l){if(r.cssRules?.length&&!r.selectorText){walk(r.cssRules,r.conditionText||m);continue}const t=r.cssText||'';if(/sticky-player|player-container|player-size|engagement-panel|bottom-sheet|topbar|pivot-bar|page-container|hide-header|shorts-lockup|ShortsLockup|sortsGrid|chip-cloud|ytm-app|fadein|player-controls-(top|middle|bottom|background)/i.test(r.selectorText||'')&&out.length<900)out.push((m?'@'+m+' ':'')+t.slice(0,600))}};for(const s of document.styleSheets){try{walk(s.cssRules,'')}catch(e){out.push('closed '+(s.href||'').slice(0,60))}}for(const s of document.adoptedStyleSheets)walk(s.cssRules,'');return out")
            try? ((try? JSONDecoder().decode([String].self, from: Data(rules.utf8))) ?? [rules]).joined(separator: "\n").write(toFile: shots + "code-rules.txt", atomically: true, encoding: .utf8)
            tell("comments " + (await ask(browser.tab, "const e=document.querySelector('ytm-comments-entry-point-header-renderer,[class*=\"ommentsEntryPoint\"],ytm-comments-entry-point-teaser-renderer,comments-entry-point-teaser-view-model');e?.scrollIntoView({block:'center'});(e?.querySelector('button,a,[role=button]')||e)?.click();return e?e.localName+'.'+e.className:null")))
            await wait(4); await look(browser.tab, "panel", "body", 420)
            tell("done"); return
        }
        if show == "count" {
            // Many single taps, and the page goes nowhere: how long after the finger is up does a click come, if at all?
            await go(list, 8); _ = await ask(browser.tab, ears); _ = await ask(browser.tab, "window.stay=true;return 0")
            for k in 0..<400 {
                if k % 6 == 0 { _ = await ask(browser.tab, "window.scrollTo(0,\(k % 4 * 330));return 0"); await wait(1.2) }
                _ = await ask(browser.tab, heard)
                let got = await ask(browser.tab, "const a=[...document.querySelectorAll('a[href*=\"/watch\"]')].map(a=>[a,a.getBoundingClientRect()]).filter(([a,r])=>r.width>120&&r.height>80&&r.top>56&&r.top+r.height*.5<innerHeight-90)[0];if(!a)return null;const r=a[1];return [r.left+scrollX+r.width*.4,r.top+scrollY+r.height*.5]")
                guard let p = try? JSONDecoder().decode([Double].self, from: Data(got.utf8)), p.count == 2, let s = browser.tab?.web?.scrollView else { tell("\(k) nothing"); await wait(0.5); continue }
                let at = s.convert(CGPoint(x: p[0] * s.zoomScale, y: p[1] * s.zoomScale), to: nil)
                try? "\(k) \(Int(at.x)) \(Int(at.y))".write(toFile: shots + "aim.txt", atomically: true, encoding: .utf8)
                let start = Date.now, done = shots + "tapped.txt"
                while Date.now < start + 30, (try? String(contentsOfFile: done, encoding: .utf8)).map({ $0.hasPrefix("\(k) ") }) != true { await wait(0.05) }
                await wait(1.1)
                tell("\(k) " + (await ask(browser.tab, "const p=window.probed.splice(0),at=s=>{const x=p.find(x=>x.includes(s));return x?parseInt(x):null},u=at('> touchend'),d=s=>{const x=at(s);return x===null||u===null?'-':x-u};return 'down '+d('> touchstart')+' move '+d('> mousemove')+' click '+(d('> click ')==='-'?'-':p.find(x=>x.includes('> click ')).includes('made')?'made '+d('> click '):d('> click '))+' n '+p.filter(x=>x.includes('> click')).length+' double '+d('> dblclick')")))
            }
            return
        }
        // Taps: the app says where, the test puts a finger there, and the app says what came of it.
        await go(list, 7)
        for k in 0..<60 {
            _ = await ask(browser.tab, ears); _ = await ask(browser.tab, "window.scrollTo(0,\(k % 4 * 330));return 0"); await wait(2.5); _ = await ask(browser.tab, heard)
            let got = await ask(browser.tab, "const a=[...document.querySelectorAll('a[href*=\"/watch\"]')].map(a=>[a,a.getBoundingClientRect()]).filter(([a,r])=>r.width>120&&r.height>80&&r.top>56&&r.top+r.height*.5<innerHeight-90)[0];if(!a)return null;const r=a[1];return [r.left+scrollX+r.width*.4,r.top+scrollY+r.height*.5]")
            guard let p = try? JSONDecoder().decode([Double].self, from: Data(got.utf8)), p.count == 2, let s = browser.tab?.web?.scrollView else { tell("\(k) nothing to tap \(got.prefix(60))"); await wait(1); continue }
            let at = s.convert(CGPoint(x: p[0] * s.zoomScale, y: p[1] * s.zoomScale), to: nil), tabs = browser.tabs.count
            try? "\(k) \(Int(at.x)) \(Int(at.y))".write(toFile: shots + "aim.txt", atomically: true, encoding: .utf8)
            let start = Date.now, done = shots + "tapped.txt"
            while Date.now < start + 30, (try? String(contentsOfFile: done, encoding: .utf8)).map({ $0.hasPrefix("\(k) ") }) != true { await wait(0.05) }
            let how = (try? String(contentsOfFile: done, encoding: .utf8)) ?? "-", began = Date.now
            var came = -1.0
            while Date.now < began + 9 { if browser.tab?.url?.path() == "/watch" { came = Date.now.timeIntervalSince(began); break }; await wait(0.05) }
            await wait(0.6)
            let ev = await ask(browser.tab, heard), now = browser.tab?.url?.path() ?? "-"
            tell("\(how) | came \(String(format: "%.2f", came)) at \(now) tabs \(browser.tabs.count - tabs) | \(ev)")
            while browser.tabs.count > tabs, let t = browser.tabs.last { browser.close(t) }
            if now == "/watch" { browser.tab?.web?.goBack(); await wait(3) }
            if browser.tab?.url?.path() != "/results" { await go(list, 6) }
        }
    }
}
#endif
