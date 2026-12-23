import AppKit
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
    let separated = splitList(input)
    var title = separated.text
    var draft = Draft(title: title, list: separated.list)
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
func splitList(_ input: String) -> (text: String, list: String?) {
    var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let result = match(#"(?:^|\s)@([^@]+)$"#, text),
          let range = Range(result.range, in: text),
          let name = Range(result.range(at: 1), in: text) else { return (text, nil) }
    let list = text[name].trimmingCharacters(in: .whitespaces)
    text.removeSubrange(range)
    return (text.trimmingCharacters(in: .whitespacesAndNewlines), list)
}
func needsAI(_ draft: Draft) -> Bool {
    if draft.offset == nil { return true }
    if draft.hour != nil { return false }
    return match(#"(?:凌晨|早上|上午|中午|下午|傍晚|晚上|今晚|明早|半夜|[一二两三四五六七八九十0-9]+\s*(?:点|时)|[0-9]{1,2}[:：][0-9]{1,2})"#, draft.title) != nil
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
    result["mods"] = Dictionary(uniqueKeysWithValues: ["cmd", "alt", "shift", "ctrl", "cmd+alt", "cmd+shift"].map { ($0, ["valid": false]) })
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
func revealReminder(_ reminder: EKReminder) -> Bool {
    var components = URLComponents()
    components.scheme = "x-apple-reminderkit"
    components.host = "REMCDReminder"
    components.path = "/" + reminder.calendarItemIdentifier + "/details"
    guard let url = components.url else { return false }
    return NSWorkspace.shared.open(url)
}
func editQuery(_ kind: String, identifier: String, value: String) -> String {
    let escaped = kind == "改备注" && value == "-" ? "\\-" : value
        .replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\n", with: "\\n")
    return "\(kind) \(identifier) \(escaped)"
}
func decodeEditText(_ value: String) -> String {
    var result = ""
    var escaping = false
    for character in value {
        if escaping {
            switch character {
            case "n": result += "\n"
            case "\\", "-": result.append(character)
            default: result += "\\" + String(character)
            }
            escaping = false
        } else if character == "\\" {
            escaping = true
        } else {
            result.append(character)
        }
    }
    if escaping { result += "\\" }
    return result
}
func editRow(_ query: String) -> [String: Any]? {
    guard let parts = match(#"^(改标题|改备注)\s+([^\s]+)(?:\s+(.*))?$"#, query),
          let kind = Range(parts.range(at: 1), in: query), let id = Range(parts.range(at: 2), in: query),
          let reminder = store.calendarItem(withIdentifier: String(query[id])) as? EKReminder,
          reminder.calendar.allowsContentModifications else { return nil }
    let value = Range(parts.range(at: 3), in: query).map { String(query[$0]) } ?? ""
    let title = String(query[kind]) == "改标题"
    guard !value.isEmpty else {
        return item(title ? "输入新标题" : "输入新备注", title ? "在当前输入框中修改" : "输入 - 清空备注，\\n 表示换行")
    }
    var row = item(title ? "保存标题：\(value)" : "保存备注：\(value == "-" ? "清空" : value)",
                   "\(reminder.title ?? "") · 回车保存",
                   action: Action(kind: title ? "rename" : "notes", id: reminder.calendarItemIdentifier,
                                  draft: Draft(title: value)))
    row["variables"] = ["reminder_query": "查 " + (title ? value : reminder.title ?? "")]
    return row
}
func createRow(_ draft: Draft) throws -> [String: Any] {
    let list = try destination(draft.list)
    let dateLabel = draft.offset.map { stampFormatter(false).string(from: calendar.date(byAdding: .day, value: $0, to: today) ?? today) } ?? "无日期"
    let time = draft.hour.map { String(format: " %02d:%02d", $0, draft.minute ?? 0) } ?? ""
    let link = draft.url.map { " · \($0)" } ?? ""
    return item("新建：\(draft.title)", "\(list.title) · \(dateLabel)\(time)\(link)",
                action: Action(kind: "create", id: list.calendarIdentifier, draft: draft))
}
func aiRow(_ phrase: String, draft: Draft? = nil, creationOnly: Bool = false) -> [String: Any] {
    var row = item("AI 识别并执行：\(phrase)", "DeepSeek · 未填写时间则创建无日期提醒",
                   action: Action(kind: creationOnly ? "ai-create" : "ai", id: phrase, draft: draft))
    if let draft, !draft.title.isEmpty, let list = try? destination(draft.list) {
        // The user can deliberately bypass AI and keep the locally interpreted fields.
        var modifiers = row["mods"] as? [String: [String: Any]] ?? [:]
        modifiers["alt"] = ["valid": true, "arg": packet(Action(kind: "create", id: list.calendarIdentifier, draft: draft)),
                            "subtitle": draft.offset == nil ? "直接添加为无日期提醒" : "按本地识别时间直接添加"]
        row["mods"] = modifiers
    }
    return row
}
@MainActor
func show(_ query: String) async throws {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if query == "帮助" {
        emit([item("直接创建", "rem + 明天15:00 交报告 @科研", autocomplete: "rem + "),
              item("按标题或备注搜索", "rem 查 论文 · 输入 rem 已完成 可恢复任务", autocomplete: "rem 查 "),
              item("自动识别时间", "未识别时间会使用 DeepSeek；⌥↩ 可按本地预览直接创建", autocomplete: "rem "),
              item("列表操作", "↩ 完成/恢复 · ⌘↩ 定位 · ⌥↩ 明天 · ⇧↩ 复制 · ⌃↩ 链接")])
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
    if query.hasPrefix("改标题 ") || query.hasPrefix("改备注 ") {
        emit([editRow(query) ?? item("提醒不可编辑", "请返回列表重新选择提醒")])
        return
    }
    let aiOnly = query.lowercased().hasPrefix("ai ") || query.lowercased() == "ai"
    let phrase = aiOnly ? String(query.dropFirst(3)) : query
    if aiOnly {
        emit(phrase.isEmpty ? [item("用一句话描述任务", "例如 下周五下午三点提醒我开会", autocomplete: "rem ai ")] : [aiRow(phrase, draft: try? parse(phrase))])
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
                if !pageMode && needsAI(draft) {
                    rows.append(aiRow(text, draft: draft, creationOnly: creating))
                } else {
                    rows.append(try createRow(draft))
                }
            }
        } catch {
            if !pageMode && match(#"^[0-9]{4}-[0-9]{2}-[0-9]{2}"#, text) == nil {
                // A strict local parse can reject normal spoken times such as 明天8点.
                rows.append(aiRow(text, creationOnly: creating))
            } else {
                rows.append(item("无法预览新提醒", error.localizedDescription))
            }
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
            let writable = reminder.calendar.allowsContentModifications
            let operation = reminder.isCompleted ? "restore" : "complete"
            let linkAvailable = reminder.url.map { ["http", "https"].contains($0.scheme ?? "") } ?? false
            let primary = writable ? Action(kind: operation, id: id) : Action(kind: linkAvailable ? "open-link" : "copy", id: id)
            var row = item(reminder.title ?? "未命名提醒", "\(reminder.calendar.title) · \(dueLabel(reminder))", action: primary)
            let hint = writable ? (reminder.isCompleted ? "↩ 恢复" : "↩ 完成 · ⌥↩ 明天") : (linkAvailable ? "↩ 打开链接" : "↩ 复制")
            row["subtitle"] = "\(reminder.calendar.title) · \(dueLabel(reminder)) · \(hint) · ⌘↩ 定位"
            var modifiers = row["mods"] as? [String: [String: Any]] ?? [:]
            modifiers["cmd"] = ["valid": true, "arg": packet(Action(kind: "reveal", id: id)), "subtitle": "在提醒事项中定位此待办"]
            modifiers["shift"] = ["valid": true, "arg": packet(Action(kind: "copy", id: id)), "subtitle": "复制标题、备注和链接"]
            modifiers["ctrl"] = ["valid": linkAvailable, "arg": packet(Action(kind: "open-link", id: id)), "subtitle": "打开链接"]
            if reminder.calendar.allowsContentModifications {
                modifiers["alt"] = ["valid": !reminder.isCompleted, "arg": packet(Action(kind: "postpone", id: id)), "subtitle": "改到明天"]
                modifiers["cmd+alt"] = ["valid": true, "arg": packet(Action(kind: "browse", id: editQuery("改标题", identifier: id, value: reminder.title ?? ""))), "subtitle": "在 Alfred 中修改标题"]
                modifiers["cmd+shift"] = ["valid": true, "arg": packet(Action(kind: "browse", id: editQuery("改备注", identifier: id, value: reminder.notes ?? ""))), "subtitle": "在 Alfred 中修改备注"]
            }
            row["mods"] = modifiers
            row["variables"] = ["reminder_query": query]
            rows.append(row)
        }
        if !normal {
            rows += preview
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
@MainActor
func execute(_ action: Action) async throws {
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
    if ["ai", "ai-create"].contains(action.kind), let phrase = action.id {
        let separated = splitList(phrase)
        let response = try await interpretation(separated.text)
        if response.kind == "create" {
            let draft = try response.reminderDraft(list: separated.list ?? action.draft?.list, url: action.draft?.url)
            let list = try destination(draft.list)
            try await execute(Action(kind: "create", id: list.calendarIdentifier, draft: draft))
        } else if action.kind == "ai" {
            try openView(try response.command())
        } else {
            throw Failure(message: "未识别为新建提醒，请补充任务内容后重试。")
        }
        return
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
        let feedback = "已添加：\(draft.title) · \(list.title) · \(dueLabel(reminder))"
        print(feedback)
        return
    }
    guard let id = action.id, let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
        throw Failure(message: "这条提醒已不存在，请重新搜索。")
    }
    if ["complete", "restore", "postpone", "rename", "notes"].contains(action.kind),
       !reminder.calendar.allowsContentModifications { throw Failure(message: "这条提醒不可修改。") }
    switch action.kind {
    case "reveal":
        guard revealReminder(reminder) else { throw Failure(message: "无法打开此提醒事项，请检查系统设置。") }
    case "detail", "copy":
        let parts = [reminder.title, reminder.notes, reminder.url?.absoluteString].compactMap { $0 }.filter { !$0.isEmpty }
        let text = parts.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: "\n")
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else { throw Failure(message: "无法复制提醒内容。") }
        print("已复制：\(reminder.title ?? "")")
    case "open-link":
        guard let url = reminder.url, ["http", "https"].contains(url.scheme ?? ""), NSWorkspace.shared.open(url) else {
            throw Failure(message: "这条提醒没有可打开的网页链接。")
        }
    case "rename", "notes":
        guard let value = action.draft?.title, !value.isEmpty else { throw Failure(message: "请输入要保存的内容。") }
        if action.kind == "rename" {
            reminder.title = decodeEditText(value)
        } else {
            reminder.notes = value == "-" ? nil : decodeEditText(value)
        }
        try store.save(reminder, commit: true)
        print("已更新：\(reminder.title ?? "")")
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
