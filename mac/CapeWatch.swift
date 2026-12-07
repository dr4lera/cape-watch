import AppKit
import SwiftUI
import UserNotifications
import ServiceManagement

struct Story: Codable, Identifiable {
    let id: String
    let title: String
    let detail: String
    let url: URL
    let date: Date
    let source: String
    let kind: String
    var deadline: Date? = nil
    var eligibleForAlert: Bool { kind != "Wave" }
}

enum Feeds {
    static let community = URL(string: "https://mcindex.gg/capes/news")!
    static let official = URL(string: "https://www.minecraft.net/sitemap.xml")!
    static let videos = URL(string: "https://www.youtube.com/feeds/videos.xml?channel_id=UC1sELGmy5jp5fQUugmuYlXQ")!
    static let guide = URL(string: "https://www.minecraft.net/en-us/article/minecraft-dungeons-ii-capes-promos")!
    static let formatter = ISO8601DateFormatter()
    static func date(_ value: String) -> Date? {
        let precise = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return precise.date(from: value) ?? formatter.date(from: value)
    }
    static let starter: [Story] = [
        Story(id:"guide:snow",title:"Snow Golem Cape",detail:"Redeem ALWAYSFROSTY in Minecraft Dungeons II using the Microsoft account you use for Java Edition. The cape is added to Minecraft automatically.",url:guide,date:date("2026-12-01T00:00:00Z")!,source:"Minecraft",kind:"How to claim",deadline:date("2027-01-01T08:00:00Z")),
        Story(id:"guide:hero",title:"Hero Cape",detail:"Play the original Minecraft Dungeons, then sign in to Minecraft Dungeons II and Java Edition with the same Microsoft account.",url:guide,date:date("2026-09-29T00:00:00Z")!,source:"Minecraft",kind:"How to claim",deadline:date("2027-01-01T08:00:00Z"))
    ]
    static func matches(_ pattern: String, _ text: String) -> [[String]] {
        guard let rx = try? NSRegularExpression(pattern:pattern,options:[.caseInsensitive,.dotMatchesLineSeparators]) else { return [] }
        return rx.matches(in:text,range:NSRange(text.startIndex...,in:text)).map { match in
            (0..<match.numberOfRanges).map { index in
                Range(match.range(at:index),in:text).map { String(text[$0]) } ?? ""
            }
        }
    }
    static func clean(_ input: String) -> String {
        var value = input.replacingOccurrences(of:"<[^>]*>",with:"",options:.regularExpression)
        for (entity, replacement) in [("&quot;","\""),("&#x27;","'"),("&#39;","'"),("&lt;","<"),("&gt;",">"),("&amp;","&")] {
            value = value.replacingOccurrences(of:entity,with:replacement)
        }
        return value.replacingOccurrences(of:"\\s+",with:" ",options:.regularExpression).trimmingCharacters(in:.whitespacesAndNewlines)
    }
    static func parseCommunity(_ html: String) -> [Story] {
        matches(#"<li class="cn-item" data-kind="([^"]+)">(.*?)</li>"#,html).compactMap { row in
            let content = row[2]
            guard let edition = matches(#"data-edition="([^"]+)""#,content).first?[1],
                  ["java","both"].contains(edition),
                  let title = matches(#"<h2[^>]*>(.*?)</h2>"#,content).first.map({ clean($0[1]) }),
                  let stamp = matches(#"<time datetime="([^"]+)""#,content).first?[1],
                  let published = date(stamp) else { return nil }
            let body = matches(#"<p class="cn-(?:body|how)">(.*?)</p>"#,content).map { clean($0[1]) }.joined(separator:"\n\n")
            let links = matches(#"href="([^"]+)""#,content).compactMap { URL(string:clean($0[1]),relativeTo:community)?.absoluteURL }
            let original = links.first { $0.scheme == "https" && $0.host != community.host }
            let url = original ?? links.first { $0.scheme == "https" } ?? community
            let label = original?.host?.hasSuffix("minecraft.net") == true ? "Minecraft via mcindex" :
                        (["x.com","twitter.com","www.x.com","www.twitter.com"].contains(original?.host ?? "") ? "X via mcindex" : "mcindex")
            let kind = row[1] == "wave" ? "Wave" : row[1].capitalized
            return Story(id:"community:\(row[1]):\(url.absoluteString):\(title):\(kind == "Wave" ? stamp : "")",title:title,detail:body,url:url,date:published,source:label,kind:kind)
        }
    }
    static func parseOfficial(_ xml: String) -> [Story] {
        matches(#"<url(?:\s[^>]*)?>(.*?)</url>"#,xml).compactMap { node in
            guard let raw = matches(#"<loc>([^<]+)</loc>"#,node[1]).first?[1],
                  let url = URL(string:clean(raw)),
                  ["www.minecraft.net","minecraft.net"].contains(url.host ?? ""),
                  url.scheme == "https", url.path.hasPrefix("/en-us/article/"),
                  matches(#"(?:^|-)capes?(?:-|$)"#,url.lastPathComponent).count > 0 else { return nil }
            let changed = matches(#"<lastmod>([^<]+)</lastmod>"#,node[1]).first?[1]
            let title = url.lastPathComponent.replacingOccurrences(of:"-",with:" ").capitalized
            return Story(id:"official:"+url.absoluteString,title:title,detail:"Open Minecraft’s announcement for eligibility and redemption instructions.",url:url,date:changed.flatMap { date($0) ?? date($0+"T00:00:00Z") } ?? .distantPast,source:"Minecraft",kind:"Announcement")
        }
    }
    static func parseVideos(_ xml: String) -> [Story] {
        matches(#"<entry>(.*?)</entry>"#,xml).compactMap { entry in
            let content = entry[1]
            guard let title = matches(#"<title>(.*?)</title>"#,content).first.map({ clean($0[1]) }),
                  let identifier = matches(#"<yt:videoId>([A-Za-z0-9_-]{11})</yt:videoId>"#,content).first?[1],
                  let stamp = matches(#"<published>(.*?)</published>"#,content).first?[1],
                  let published = date(stamp),
                  !matches(#"\bcapes?\b"#,title).isEmpty else { return nil }
            return Story(id:"video:"+identifier,title:title,detail:"Open the official Minecraft video for details.",url:URL(string:"https://www.youtube.com/watch?v="+identifier)!,date:published,source:"Minecraft on YouTube",kind:"Announcement")
        }
    }
    static func get(_ url: URL) async throws -> String {
        var request = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:25)
        request.setValue("CapeWatch/1.0 (macOS)",forHTTPHeaderField:"User-Agent")
        let (data,response) = try await URLSession.shared.data(for:request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              data.count < 15_000_000, let content = String(data:data,encoding:.utf8) else { throw URLError(.badServerResponse) }
        return content
    }
}

@MainActor final class Tracker: ObservableObject {
    @Published var entries: [Story]
    @Published var status = "Waiting for first check"
    @Published var refreshing = false
    @Published var alerts = UserDefaults.standard.object(forKey:"alerts") as? Bool ?? true
    @Published var login = SMAppService.mainApp.status == .enabled
    private let defaults = UserDefaults.standard
    init() {
        entries = defaults.data(forKey:"entries").flatMap { try? JSONDecoder().decode([Story].self,from:$0) } ?? []
    }
    func setLogin(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            login = SMAppService.mainApp.status == .enabled
            if value && !login { status = "Approve Cape Watch in Login Items" }
        } catch { status = error.localizedDescription }
    }
    func setAlerts(_ value: Bool) {
        alerts = value
        defaults.set(value,forKey:"alerts")
        if value { Task { await permission() } }
    }
    func permission() async {
        do {
            if !(try await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound])) {
                status = "Enable Cape Watch in System Settings → Notifications"
            }
        } catch { status = error.localizedDescription }
    }
    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        async let community = try? Feeds.get(Feeds.community)
        async let official = try? Feeds.get(Feeds.official)
        async let videos = try? Feeds.get(Feeds.videos)
        let (communityHTML, officialXML, videoXML) = await (community, official, videos)
        let feeds = [("Community",communityHTML.map(Feeds.parseCommunity) ?? []),("Minecraft",officialXML.map(Feeds.parseOfficial) ?? []),("YouTube",videoXML.map(Feeds.parseVideos) ?? [])]
        var saved = Dictionary(entries.map { ($0.id,$0) },uniquingKeysWith:{ a,_ in a })
        var seen = Set(defaults.stringArray(forKey:"seen") ?? [])
        var initialized = Set(defaults.stringArray(forKey:"initialized") ?? [])
        var notices: [Story] = []
        for (name,items) in feeds where !items.isEmpty {
            for item in items {
                if initialized.contains(name), !seen.contains(item.id), item.eligibleForAlert { notices.append(item) }
                seen.insert(item.id)
                saved[item.id] = item
            }
            initialized.insert(name)
        }
        entries = Array(saved.values.sorted { $0.date > $1.date }.prefix(100))
        defaults.set(try? JSONEncoder().encode(entries),forKey:"entries")
        defaults.set(Array(seen).sorted(),forKey:"seen")
        defaults.set(Array(initialized),forKey:"initialized")
        let online = feeds.filter { !$0.1.isEmpty }.map(\.0)
        status = online.isEmpty ? "Feeds unavailable · showing saved items" : online.joined(separator:" + ")+" checked at "+Date.now.formatted(date:.omitted,time:.shortened)
        if alerts {
            var sent = Set<URL>()
            for story in notices.sorted(by:{$0.date > $1.date}) where sent.insert(story.url).inserted {
                let content = UNMutableNotificationContent()
                content.title = story.title
                content.body = story.source + " · click to open the source"
                content.sound = .default
                content.userInfo = ["source":story.url.absoluteString]
                try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:story.id,content:content,trigger:nil))
                if sent.count == 4 { break }
            }
        }
    }
}

struct Dashboard: View {
    @ObservedObject var tracker: Tracker
    @State private var tab = "Claim guides"
    let ink = Color(red:0.07,green:0.11,blue:0.19)
    var stories: [Story] { tab == "Claim guides" ? Feeds.starter : tracker.entries.filter { tab == "Activity" || $0.kind != "Wave" } }
    var body: some View {
        ZStack {
            LinearGradient(colors:[ink,Color(red:0.12,green:0.20,blue:0.37),Color(red:0.10,green:0.12,blue:0.25)],startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea()
            VStack(alignment:.leading,spacing:18) {
                HStack(spacing:14) {
                    Image(systemName:"flag.pattern.checkered").font(.title2.weight(.semibold)).frame(width:48,height:48).glassEffect(.regular.tint(.cyan.opacity(0.27)),in:.rect(cornerRadius:15))
                    VStack(alignment:.leading,spacing:4) {
                        Text("Cape Watch").font(.system(size:31,weight:.bold,design:.rounded))
                        Text("Minecraft Java Edition").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { Task { await tracker.refresh() } } label: {
                        Label(tracker.refreshing ? "Checking…" : "Refresh",systemImage:"arrow.clockwise")
                    }.buttonStyle(.glass).disabled(tracker.refreshing).help("Cape Watch checks automatically every 3 hours.")
                }
                Picker("View",selection:$tab) {
                    ForEach(["Claim guides","News","Activity"],id:\.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth:330)
                ScrollView {
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:260),spacing:12)],spacing:12) {
                        ForEach(stories) { story in card(story) }
                    }
                    if stories.isEmpty { ContentUnavailableView("No updates yet",systemImage:"tray",description:Text("Refresh to check the cape feeds.")) }
                }
                Divider().opacity(0.5)
                HStack {
                    Text(tracker.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    Spacer()
                    Toggle("Alerts",isOn:Binding(get:{tracker.alerts},set:tracker.setAlerts)).toggleStyle(.switch).controlSize(.small)
                    Toggle("Open at login",isOn:Binding(get:{tracker.login},set:tracker.setLogin)).toggleStyle(.switch).controlSize(.small)
                }
            }.padding(25)
        }.preferredColorScheme(.dark).frame(minWidth:620,minHeight:460)
    }
    func card(_ story: Story) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Image(systemName:story.deadline == nil ? "newspaper" : "flag.fill").foregroundStyle(.mint)
                Text(story.kind.uppercased()).font(.caption2.weight(.bold)).tracking(1.2).foregroundStyle(.mint)
                Spacer()
                Text(story.source).font(.caption2).foregroundStyle(.secondary)
            }
            Text(story.title).font(.headline)
            Text(story.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true).lineLimit(5)
            if let deadline = story.deadline {
                Text(Date.now >= deadline ? "Claim window ended" : "Claim by December 31, 2026")
                    .font(.caption.weight(.semibold)).foregroundStyle(.yellow)
            }
            Spacer(minLength:0)
            Link(destination:story.url) { Label("Open source",systemImage:"arrow.up.right") }.font(.callout.weight(.semibold))
        }.padding(16).frame(maxWidth:.infinity,minHeight:175,alignment:.topLeading)
        .background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:18))
        .overlay { RoundedRectangle(cornerRadius:18).strokeBorder(.white.opacity(0.15)) }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let tracker = Tracker()
    var item: NSStatusItem!
    private var statusMenu: NSMenu!
    var window: NSWindow?
    var timer: Timer?
    private let checkInterval: TimeInterval = 3 * 60 * 60
    private var lastCheck = Date.distantPast
    private var wakeObserver: NSObjectProtocol?
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        if let url = Bundle.main.url(forResource:"CapeWatch",withExtension:"icns"),
           let icon = NSImage(contentsOf:url) {
            icon.size = NSSize(width:19,height:19)
            item.button?.image = icon
        }
        item.button?.toolTip = "Open Cape Watch"
        item.button?.setAccessibilityLabel("Open Cape Watch")
        item.button?.target = self
        item.button?.action = #selector(statusClick)
        item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        let menu = NSMenu()
        menu.addItem(withTitle:"Open Cape Watch",action:#selector(show),keyEquivalent:"")
        menu.addItem(withTitle:"Refresh capes",action:#selector(refresh),keyEquivalent:"")
        menu.addItem(withTitle:"Send test alert",action:#selector(testAlert),keyEquivalent:"")
        menu.addItem(.separator())
        menu.addItem(withTitle:"Quit Cape Watch",action:#selector(quit),keyEquivalent:"q")
        menu.items.forEach { $0.target = self }
        statusMenu = menu
        timer = Timer.scheduledTimer(withTimeInterval:60,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.refreshIfDue() }
        }
        timer?.tolerance = 15
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName:NSWorkspace.didWakeNotification,object:nil,queue:.main
        ) { [weak self] _ in
            Task { @MainActor in self?.refreshIfDue() }
        }
        if !UserDefaults.standard.bool(forKey:"hasLaunched") {
            UserDefaults.standard.set(true,forKey:"hasLaunched")
            show()
            Task { await tracker.permission() }
        }
        refresh()
    }
    @objc private func statusClick() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            guard let button = item.button else { return }
            statusMenu.popUp(positioning:nil,at:NSPoint(x:0,y:button.bounds.minY),in:button)
        } else {
            show()
        }
    }
    @objc func testAlert() {
        Task {
            await tracker.permission()
            let content = UNMutableNotificationContent()
            content.title = "Cape Watch is ready"
            content.body = "Click to open the official Minecraft cape guide."
            content.userInfo = ["source":Feeds.guide.absoluteString]
            do {
                try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:"cape-watch-test",content:content,trigger:nil))
            } catch { tracker.status = error.localizedDescription; show() }
        }
    }
    private func refreshIfDue() {
        if Date.now.timeIntervalSince(lastCheck) >= checkInterval { refresh() }
    }
    @objc func refresh() {
        guard !tracker.refreshing else { return }
        lastCheck = .now
        Task { await tracker.refresh() }
    }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func show() {
        if window == nil {
            let panel = NSWindow(contentRect:NSRect(x:0,y:0,width:740,height:540),styleMask:[.titled,.closable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
            panel.isReleasedWhenClosed = false
            panel.title = "Cape Watch"
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.contentViewController = NSHostingController(rootView:Dashboard(tracker:tracker).padding(.top,14))
            panel.center()
            window = panel
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner,.list,.sound]
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let raw = info["source"] as? String, let url = URL(string:raw), url.scheme == "https" else { return }
        await MainActor.run { _ = NSWorkspace.shared.open(url) }
    }
}

@main struct CapeWatch {
    @MainActor static func main() {
        let args = CommandLine.arguments
        if args.count == 3 && args[1] == "--test-feed" {
            do {
                let html = try String(contentsOfFile:args[2],encoding:.utf8)
                let entries = Feeds.parseCommunity(html)
                precondition(entries.contains { $0.title.contains("Snow Golem") && $0.detail.contains("ALWAYSFROSTY") && $0.url.host == "www.minecraft.net" })
                precondition(entries.contains { !$0.eligibleForAlert })
                let xml = "<urlset><url><loc>https://www.minecraft.net/en-us/article/a-cape-drop</loc><lastmod>2026-12-07</lastmod></url></urlset>"
                precondition(Feeds.parseOfficial(xml).count == 1)
                print("Verified \(entries.count) Java-compatible items, source URLs, and alert eligibility.")
            } catch { fatalError(error.localizedDescription) }
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
