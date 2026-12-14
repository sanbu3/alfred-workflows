import EventKit
import Foundation

let store = EKEventStore()
let calendar = Calendar(identifier: .gregorian)
let now = Date()
let today = calendar.startOfDay(for: now)
let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
let args = Array(CommandLine.arguments.dropFirst())

struct Failure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
struct Draft: Codable {
    var title: String
    var list: String?
    var offset: Int?
    var hour: Int?
    var minute: Int?
    var url: String?
}
struct Action: Codable {
    var kind: String
    var id: String? = nil
    var draft: Draft? = nil
}
func match(_ pattern: String, _ input: String) -> NSTextCheckingResult? {
    try? NSRegularExpression(pattern: pattern).firstMatch(in: input, range: NSRange(input.startIndex..., in: input))
}
func parse(_ input: String) throws -> Draft {
    var title = input.trimmingCharacters(in: .whitespacesAndNewlines)
    var draft = Draft(title: title)
    if let result = match(#"(?:^|\s)@([^@]+)$"#, title), let range = Range(result.range, in: title),
       let name = Range(result.range(at: 1), in: title) {
        draft.list = title[name].trimmingCharacters(in: .whitespaces)
        title.removeSubrange(range)
    }
    let deadline = #"^(?:在\s*)?(?:([0-9]{1,2})\s*月\s*)?([0-9]{1,2})\s*[号日]\s*(?:之|以)?前[，,、：:\s]*"#
    if let result = match(deadline, title),
       let prefix = Range(result.range, in: title),
       let digits = Range(result.range(at: 2), in: title) {
        var target = DateComponents()
        target.day = Int(title[digits])
        if let month = Range(result.range(at: 1), in: title) {
            target.month = Int(title[month])
        }
        guard let day = target.day, (1...31).contains(day),
              (1...12).contains(target.month ?? 1),
              let boundary = calendar.nextDate(after: today.addingTimeInterval(-1),
                                               matching: target, matchingPolicy: .strict),
              let days = calendar.dateComponents([.day], from: today, to: boundary).day else {
            throw Failure(message: "请检查截止日期，例如 17 号前交报告")
        }
        draft.offset = days - 1
        title.removeSubrange(prefix)
    } else if let result = match(#"^([0-9]{4}-[0-9]{2}-[0-9]{2}(?: [0-9]{2}:[0-9]{2})?)(?:\s+|$)"#, title),
       let stamp = Range(result.range(at: 1), in: title), let prefix = Range(result.range, in: title) {
        let value = String(title[stamp])
        guard let date = validStamp(value) else { throw Failure(message: "日期或时间无效") }
        draft.offset = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day
        if value.contains(":") {
            draft.hour = calendar.component(.hour, from: date)
            draft.minute = calendar.component(.minute, from: date)
        }
        title.removeSubrange(prefix)
    } else if let result = match(#"^(今天|明天|后天)(?:\s*([0-9]{1,2})[:：]([0-9]{2}))?\s*"#, title),
       let range = Range(result.range, in: title), let day = Range(result.range(at: 1), in: title) {
        draft.offset = ["今天": 0, "明天": 1, "后天": 2][String(title[day])]
        if let h = Range(result.range(at: 2), in: title), let m = Range(result.range(at: 3), in: title) {
            draft.hour = Int(title[h])
            draft.minute = Int(title[m])
            guard (0...23).contains(draft.hour ?? -1), (0...59).contains(draft.minute ?? -1) else {
                throw Failure(message: "请输入有效时间，例如 明天15:00")
            }
        } else if match(#"^[0-9]"#, String(title[range.upperBound...])) != nil {
            throw Failure(message: "请用 HH:mm 输入时间，例如 明天15:00")
        }
        title.removeSubrange(range)
    }
    draft.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    return draft
}
func listLabel(_ list: EKCalendar) -> String {
    "\(list.title)（\(list.source.title) · \(list.calendarIdentifier.suffix(8))）"
}
func openView(_ query: String) throws {
    var url = URLComponents()
    url.scheme = "alfred"
    url.host = "runtrigger"
    url.path = "/local.wang.alfred.reminders/show/"
    let safe = CharacterSet.alphanumerics.intersection(CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")).union(CharacterSet(charactersIn: "-._~"))
    url.percentEncodedQuery = "argument=" + (query.addingPercentEncoding(withAllowedCharacters: safe) ?? "")
    if let link = url.url { _ = try run("/usr/bin/open", [link.absoluteString]) }
}
func packet(_ action: Action) -> String {
    (try? JSONEncoder().encode(action).base64EncodedString()) ?? ""
}
func item(_ title: String, _ subtitle: String, action: Action? = nil, autocomplete: String? = nil) -> [String: Any] {
    var result: [String: Any] = ["title": title, "subtitle": subtitle, "valid": action != nil, "icon": ["path": "icon.png"]]
    if let action { result["arg"] = packet(action) }
    result["mods"] = ["cmd": ["valid": false], "alt": ["valid": false]]
    if let autocomplete { result["autocomplete"] = autocomplete }
    return result
}
func emit(_ items: [[String: Any]]) {
    if let data = try? JSONSerialization.data(withJSONObject: ["items": items]) {
        print(String(decoding: data, as: UTF8.self))
    }
}
func run(_ path: String, _ arguments: [String]) throws -> String {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.standardOutput = output
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw Failure(message: "操作未完成，请检查自动化权限或目标 App。") }
    return String(decoding: data, as: UTF8.self)
}
func safariDraft(_ text: String) throws -> Draft {
    let source = """
    if application id "com.apple.Safari" is not running then error "Safari not running"
    tell application id "com.apple.Safari"
        if (count of windows) is 0 then error "No Safari window"
        set pageTab to current tab of front window
        return (URL of pageTab) & linefeed & (name of pageTab)
    end tell
    """
    let output = try run("/usr/bin/osascript", ["-e", source])
    let parts = output.split(separator: "\n", maxSplits: 1)
    guard parts.count == 2, let url = URL(string: String(parts[0])),
          ["http", "https"].contains(url.scheme ?? "") else {
        throw Failure(message: "请先在 Safari 打开一个网页。")
    }
    var draft = try parse(text)
    if draft.title.isEmpty { draft.title = parts[1].trimmingCharacters(in: .whitespacesAndNewlines) }
    draft.url = url.absoluteString
    return draft
}
func destination(_ name: String?) throws -> EKCalendar {
    if let name {
        let matches = store.calendars(for: .reminder).filter {
            $0.allowsContentModifications && $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
        guard matches.count == 1, let list = matches.first else {
            throw Failure(message: matches.isEmpty ? "找不到可写清单 @\(name)。请改用已有清单，或删除 @清单。" : "存在同名清单 @\(name)，请先在提醒事项里区分名称。")
        }
        return list
    }
    guard let list = store.defaultCalendarForNewReminders() else {
        throw Failure(message: "请先在提醒事项中设置默认清单。")
    }
    return list
}
func formatted(_ date: Date, timed: Bool) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = timed ? "M月d日 HH:mm" : "M月d日 全天"
    return formatter.string(from: date)
}
func dueLabel(_ reminder: EKReminder) -> String {
    guard let components = reminder.dueDateComponents, let date = components.date else { return "无日期" }
    return formatted(date, timed: components.hour != nil)
}
@MainActor
func show(_ query: String) async throws {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if query == "帮助" {
        emit([item("直接创建", "rem + 明天15:00 交报告 @科研", autocomplete: "rem + "),
              item("按标题或备注搜索", "rem 查 论文 · 输入 rem 已完成 可恢复任务", autocomplete: "rem 查 "),
              item("白话识别", "rem ai 下周五下午三点提醒我开会", autocomplete: "rem ai ")])
        return
    }
    let home = item("随手记", "输入内容搜索或新建 · 例如 rem 明天15:00 开会", action: Action(kind: "browse", id: "+ "), autocomplete: "rem + ")
    if query.isEmpty && ProcessInfo.processInfo.environment["rem_home"] != "today" {
        emit([home])
        return
    }
    let auth = EKEventStore.authorizationStatus(for: .reminder)
    guard auth == .fullAccess else {
        let message = auth == .notDetermined ? "回车后在系统弹窗中允许访问" : "在系统设置 → 隐私与安全性 → 提醒事项中允许访问"
        emit([item("授权访问提醒事项", message, action: Action(kind: "authorize"))])
        return
    }
    let aiOnly = query.lowercased().hasPrefix("ai ") || query.lowercased() == "ai"
    let phrase = aiOnly ? String(query.dropFirst(3)) : query
    let aiRow = item("AI 识别 · DeepSeek", "回车仅发送这句话，识别后可修改", action: Action(kind: "ai", id: phrase))
    if aiOnly {
        emit(phrase.isEmpty ? [item("用一句话描述任务", "例如 下周五下午三点提醒我开会", autocomplete: "rem ai ")] : [aiRow])
        return
    }
    let completed = query == "已完成" || query.hasPrefix("已完成 ")
    let searching = query == "查" || query.hasPrefix("查 ")
    let keyword = completed ? String(query.dropFirst(4)) : searching ? String(query.dropFirst(2)) : query
    let listMode = ["清单", "lists"].contains(query.lowercased()) || query.hasPrefix("@")
    let listQuery = query.hasPrefix("@") ? String(query.dropFirst()) : ""
    let lists = listMode ? store.calendars(for: .reminder).sorted {
        $0.title.localizedStandardCompare($1.title) == .orderedAscending
    } : []
    let matchingLists = lists.filter { list in
        listQuery.isEmpty || list.title.localizedStandardContains(listQuery) || listLabel(list) == listQuery
    }
    let exactLists = matchingLists.filter { $0.title == listQuery || listLabel($0) == listQuery }
    let selectedList = exactLists.count == 1 ? exactLists.first : nil
    if listMode && selectedList == nil {
        let rows = matchingLists.map { list in
            let unique = lists.filter { $0.title == list.title }.count == 1
            let target = "@" + (unique ? list.title : listLabel(list))
            return item(list.title, "\(list.source.title) · 回车查看未完成事项",
                        action: Action(kind: "browse", id: target), autocomplete: "rem " + target)
        }
        emit(rows.isEmpty ? [item("没有匹配的清单", "输入 rem 清单 查看所有清单")] : rows)
        return
    }

    let creating = query.hasPrefix("+") || query.hasPrefix("新建 ") || query == "新建"
    let text = creating ? String(query.dropFirst(query.hasPrefix("+") ? 1 : 2)).trimmingCharacters(in: .whitespaces) : query
    if creating && text.isEmpty {
        emit([item("输入提醒内容", "例如 + 明天15:00 交报告 @科研", autocomplete: "rem + ")])
        return
    }
    let pageMode = query == "网页" || query.hasPrefix("网页 ")
    let normal = completed || searching || listMode || ["", "今天", "本周", "逾期", "明天", "全部"].contains(query)
    var rows: [[String: Any]] = []
    if let selectedList {
        rows.append(item("返回清单", "\(selectedList.title) · 回车切换清单", action: Action(kind: "browse", id: "清单"), autocomplete: "rem 清单"))
    } else if !normal {
        do {
            let draft = try pageMode ? safariDraft(String(query.dropFirst(2))) : parse(text)
            if !draft.title.isEmpty {
                let list = try destination(draft.list)
                let dateLabel = draft.offset.map { stampFormatter(false).string(from: calendar.date(byAdding: .day, value: $0, to: today) ?? today) } ?? "无日期"
                let time = draft.hour.map { String(format: " %02d:%02d", $0, draft.minute ?? 0) } ?? ""
                let link = draft.url.map { " · \($0)" } ?? ""
                rows.append(item("新建：\(draft.title)", "\(list.title) · \(dateLabel)\(time)\(link)", action: Action(kind: "create", id: list.calendarIdentifier, draft: draft)))
            }
        } catch {
            rows.append(item("无法预览新提醒", error.localizedDescription))
        }
    }
    if rows.isEmpty && !normal {
        rows.append(item("请补充任务内容", "例如 明天15:00 交报告"))
    }
    if !pageMode && !creating {
        let preview = rows
        if !normal { rows.removeAll() }
        let weekEnd = calendar.dateInterval(of: .weekOfYear, for: today)?.end ?? tomorrow
        let mondayCalendar: Calendar = {
            var value = calendar
            value.firstWeekday = 2
            return value
        }()
        let end = mondayCalendar.dateInterval(of: .weekOfYear, for: today)?.end ?? weekEnd
        let eventStore = store
        let predicate = completed
            ? eventStore.predicateForCompletedReminders(withCompletionDateStarting: nil, ending: nil, calendars: nil)
            : eventStore.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: selectedList.map { [$0] })
        let reminders: [EKReminder] = await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { continuation.resume(returning: $0 ?? []) }
        }
        let filtered = reminders.filter { reminder in
            if completed || searching {
                return keyword.isEmpty || [reminder.title ?? "", reminder.notes ?? ""].contains { $0.localizedStandardContains(keyword) }
            }
            if selectedList != nil { return true }
            let date = reminder.dueDateComponents?.date
            switch query {
            case "", "今天": return date.map { $0 < tomorrow } ?? false
            case "全部": return true
            case "明天": return date.map { calendar.isDate($0, inSameDayAs: tomorrow) } ?? false
            case "本周": return date.map { $0 >= today && $0 < end } ?? false
            case "逾期": return date.map { $0 < today } ?? false
            default: return [reminder.title ?? "", reminder.notes ?? "", reminder.calendar.title].contains { $0.localizedStandardContains(query) }
            }
        }.sorted {
            if completed { return ($0.completionDate ?? .distantPast) > ($1.completionDate ?? .distantPast) }
            let a = $0.dueDateComponents?.date ?? .distantFuture
            let b = $1.dueDateComponents?.date ?? .distantFuture
            return a == b ? ($0.title ?? "") < ($1.title ?? "") : a < b
        }
        for reminder in filtered.prefix(60) {
            let id = reminder.calendarItemIdentifier
            var row = item(reminder.title ?? "未命名提醒", "\(reminder.calendar.title) · \(dueLabel(reminder))", action: Action(kind: "detail", id: id))
            let hint = completed ? "↩ 编辑 · ⌘↩ 恢复" : "↩ 编辑 · ⌘↩ 完成 · ⌥↩ 明天"
            if reminder.calendar.allowsContentModifications {
                row["subtitle"] = "\(reminder.calendar.title) · \(dueLabel(reminder)) · \(hint)"
                row["mods"] = [
                    "cmd": ["valid": true, "arg": packet(Action(kind: completed ? "restore" : "complete", id: id)), "subtitle": completed ? "恢复为未完成" : "标为完成"],
                    "alt": ["valid": !completed, "arg": packet(Action(kind: "postpone", id: id)), "subtitle": "改到明天"]
                ]
            }
            row["variables"] = ["reminder_query": query]
            rows.append(row)
        }
        if !normal {
            let conversational = query.contains("提醒我") || query.hasPrefix("帮我")
            if conversational {
                rows.insert(aiRow, at: 0)
            } else {
                rows += preview
            }
        }
        if filtered.isEmpty && normal && !query.isEmpty {
            rows.append(item("没有匹配的提醒", "输入任务名可搜索或新建"))
        }
    }
    if query.isEmpty {
        emit(rows.isEmpty ? [home] : rows)
    } else {
        emit(rows)
    }
}
func dialog(_ title: String, _ body: String, link: URL? = nil) throws {
    let source = """
    on run argv
        if (count of argv) is 3 then
            set picked to button returned of (display dialog (item 2 of argv) with title (item 1 of argv) buttons {"打开链接", "关闭"} default button "关闭")
            if picked is "打开链接" then open location (item 3 of argv)
        else
            display dialog (item 2 of argv) with title (item 1 of argv) buttons {"关闭"} default button "关闭"
        end if
    end run
    """
    var arguments = ["-e", source, "--", title, body]
    if let link, ["http", "https"].contains(link.scheme ?? "") { arguments.append(link.absoluteString) }
    _ = try run("/usr/bin/osascript", arguments)
}
@MainActor
func execute(_ action: Action) async throws {
    if action.kind == "ai", let phrase = action.id {
        let command = try await interpret(phrase)
        try openView(command)
        return
    }
    if action.kind == "browse", let query = action.id {
        try openView(query)
        return
    }
    if action.kind == "authorize" {
        if EKEventStore.authorizationStatus(for: .reminder) == .notDetermined {
            guard try await store.requestFullAccessToReminders() else { throw Failure(message: "需要允许读取和写入提醒事项后才能使用。") }
        } else {
            _ = try run("/usr/bin/open", ["x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders"])
        }
        return
    }
    guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
        throw Failure(message: "请先授权访问提醒事项。")
    }
    if action.kind == "create", let draft = action.draft {
        guard let id = action.id, let list = store.calendar(withIdentifier: id), list.allowsContentModifications else {
            throw Failure(message: "预览中的清单已不可用，请重新搜索。")
        }
        let reminder = EKReminder(eventStore: store)
        reminder.title = draft.title
        reminder.calendar = list
        reminder.url = draft.url.flatMap(URL.init(string:))
        if let url = draft.url { reminder.notes = url }
        if let offset = draft.offset, let date = calendar.date(byAdding: .day, value: offset, to: today) {
            var components = calendar.dateComponents([.year, .month, .day], from: date)
            components.calendar = calendar
            components.hour = draft.hour
            components.minute = draft.minute
            reminder.dueDateComponents = components
            if draft.hour != nil, let alarm = components.date { reminder.addAlarm(EKAlarm(absoluteDate: alarm)) }
        }
        try store.save(reminder, commit: true)
        print("已添加：\(draft.title)")
        return
    }
    guard let id = action.id, let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
        throw Failure(message: "这条提醒已不存在，请重新搜索。")
    }
    switch action.kind {
    case "detail":
        if reminder.calendar.allowsContentModifications {
            try editReminder(reminder, in: store)
            return
        }
        try dialog(reminder.title ?? "提醒详情", [reminder.calendar.title, dueLabel(reminder), reminder.notes].compactMap { $0 }.joined(separator: "\n\n"), link: reminder.url)
    case "complete", "restore":
        reminder.isCompleted = action.kind == "complete"
        try store.save(reminder, commit: true)
        print((reminder.isCompleted ? "已完成：" : "已恢复：") + (reminder.title ?? ""))
    case "postpone":
        let previous = reminder.dueDateComponents
        var next = calendar.dateComponents([.year, .month, .day], from: tomorrow)
        next.calendar = calendar
        next.timeZone = previous?.timeZone
        next.hour = previous?.hour
        next.minute = previous?.minute
        if let old = previous?.date, let new = next.date {
            for alarm in reminder.alarms ?? [] {
                if let date = alarm.absoluteDate { alarm.absoluteDate = new.addingTimeInterval(date.timeIntervalSince(old)) }
            }
        }
        reminder.dueDateComponents = next
        try store.save(reminder, commit: true)
        print("已改到明天：\(reminder.title ?? "")")
    default:
        throw Failure(message: "未知操作")
    }
}
do {
    switch args.first {
    case "filter": try await show(args.dropFirst().first ?? "")
    case "perform":
        guard let value = args.dropFirst().first, let data = Data(base64Encoded: value) else {
            throw Failure(message: "操作参数无效")
        }
        try await execute(JSONDecoder().decode(Action.self, from: data))
    case "refresh":
        try openView(args.dropFirst().first ?? "")
    case "interpret": print(try await interpret(args.dropFirst().first ?? ""))
    case "parse":
        print(String(decoding: try JSONEncoder().encode(parse(args.dropFirst().first ?? "")), as: UTF8.self))
    default: print(EKEventStore.authorizationStatus(for: .reminder).rawValue)
    }
} catch {
    if args.first == "filter" { emit([item("随手记", error.localizedDescription)]) }
    else { FileHandle.standardError.write(Data(error.localizedDescription.utf8)); exit(1) }
}
