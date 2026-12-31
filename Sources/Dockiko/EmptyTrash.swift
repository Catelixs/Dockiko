import AppKit

// Emptying the Trash. Only Finder may do that, so Dockiko asks Finder (macOS asks once if that is all right). Finder
// empties at once when an app asks, also when its own "Show warning" is on: Dockiko itself always asks first.

extension Trash {
    enum Answer: Equatable { case items(Int), refused, busy, stopped, failed }

    private static let line = DispatchQueue(label: "dockiko.trash", qos: .userInitiated)
    private static var isBusy = false

    /// Right click on the Trash, "Empty Trash…".
    static func askToEmpty() {
        // A test copy never touches the real Trash.
        guard !isBusy, !AppInfo.isTest else { return }
        isBusy = true
        line.async {
            emptying(count: count, confirm: { many in onMain { confirm(many) } }, empty: { send(empty).error.map(meaning) }, tell: { answer in onMain { tell(answer) } })
            onMain { isBusy = false; TrashState.shared.refresh() }
        }
    }

    /// Never more goes away than the user agreed to: what came in while the question was open is asked about again.
    static func emptying(count: () -> Answer, confirm: (Int) -> Bool, empty: () -> Answer?, tell: (Answer) -> Void) {
        var agreed = 0
        while true {
            let found = count()
            guard case .items(let many) = found, many > 0 else { return tell(found) }
            if many <= agreed { break }
            guard confirm(many) else { return }
            agreed = many
        }
        if let wrong = empty() { tell(wrong) }
    }

    /// Through the run loop, not the main queue: that one would stand still, and My Dock with it, as long as a question is open.
    static func onMain<Result>(_ work: @escaping () -> Result) -> Result {
        let done = DispatchSemaphore(value: 0)
        var result: Result?
        RunLoop.main.perform(inModes: [.common]) { result = work(); done.signal() }
        CFRunLoopWakeUp(CFRunLoopGetMain())
        done.wait()
        return result!
    }

    /// How many things are in the Trash, as Finder sees it.
    private static func count() -> Answer {
        let answer = send(countItems)
        guard answer.error == nil, let many = answer.reply?.paramDescriptor(forKeyword: keyDirectObject)?.int32Value else { return meaning(answer.error) }
        return .items(Int(many))
    }

    static func meaning(_ error: Int?) -> Answer {
        switch error {
        case Int(errAEEventNotPermitted): return .refused
        // A very full Trash takes Finder longer than Dockiko waits.
        case Int(errAETimeout): return .busy
        // Stopped by the user in Finder itself: nothing to tell.
        case Int(userCanceledErr): return .stopped
        default: return .failed
        }
    }

    // MARK: The two questions for Finder

    static var countItems: NSAppleEventDescriptor {
        let trash = NSAppleEventDescriptor.record()
        trash.setDescriptor(.init(typeCode: code("prop")), forKeyword: code("want"))
        trash.setDescriptor(.init(enumCode: code("prop")), forKeyword: code("form"))
        trash.setDescriptor(.init(typeCode: code("trsh")), forKeyword: code("seld"))
        trash.setDescriptor(.null(), forKeyword: code("from"))
        let event = toFinder("core", "cnte")
        event.setParam(trash.coerce(toDescriptorType: code("obj ")) ?? trash, forKeyword: keyDirectObject)
        event.setParam(.init(typeCode: code("cobj")), forKeyword: code("kocl"))
        return event
    }

    static var empty: NSAppleEventDescriptor { toFinder("fndr", "empt") }

    private static func toFinder(_ kind: String, _ id: String) -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(eventClass: code(kind), eventID: code(id), targetDescriptor: .init(bundleIdentifier: "com.apple.finder"),
                               returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    }

    private static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }

    /// Never on the main thread: the first time macOS waits here for the user's answer.
    private static func send(_ event: NSAppleEventDescriptor) -> (reply: NSAppleEventDescriptor?, error: Int?) {
        do {
            let reply = try event.sendEvent(options: [.waitForReply, .canInteract], timeout: 300)
            let error = reply.paramDescriptor(forKeyword: code("errn")).map { Int($0.int32Value) } ?? 0
            return (reply, error == 0 ? nil : error)
        } catch { return (nil, (error as NSError).code) }
    }

    // MARK: What the user sees

    static func confirmText(_ many: Int) -> String {
        many == 1 ? L("The 1 item in it goes away for good. You cannot get it back.")
            : String(format: L("The %d items in it go away for good. You cannot get them back."), many)
    }

    private static func confirm(_ many: Int) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("Empty the Trash?")
        alert.informativeText = confirmText(many)
        // Return is Cancel here: this cannot be undone.
        alert.addButton(withTitle: L("Cancel"))
        alert.addButton(withTitle: L("Empty Trash")).hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    private static func tell(_ answer: Answer) {
        let alert = NSAlert()
        switch answer {
        case .stopped: return
        case .busy:
            alert.messageText = L("Finder is still busy with the Trash")
            alert.informativeText = L("It goes on by itself. Dockiko shows it when the Trash is empty.")
            alert.addButton(withTitle: L("OK"))
        case .items:
            alert.messageText = L("The Trash is already empty")
            alert.addButton(withTitle: L("OK"))
        case .refused:
            alert.messageText = L("Dockiko may not ask Finder yet")
            alert.informativeText = L("Only Finder can empty the Trash. Turn on Finder under Dockiko in System Settings, Privacy & Security, Automation, and try again.")
            alert.addButton(withTitle: L("Open System Settings"))
            alert.addButton(withTitle: L("Cancel"))
        case .failed:
            alert.messageText = L("Finder did not empty the Trash")
            alert.informativeText = L("Maybe something in it is still in use. Open the Trash to look, or try again.")
            alert.addButton(withTitle: L("OK"))
        }
        NSApp.activate(ignoringOtherApps: true)
        let first = alert.runModal() == .alertFirstButtonReturn
        if answer == .refused, first, let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(page)
        }
    }
}
