import Foundation

struct Interpretation: Decodable {
    let kind: String
    let text: String
    let date: String?
    let time: String?

    func reminderDraft(list: String? = nil, url: String? = nil) throws -> Draft {
        _ = try command()
        guard kind == "create" else { throw Failure(message: "这句话未识别为新建提醒。") }
        var draft = Draft(title: text.trimmingCharacters(in: .whitespacesAndNewlines), list: list, url: url)
        if let date, !date.isEmpty {
            let stamp = date + (time.flatMap { $0.isEmpty ? nil : " " + $0 } ?? "")
            guard let day = validStamp(stamp) else { throw Failure(message: "日期或时间不明确，请补充后再试。") }
            draft.offset = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: day)).day
            if stamp.contains(":") {
                draft.hour = calendar.component(.hour, from: day)
                draft.minute = calendar.component(.minute, from: day)
            }
        }
        return draft
    }

    func command() throws -> String {
        let phrase = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phrase.isEmpty, !phrase.contains("\n") else { throw Failure(message: "请换个说法再试。") }
        switch kind {
        case "search": return "查 " + phrase
        case "completed": return "已完成 " + phrase
        case "create":
            var parts = ["+"]
            if let date, !date.isEmpty {
                let stamp = date + (time.flatMap { $0.isEmpty ? nil : " " + $0 } ?? "")
                guard validStamp(stamp) != nil else { throw Failure(message: "日期或时间不明确，请补充后再试。") }
                parts.append(stamp)
            } else if let time, !time.isEmpty {
                throw Failure(message: "请同时说明日期和时间。")
            }
            parts.append(phrase)
            return parts.joined(separator: " ")
        default: throw Failure(message: "请说明要新建还是查找提醒。")
        }
    }
}

func stampFormatter(_ timed: Bool) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.dateFormat = timed ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd"
    return formatter
}

func validStamp(_ value: String) -> Date? {
    let formatter = stampFormatter(value.contains(":"))
    guard let date = formatter.date(from: value), formatter.string(from: date) == value else { return nil }
    return date
}

func interpretation(_ phrase: String) async throws -> Interpretation {
    let service = ProcessInfo.processInfo.environment["rem_key_service"] ?? "local.wang.alfred.reminders"
    var key = ProcessInfo.processInfo.environment["rem_api_key"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if key.isEmpty {
        key = (try? run("/usr/bin/security", ["find-generic-password", "-a", "deepseek", "-s", service, "-w"]))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
    guard !key.isEmpty else {
        throw Failure(message: "请在 Alfred → Workflows → 随手记 → Configure Workflow 填写 DeepSeek API Key。")
    }
    let model = ProcessInfo.processInfo.environment["rem_model"] ?? ""
    let now = stampFormatter(true).string(from: Date())
    let prompt = """
    当前本地时间为 \(now)，星期日为1，今天星期序号为\(Calendar.current.component(.weekday, from: Date()))。
    将用户一句话转为一个 JSON 对象。kind 为 create、search、completed 之一。
    text 为去掉指令和时间的任务标题或搜索关键词，保持原语言。查询、完成、改期意图只提取搜索词，恢复任务用 completed。
    create 可含 date（yyyy-MM-dd）及 time（24小时 HH:mm）；无日期时间意图时省略它们，不要自行安排日期或时间。“17号前”或“17 日之前”表示在17日开始之前完成，date 填前一天，text 去掉日期。只输出 JSON。
    """
    let body: [String: Any] = [
        "model": model.isEmpty ? "deepseek-flash" : model,
        "thinking": ["type": "disabled"], "response_format": ["type": "json_object"],
        "messages": [["role": "system", "content": prompt], ["role": "user", "content": phrase]]
    ]
    var request = URLRequest(url: URL(string: "https://api.deepseek.com/chat/completions")!)
    request.timeoutInterval = 25
    request.httpMethod = "POST"
    request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, response) = try await URLSession.shared.data(for: request)
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard code == 200 else { throw Failure(message: "DeepSeek 请求失败（\(code)），请检查密钥、余额或模型。") }
    struct Reply: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String }
            let message: Message
        }
        let choices: [Choice]
    }
    guard let content = try JSONDecoder().decode(Reply.self, from: data).choices.first?.message.content else {
        throw Failure(message: "未收到识别结果，请重试。")
    }
    return try JSONDecoder().decode(Interpretation.self, from: Data(content.utf8))
}

func interpret(_ phrase: String) async throws -> String {
    try await interpretation(phrase).command()
}
