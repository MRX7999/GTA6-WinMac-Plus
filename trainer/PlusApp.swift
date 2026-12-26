import AppKit
import Combine
import SwiftUI

@MainActor
final class PanelHost: NSHostingView<PanelView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
private final class PlusDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private let model: PanelModel
    private let autoPlay: Bool
    private var button: NSStatusItem?
    private var pin: AnyCancellable?
    init(items: [Item], play: Bool) throws {
        model = try PanelModel(items)
        autoPlay = play
        super.init()
    }
    private func menuBar() {
        let bar = NSMenu()
        func section(_ title: String) -> NSMenu {
            let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let m = NSMenu(title: title)
            bar.addItem(parent); parent.submenu = m
            return m
        }
        let app = section("WinMac Plus")
        app.addItem(withTitle: "Показать панель", action: #selector(show), keyEquivalent: "0").target = self
        app.addItem(withTitle: "Скрыть панель", action: #selector(hidePanel), keyEquivalent: "h").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "Завершить WinMac Plus", action: #selector(quit), keyEquivalent: "q").target = self
        let edit = section("Правка")
        for (name, selector, shortcut) in [("Отменить","undo:","z"), ("Вырезать","cut:","x"),
                                           ("Скопировать","copy:","c"), ("Вставить","paste:","v"),
                                           ("Выбрать всё","selectAll:","a")] {
            edit.addItem(withTitle: name, action: NSSelectorFromString(selector), keyEquivalent: shortcut)
        }
        let tabs = section("Панель")
        for (i, title) in PanelView.tabs.enumerated() {
            let t = tabs.addItem(withTitle: title, action: #selector(page(_:)), keyEquivalent: String(i+1))
            t.target = self; t.tag = i
        }
        tabs.addItem(.separator())
        tabs.addItem(withTitle: "Сохранения Plus", action: #selector(openSaves), keyEquivalent: "").target = self
        tabs.addItem(withTitle: "Резервные копии", action: #selector(openBackups), keyEquivalent: "").target = self
        tabs.addItem(withTitle: "Журнал", action: #selector(openLog), keyEquivalent: "l").target = self
        tabs.addItem(.separator())
        tabs.addItem(withTitle: "Закрыть окно", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = bar
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar()
        NSApp.dockTile.badgeLabel = "+"
        let screen = NSScreen.screens.first {
            $0.frame.height > 0 && abs($0.frame.width / $0.frame.height - 32.0/9.0) < 0.025
        } ?? NSScreen.main
        let screenArea = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 456, height: min(754, screenArea.height - 62)),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable],
                         backing: .buffered, defer: false)
        w.title = "WinMac Plus   ·   Сюжет"
        w.titlebarAppearsTransparent = true
        w.backgroundColor = NSColor(srgbRed: 0.067, green: 0.076, blue: 0.095, alpha: 1)
        w.appearance = NSAppearance(named: .darkAqua)
        w.isReleasedWhenClosed = false
        w.isRestorable = false
        w.hidesOnDeactivate = false
        w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .managed]
        w.contentMinSize = NSSize(width: 418, height: 500)
        w.contentMaxSize = NSSize(width: 650, height: 1040)
        let host = PanelHost(rootView: PanelView(model: model))
        host.sizingOptions = []
        w.contentView = host
        w.delegate = self
        let top = floor(screenArea.midY + w.frame.height/2)
        w.setFrameTopLeftPoint(NSPoint(x: floor(screenArea.maxX - w.frame.width - 25), y: top))
        window = w
        pin = model.$pinned.sink { [weak w] on in w?.level = on ? .floating : .normal }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: "WinMac Plus")
        item.button?.imagePosition = .imageLeading
        item.button?.title = " +"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.toolTip = "WinMac Plus: показать или скрыть панель"
        button = item
        show()
        if autoPlay { DispatchQueue.main.async { [weak self] in self?.model.start() } }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show(); return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !model.running }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if model.running { sender.orderOut(nil); return false }
        return true
    }
    @objc func show() {
        guard let w = window else { return }
        if w.isMiniaturized { w.deminiaturize(nil) }
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc func toggle() {
        if window.isVisible && !window.isMiniaturized && window.isKeyWindow { hidePanel() } else { show() }
    }
    @objc func hidePanel() { window.orderOut(nil) }
    @objc func page(_ item: NSMenuItem) { model.selectedPage = item.tag; show() }
    @objc func openSaves() { NSWorkspace.shared.open(saves) }
    @objc func openBackups() { NSWorkspace.shared.open(backups) }
    @objc func openLog() { NSWorkspace.shared.open(model.lastLog ?? logs) }
    @objc func quit() {
        if model.running {
            let alert = NSAlert()
            alert.messageText = "Скрыть панель до конца игры?"
            alert.informativeText = "Игра продолжит работать. Панель можно вернуть значком геймпада в строке меню. Чтобы закрыть Plus полностью, сначала выйди из игры."
            alert.addButton(withTitle: "Скрыть панель")
            alert.addButton(withTitle: "Отмена")
            if alert.runModal() == .alertFirstButtonReturn { hidePanel() }
        } else { NSApp.terminate(nil) }
    }
}

@main
struct WinMacPlus {
    @MainActor static func main() {
        let args = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-psn_") }
        do {
            let items = try Item.read()
            if args == ["--check"] || args == ["--test-routes"] {
                try PanelChecks.check(items, routes: args == ["--test-routes"])
                return
            }
            if args == ["--ui-test"] {
                try PanelChecks.views(items)
                return
            }
            try require(args.isEmpty || args == ["--settings"], "Допустимо: --check или --settings")
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
            let delegate = try PlusDelegate(items: items, play: args.isEmpty)
            app.delegate = delegate
            withExtendedLifetime(delegate) { app.run() }
        } catch {
            FileHandle.standardError.write(Data("WinMac Plus: \(error.localizedDescription)\n".utf8))
            if args.isEmpty || args == ["--settings"] {
                let _ = NSApplication.shared
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "Не удалось открыть WinMac Plus"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
            exit(1)
        }
    }
}
