import AppKit
import EventKit

@MainActor
func editReminder(_ reminder: EKReminder, in store: EKEventStore) throws {
    let id = reminder.calendarItemIdentifier
    let originalTitle = reminder.title ?? ""
    let originalNotes = reminder.notes ?? ""
    let originalStatus = reminder.isCompleted
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.activate(ignoringOtherApps: true)

    let alert = NSAlert()
    if let path = Bundle.main.path(forResource: "Reminders", ofType: "icns"),
       let icon = NSImage(contentsOfFile: path) {
        app.applicationIconImage = icon
        alert.icon = icon
    }
    alert.messageText = "编辑提醒"
    alert.informativeText = reminder.calendar.title + " · " + dueLabel(reminder)
    let panel = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 218))
    let title = NSTextField(string: originalTitle)
    title.frame = NSRect(x: 0, y: 188, width: 360, height: 26)
    title.placeholderString = "提醒标题"
    title.setAccessibilityLabel("标题")
    title.usesSingleLineMode = true
    title.cell?.isScrollable = true
    panel.addSubview(title)

    let caption = NSTextField(labelWithString: "备注")
    caption.frame = NSRect(x: 0, y: 158, width: 360, height: 20)
    panel.addSubview(caption)
    let scroll = NSScrollView(frame: NSRect(x: 0, y: 36, width: 360, height: 118))
    scroll.borderType = .bezelBorder
    scroll.hasVerticalScroller = true
    let notes = NSTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
    notes.isRichText = false
    notes.isVerticallyResizable = true
    notes.autoresizingMask = [.width]
    notes.textContainer?.widthTracksTextView = true
    notes.textContainerInset = NSSize(width: 5, height: 6)
    notes.font = .systemFont(ofSize: 13)
    notes.string = originalNotes
    notes.setAccessibilityLabel("备注")
    scroll.documentView = notes
    panel.addSubview(scroll)
    let done = NSButton(checkboxWithTitle: "已完成", target: nil, action: nil)
    done.state = originalStatus ? .on : .off
    done.frame = NSRect(x: 0, y: 0, width: 160, height: 24)
    panel.addSubview(done)
    alert.accessoryView = panel
    alert.addButton(withTitle: "保存")
    alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
    if let url = reminder.url, ["http", "https"].contains(url.scheme ?? "") {
        alert.addButton(withTitle: "打开链接")
    }
    alert.window.initialFirstResponder = title
    while true {
        let result = alert.runModal()
        if result == .alertThirdButtonReturn, let url = reminder.url {
            NSWorkspace.shared.open(url)
            continue
        }
        guard result == .alertFirstButtonReturn else { return }
        let name = title.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            alert.informativeText = "请填写提醒标题"
            continue
        }
        let completed = done.state == .on
        guard name != originalTitle || notes.string != originalNotes || completed != originalStatus else { return }
        store.reset()
        guard let current = store.calendarItem(withIdentifier: id) as? EKReminder,
              current.calendar.allowsContentModifications,
              (current.title ?? "") == originalTitle, (current.notes ?? "") == originalNotes,
              current.isCompleted == originalStatus else {
            throw Failure(message: "任务已变更或不可写，请重新打开后编辑。")
        }
        if name != originalTitle { current.title = name }
        if notes.string != originalNotes { current.notes = notes.string.isEmpty ? nil : notes.string }
        if completed != originalStatus { current.isCompleted = completed }
        try store.save(current, commit: true)
        print("已更新：" + name)
        return
    }
}
