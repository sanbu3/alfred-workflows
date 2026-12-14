import SwiftUI
import AppKit

struct Countdown: Codable, Identifiable {
    var id = UUID()
    let name: String
    let duration: Int
    var end: Date?
    var remaining: Int
    var finished: Bool { end == nil && remaining == 0 }
    func seconds(_ now: Date) -> Int {
        end.map { max(0, Int(ceil($0.timeIntervalSince(now)))) } ?? remaining
    }
    mutating func restart() {
        remaining = duration
        end = Date().addingTimeInterval(Double(duration))
    }
}

func clock(_ seconds: Int) -> String {
    let tail = String(format: "%02d:%02d", seconds / 60 % 60, seconds % 60)
    return seconds >= 3600 ? "\(seconds / 3600):" + tail : tail
}

func parse(_ input: String) -> Countdown? {
    let pattern = #"^\s*(?:(\d{1,5})\s*(?:小时|时|h))?\s*(?:(\d{1,5})\s*(?:分钟|分|m))?\s*(?:(\d{1,5})\s*(?:秒钟|秒|s))?(.*)$"#
    guard let match = input.firstMatch(of: try! Regex(pattern).ignoresCase()) else { return nil }
    func part(_ i: Int) -> Int { Int(match[i].substring ?? "") ?? 0 }
    var seconds = part(1)*3600 + part(2)*60 + part(3)
    var label = String(match[4].substring ?? "").trimmingCharacters(in: .whitespaces)
    if (1...3).allSatisfy({ match[$0].substring == nil }) {
        let parts = label.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
        guard let first = parts.first, let minutes = Int(first), (1...10080).contains(minutes) else { return nil }
        seconds = minutes * 60
        label = parts.count == 2 ? String(parts[1]) : ""
    }
    guard (1...604800).contains(seconds) else { return nil }
    return Countdown(name: label.isEmpty ? "倒计时" : label, duration: seconds,
                     end: Date().addingTimeInterval(Double(seconds)), remaining: seconds)
}

final class AlarmWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 || event.keyCode == 36 { manager.dismiss() }
        else { super.keyDown(with: event) }
    }
}

struct AlarmView: View {
    let names: String
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.09, blue: 0.17), Color(red: 0.10, green: 0.20, blue: 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 24) {
                Image(systemName: "alarm.fill").font(.system(size: 72)).foregroundStyle(.orange)
                Text("时间到").font(.system(size: 84, weight: .bold))
                Text(names).font(.system(size: 32)).lineLimit(3).multilineTextAlignment(.center)
                Button { manager.dismiss() } label: {
                    Text("知道了").font(.title2.bold()).foregroundStyle(.black)
                        .padding(.horizontal, 52).padding(.vertical, 16).background(.orange, in: Capsule())
                }.buttonStyle(.plain).padding(.top, 24)
                Text("按 Esc 关闭").font(.title3).opacity(0.7)
            }.foregroundStyle(.white).padding(36)
        }.ignoresSafeArea()
    }
}

final class Manager: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var tasks: [Countdown] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(tasks) { UserDefaults.standard.set(data, forKey: "tasks") }
        }
    }
    var windows: [AlarmWindow] = []
    var status: NSStatusItem!
    var pending: [Countdown] = []
    var invalid = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let data = UserDefaults.standard.data(forKey: "tasks"),
           let saved = try? JSONDecoder().decode([Countdown].self, from: data) { tasks = saved }
        tasks += pending
        pending.removeAll()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "随手计时")
        status.button?.imagePosition = .imageLeading
        status.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        tick()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        for path in filenames {
            let url = URL(fileURLWithPath: path)
            guard url.deletingLastPathComponent().resolvingSymlinksInPath().path == FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path,
                  url.lastPathComponent.range(of: #"^remtimer\.[0-9A-Fa-f-]{36}\.timerinput$"#, options: .regularExpression) != nil,
                  let text = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
            try? FileManager.default.removeItem(atPath: path)
            guard let task = parse(text) else { invalid = true; continue }
            invalid = false
            if status == nil { pending.append(task) } else { tasks.append(task); tick() }
        }
        sender.reply(toOpenOrPrint: .success)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if tasks.isEmpty { menu.addItem(withTitle: "输入 timer 25 开始计时", action: nil, keyEquivalent: "") }
        for task in tasks {
            menu.addItem(withTitle: task.name + "  " + clock(task.seconds(Date())), action: nil, keyEquivalent: "")
            if !task.finished {
                let toggle = menu.addItem(withTitle: task.end == nil ? "继续" : "暂停", action: #selector(toggle(_:)), keyEquivalent: "")
                toggle.target = self
                toggle.representedObject = task.id
            }
            let stop = menu.addItem(withTitle: "取消计时", action: #selector(cancel(_:)), keyEquivalent: "")
            stop.target = self
            stop.representedObject = task.id
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: "退出随手计时", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
    @objc func toggle(_ item: NSMenuItem) {
        guard let i = tasks.firstIndex(where: { $0.id == item.representedObject as? UUID }) else { return }
        var task = tasks[i]
        if task.end == nil { task.end = Date().addingTimeInterval(Double(task.remaining)) }
        else { task.remaining = max(1,task.seconds(Date())); task.end = nil }
        tasks[i] = task
        tick()
    }
    @objc func cancel(_ item: NSMenuItem) {
        tasks.removeAll { $0.id == item.representedObject as? UUID }
        tick()
    }
    func tick() {
        let now = Date()
        var expired = false
        for i in tasks.indices where tasks[i].end.map({ $0 <= now }) == true {
            tasks[i].remaining = 0
            tasks[i].end = nil
            expired = true
        }
        let next = tasks.filter { $0.end != nil }.map { $0.seconds(now) }.min()
        status.button?.title = invalid ? " 请输入时长" : next.map { " " + clock($0) } ?? (tasks.isEmpty ? "" : " 暂停")
        if expired || (windows.isEmpty && tasks.contains(where: { $0.finished })) {
            present()
            NSSound(named: "Glass")?.play()
        }
    }
    func present() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        let names = tasks.filter { $0.finished }.map { $0.name + " · " + clock($0.duration) }.joined(separator: "    ")
        NSApp.activate(ignoringOtherApps: true)
        for screen in NSScreen.screens {
            let w = AlarmWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.contentView = NSHostingView(rootView: AlarmView(names: names))
            w.setFrame(screen.frame, display: true)
            w.makeKeyAndOrderFront(nil)
            windows.append(w)
        }
    }
    func dismiss() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        tasks.removeAll { $0.finished }
        NSApp.hide(nil)
        tick()
    }
}
let app = NSApplication.shared
let manager = Manager()
app.delegate = manager
app.setActivationPolicy(.accessory)
app.run()
