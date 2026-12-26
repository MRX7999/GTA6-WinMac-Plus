import AppKit
import SwiftUI

// Synthetic states here stay in a private temporary directory, not the
// game's IPC directory. The check never launches the title or applies a mod.
@MainActor
enum PanelChecks {
    private static let fm = FileManager.default
    private static func state(_ ack: Int = 0, ready: Int = 1, rc: Int = 0, busy: Int = 0, flags: Int = 5, note: String = "Ready") -> String {
        "P1 \(ack) \(rc) \(ready) 174 200 2 \(flags) \(busy) 145600 0 6818\n\(note)\nOriginal Character\nReady\n"
    }
    static func check(_ items: [Item], routes: Bool) throws {
        let m = try PanelModel(items)
        let busy = try gameBusy()
        let probes = routes ? DisplayMode.allCases : [m.mode]
        for mode in probes {
            let id = runID()
            let p = try plan(id, mode: mode)
            let actual = p.environment ?? [:]
            try require(mode.matches(actual) && actual["WINMAC_PLUS_SESSION"] == id && actual["WINMAC_TRAINER"] == "1", "Не прошла проверка запуска.")
            try require(actual["WINMAC_DATA_DIR"]?.hasSuffix("\\Odyssey\\Plus\\Saves") == true &&
                        actual["WINEPREFIX"]?.hasSuffix("/WinMac-Plus/target/wineprefix-play") == true,
                        "Неверные настройки сохранений Plus.")
            if routes { try route(p, mode: mode) }
            print("Профиль: \(mode.label), \(mode.detail), MetalFX FG, Fit 16:9, без fullscreen.")
        }
        try require(items.first?.name == "Duke 1922" && items.last?.id == 105 &&
                    filtered(items, "Пистолеты", "duke").first?.id == 0 &&
                    filtered(items, "Снаряжение", "").count > 0 && filtered(items, "", "xyz-no-item").isEmpty,
                    "Поиск по каталогу не прошёл проверку.")
        let cars = m.vehicles
        let d10 = Vehicle.search(cars, category: 1, text: "COQUETTE d10")
        try require(cars.count == 329 && cars.first?.model == "buffalo" && cars.last?.model == "reblagts" &&
                    d10.count == 1 && d10.first?.id == 201 && d10.first?.model == "coquette4" &&
                    Vehicle.search(cars, category: -1, text: "ubermacht cypher").first?.model == "cypher" &&
                    Vehicle.search(cars, category: 14, text: "buzzard").first?.name == "Bottcher Buzzard" &&
                    Vehicle.search(cars, category: 22, text: "").allSatisfy({ !$0.canSeat && !$0.canUseKey }) &&
                    Vehicle.search(cars, category: -1, text: "no-such-car").isEmpty &&
                    Vehicle.search(cars, category: 15, text: "coquette4").isEmpty,
                    "Ошибка выбора транспорта после фильтрации.")
        try require(Live(state(flags: 13))?.inVehicle == true && Live(state(flags: 16)) == nil &&
                    Live(state(busy: 6)) == nil &&
                    translated("CAR|D10|driver|ready").contains("ключ не требуется") &&
                    translated("CAR|D10|driver|ready").contains("за рулём") &&
                    !translated("CAR||-|sent").contains("ключ не требуется") &&
                    translated("CAR||-|locked").contains("ещё нужен"), "Ошибка проверки статуса машины.")
        try require(inputNumber("10 000", in: 10_000...10_000_000) == 10_000 &&
                    inputNumber("10000001", in: 10_000...10_000_000) == nil &&
                    inputNumber("-1", in: 1...9999) == nil && inputNumber("25.00", in: 1...9999) == nil,
                    "Диапазоны ввода не прошли проверку.")
        try require(Live("P1 0 0 0 1") == nil && Live(state().replacingOccurrences(of: "P1", with: "P2")) == nil,
                    "Ошибка проверки протокола.")
        let temp = fm.temporaryDirectory.appendingPathComponent("wmplus-check-" + runID(), isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: temp) }
        m.session = temp
        m.phase = .starting
        let request = temp.appendingPathComponent("request")
        let status = temp.appendingPathComponent("state")
        var stamp = Date().addingTimeInterval(-2)
        func emit(_ text: String) throws {
            stamp.addTimeInterval(0.02)
            try Data(text.utf8).write(to: status, options: .atomic)
            try fm.setAttributes([.modificationDate: stamp], ofItemAtPath: status.path)
            m.poll()
        }
        try emit(state(ready: 0))
        m.send(.cash, [10000])
        m.send(.spawn, [0, 1, 1])
        m.send(.access, [1])
        try require(!m.canSend && !fm.fileExists(atPath: request.path), "Запрос до появления персонажа.")
        try emit(state())
        try require(m.canSend && m.live.cash == 145600 && m.live.flags == 5, "Нет ответа игрового модуля.")
        m.send(.spawn, [329, 1, 1])
        m.send(.spawn, [4, 1, 2])
        m.send(.spawn, [-1, 0, 0])
        m.send(.access, [0])
        try require(m.pending == 0 && !fm.fileExists(atPath: request.path), "Разрешена команда с неверной целью.")
        try emit(state(flags: 13))
        m.send(.access, [1])
        try require(m.pending == 0 && !fm.fileExists(atPath: request.path), "Не учтена смена машины.")
        try emit(state())
        var prev = 0
        for action in Action.allCases {
            let args: [Int]
            switch action {
            case .cash: args = [10000]
            case .stats: args = [1, 100, 0, 45, 99]
            case .relationship: args = [80]
            case .give: args = [105, 9999]
            case .all: args = [20]
            case .equip: args = [0]
            case .god, .stamina, .clip, .unlimited: args = [1]
            case .spawn: args = [201, 1, 1]
            case .access: args = [1]
            default: args = []
            }
            m.send(action, args)
            let id = m.pending
            try require(!m.canSend && id > prev, "Нет уникального номера запроса.")
            m.send(.heal)
            let line = try String(contentsOf: request, encoding: .utf8)
            let fields = line.split(whereSeparator: \.isWhitespace)
            try require(fields.count == 8 && fields[0] == "P1" && Int(fields[1]) == id &&
                        Int(fields[2]) == action.rawValue && line == action.line(id,args), "Ошибка кодирования команды.")
            try fm.removeItem(at: request)
            if action == .cash {
                try emit(state(id, busy: 1, note: "Adding $10000..."))
                try require(!m.canSend && m.pending == 0 && m.message.contains("частями"), "Подтверждение принято за зачисление.")
            }
            if action == .spawn {
                try emit(state(id, busy: 4))
                try require(!m.canSend && m.pending == 0 && m.message.contains("Загрузка"), "Повторный спавн при загрузке.")
                try emit(state(id, busy: 5, flags: 13))
                try require(!m.canSend && m.live.inVehicle, "Проверка доступа ещё не закончена.")
                try emit(state(id, flags: 13, note: "CAR|Invetero Coquette D10|driver|ready"))
                try require(m.canSend && m.message.contains("Coquette") && m.message.contains("ключ не требуется"),
                            "Потерян результат создания машины.")
            }
            try emit(state(id))
            try require(m.canSend && m.pending == 0, "Подтверждение не принято.")
            prev = id
        }
        try emit(state(prev, rc: 4))
        try require(m.message.contains("устарел"), "Не учтено истечение срока.")
        try fm.setAttributes([.modificationDate: Date().addingTimeInterval(-9)], ofItemAtPath: status.path)
        m.poll()
        try require(!m.canSend, "Разрешена отправка при потере связи.")
        print("OK: EXE, Wine, Metal, модели, модуль, отдельные сохранения Plus: \(saves.path)")
        print("OK: \(items.count) предметов, \(Set(items.map(\.group)).count) категорий; локальный тест \(Action.allCases.count) команд, блокировок, тайм-аута и ответов.")
        print("OK: \(cars.count) моделей транспорта, \(Vehicle.groups.count) категорий; проверены фильтры, выбор машины, посадка и статусы ключа.")
        print(busy ? "Идёт другая игра. Запуск Plus заблокирован до выхода." : "Других сеансов WinMac нет.")
        print("Игра и читы не запускались.")
    }
    private static func route(_ p: Process, mode: DisplayMode) throws {
        let dir = root.appendingPathComponent("target/checks/dispatch", isDirectory: true)
        let endpoint = dir.appendingPathComponent("tools/macos/winmac.sh")
        let script = try String(contentsOf: endpoint, encoding: .utf8)
        try require(script.hasPrefix("#!/bin/bash\n# ODYSSEY-ENDPOINT: validate only") && !script.contains("exec "), "Не найден изолированный тест.")
        for name in ["repro-native.sh", "play-main-mac.sh", "rays.sh", "rays-compute.sh"] {
            let rel = "tools/macos/" + name
            try require(fm.contentsEqual(atPath: root.appendingPathComponent(rel).path, andPath: dir.appendingPathComponent(rel).path),
                        "Обнови тестовую копию \(name).")
        }
        p.currentDirectoryURL = dir
        p.executableURL = dir.appendingPathComponent("tools/macos/repro-native.sh")
        p.arguments = [endpoint.path]
        p.environment?["ROLE"] = "plus"
        p.environment?["MODE"] = mode.rawValue
        try p.run()
        p.waitUntilExit()
        try require(p.terminationStatus == 0, "Не прошла проверка запуска " + mode.label)
    }
    static func views(_ items: [Item]) throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        for index in 0...6 {
            let panel = try PanelModel(items)
            panel.selectedPage = index == 5 ? 0 : min(index, 4)
            if index == 5 {
                panel.phase = .occupied
                panel.info = "Закрой текущий WinMac и нажми «Запустить». Этот сеанс не изменён."
            } else {
                panel.phase = .live
                guard let view = Live(index == 6 ? state(flags: 13, note: "CAR|Invetero Coquette D10|driver|ready") : state())
                else { throw Problem("Ошибка предпросмотра.") }
                panel.live = view
            }
            let rect = NSRect(x: 0, y: 0, width: index >= 5 ? 418 : 456, height: 754)
            let container = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
            container.appearance = NSAppearance(named: .darkAqua)
            let host = PanelHost(rootView: PanelView(model: panel))
            host.sizingOptions = []
            container.contentView = host
            host.frame = rect
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            guard !container.isVisible, let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                throw Problem("Окно предпросмотра не готово.")
            }
            host.cacheDisplay(in: host.bounds, to: rep)
            guard let data = rep.representation(using: .png, properties: [:]), data.count > 6000 else {
                throw Problem("Пустой предпросмотр вкладки \(index).")
            }
            try data.write(to: root.appendingPathComponent("target/checks/panel-\(index).png"), options: .atomic)
            print("UI \(index): \(rep.pixelsWide)x\(rep.pixelsHigh), \(data.count) bytes, offscreen")
        }
    }
}
