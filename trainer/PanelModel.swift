import AppKit
import Foundation
import SwiftUI

func grouped(_ v: Int) -> String {
    var out = "", i = 0
    for digit in String(v).reversed() {
        if i != 0 && i % 3 == 0 { out.insert(" ", at: out.startIndex) }
        out.insert(digit, at: out.startIndex); i += 1
    }
    return out
}

struct Item: Identifiable, Equatable {
    let id: Int
    let name, group: String
    static let groups = [
        "Pistols": "Пистолеты", "Revolvers": "Револьверы", "Submachine Guns": "Пистолеты-пулемёты",
        "Shotguns": "Дробовики", "Assault Rifles": "Автоматы", "Tactical Rifles": "Тактические винтовки",
        "Sniper Rifles": "Снайперские винтовки", "Machine Guns": "Пулемёты", "Launchers": "Гранатомёты",
        "Explosives": "Взрывчатка", "Special": "Спецоружие", "Melee": "Ближний бой",
        "Sports": "Спорт", "Equipment": "Снаряжение"]
    static func read() throws -> [Item] {
        let list = try String(contentsOf: bundleData("weapons.inc"), encoding: .utf8)
        var items = [Item]()
        for raw in list.split(separator: "\n") where raw.hasPrefix("{0x") {
            let parts = raw.components(separatedBy: "\"")
            guard parts.count == 5, let group = groups[parts[3]] else { throw Problem("Ошибка в каталоге оружия.") }
            items.append(Item(id: items.count, name: parts[1], group: group))
        }
        try require(items.count == 106 && Set(items.map(\.group)).count == 14, "Неполный каталог оружия.")
        return items
    }
}

// Indices are positions in the *unfiltered* VI Trainer catalog. The UI never
// passes names, model keys or object references into the game.
struct Vehicle: Identifiable, Equatable {
    let id: Int
    let name, model: String
    let category: Int
    static let groups = ["Суперкары", "Спорткары", "Спортклассика", "Маслкары", "Купе", "Седаны",
                         "Компакты", "Кроссоверы", "Пикапы", "Внедорожники", "Фургоны", "Мотоциклы",
                         "Велосипеды", "Водный транспорт", "Вертолёты", "Самолёты", "Экстренные службы",
                         "Военная техника", "Грузовики", "Служебные", "Промышленная", "Спецтехника",
                         "Прицепы", "Поезда", "Прочее"]
    var group: String { Self.groups[category] }
    var canSeat: Bool { category != 22 && category != 23 }
    var canUseKey: Bool { canSeat && category != 12 }
    var hint: String? {
        switch category {
        case 13: "Для этой модели лучше встать у воды."
        case 14, 15: "Выбери ровную открытую площадку."
        case 22, 23: "Только создание. Игра может отклонить эту модель."
        default: nil
        }
    }
    static func read() throws -> [Vehicle] {
        let groupsFile = try String(contentsOf: bundleData("vehicle-groups.txt"), encoding: .utf8)
        var groupsByModel: [String:Int] = [:]
        for line in groupsFile.split(separator: "\n") where !line.hasPrefix("#") {
            let row = line.split(separator: " ")
            guard let head = row.first, let group = Int(head), groups.indices.contains(group) else {
                throw Problem("Неверная категория транспорта.")
            }
            for model in row.dropFirst() {
                try require(groupsByModel.updateValue(group, forKey: String(model)) == nil, "Повтор модели в каталоге.")
            }
        }
        let data = try String(contentsOf: bundleData("vehicles.inc"), encoding: .utf8)
        var list = [Vehicle](), keys = Set<UInt64>()
        for line in data.split(separator: "\n") where !line.hasPrefix("//") {
            let fields = line.components(separatedBy: "\"")
            guard fields.count == 5, line.hasPrefix("{0x"), fields[0].hasSuffix("ull, "),
                  let hash = UInt64(fields[0].dropFirst(3).dropLast(5), radix: 16), keys.insert(hash).inserted,
                  !fields[1].isEmpty, let group = groupsByModel.removeValue(forKey: fields[3]) else {
                throw Problem("Каталог транспорта не совпал с модулем Plus.")
            }
            list.append(Vehicle(id: list.count, name: fields[1], model: fields[3], category: group))
        }
        try require(list.count == 329 && groupsByModel.isEmpty && Set(list.map(\.category)).count == groups.count,
                    "Неполный каталог транспорта.")
        return list
    }
    static func search(_ list: [Vehicle], category: Int, text: String) -> [Vehicle] {
        let terms = text.split(whereSeparator: \.isWhitespace).map(String.init)
        return list.filter { item in
            (category == -1 || item.category == category) &&
            terms.allSatisfy { term in
                item.name.localizedStandardContains(term) || item.model.localizedStandardContains(term) ||
                item.group.localizedStandardContains(term)
            }
        }
    }
}

struct Live: Equatable {
    var ack = 0, result = 0, hp = 0, cap = 0, wanted = 0, flags = 0, busy = 0, cash = -1, engine = 0
    var god = false, ready = false
    var note = "", npc = "", clothes = ""
    var inVehicle: Bool { flags & 8 != 0 }
    init() {}
    init?(_ text: String) {
        let rows = text.components(separatedBy: "\n")
        guard rows.count >= 4, text.utf8.count < 4096 else { return nil }
        let header = rows[0].split(separator: " ")
        let n = header.dropFirst().compactMap { Int($0) }
        guard header.first == "P1", header.count == 12, n.count == 11, (0...1).contains(n[2]),
              (0...15).contains(n[6]), (0...5).contains(n[7]), (0...1).contains(n[9]) else { return nil }
        ack = n[0]; result = n[1]; ready = n[2] == 1 && n[10] > 0
        hp = n[3]; cap = n[4]; wanted = n[5]; flags = n[6]; busy = n[7]; cash = n[8]
        god = n[9] == 1; engine = n[10]
        note = rows[1]; npc = rows[2]; clothes = rows[3]
    }
}
enum Action: Int, CaseIterable {
    case cash = 1, stats, relationship, give, all, equip, refill, unlimited, clip, heal, armour, stamina, clear, clean
    case spawn = 15, access
    case god = 20, npc, restore, copyClothes, baseClothes
    func line(_ id: Int, _ args: [Int]) -> String {
        let numbers = [id, rawValue] + args + Array(repeating: 0, count: 5 - args.count)
        return "P1 " + numbers.map { String($0) }.joined(separator: " ") + "\n"
    }
}
enum Phase { case idle, checking, occupied, starting, waiting, live, finished, failed }
func translated(_ raw: String) -> String {
    let messages: [String:String] = [
        "Ready": "Выбери действие. Ничего не применяется автоматически.",
        "Ammo on": "Бесконечные патроны включены.", "Ammo off": "Бесконечные патроны выключены.",
        "Clip on": "Перезарядка отключена.", "Clip off": "Обычная перезарядка восстановлена.",
        "Stamina on": "Бесконечная выносливость включена.", "Stamina off": "Обычная выносливость восстановлена.",
        "Your character isn't loaded.": "Дождись появления персонажа в игре.",
        "Hold a weapon first.": "Сначала возьми оружие в руки.",
        "Wanted level cleared.": "Розыск снят.",
        "All cleaned up.": "Следы крови и воды убраны.",
        "Body armour refilled.": "Броня восстановлена.",
        "You're not wearing body armour, so there's nothing to refill.": "На персонаже нет бронежилета.",
        "Ammo refilled for the weapon in your hands.": "Боезапас текущего оружия пополнен.",
        "Couldn't read your maximum health.": "Игра не вернула максимум здоровья.",
        "Lucia's stats updated.": "Характеристики Люсии обновлены.",
        "Jason's stats updated.": "Характеристики Джейсона обновлены.",
        "Giving every weapon...": "Идёт выдача оружия и снаряжения.",
        "Stopped giving weapons: your character changed.": "Персонаж сменился. Выдача остановлена.",
        "Setting the relationship...": "Обновляются отношения героев.",
        "Couldn't reach the relationship right now.": "Отношения сейчас недоступны.",
        "The game didn't take the relationship change.": "Игра отклонила изменение отношений.",
        "Couldn't read your money right now.": "Баланс недоступен. Попробуй вне задания.",
        "Couldn't read your money. Nothing more was added.": "Баланс недоступен. Выдача остановлена.",
        "Still adding the previous amount.": "Предыдущая сумма ещё зачисляется.",
        "The game refused the money request.": "Игра отклонила запрос на деньги.",
        "Player left": "Персонаж недоступен. Выполнение остановлено.",
        "No room to spawn there. Move to an open spot and try again.": "Впереди мало места. Найди свободную площадку.",
        "Couldn't read your position.": "Игра не вернула позицию героя.",
        "Still spawning the previous vehicle.": "Предыдущая модель ещё загружается.",
        "The game refused the spawn (it faulted). Check the log.": "Игра отклонила создание. Открой журнал Plus.",
        "Spawned, but couldn't find the new vehicle to put you in.": "Игра приняла запрос, но машина не найдена. Осмотрись перед повтором.",
        "Car: unconfirmed": "Запрос принят, но появление машины пока не подтверждено.",
        "Car: pool": "Транспорт ещё не загрузился. Попробуй чуть позже.",
        "Car: queued": "Запрос принят. Жду появления машины.",
        "Car: ambiguous": "Рядом появилось несколько одинаковых машин. Выбери нужную пешком.",
        "Car: occupied": "За рулём уже кто-то есть. Посадка отменена.",
        "Car: no nearby": "Нет свободной машины в 5 м. Подойди к двери нужной машины.",
        "Car: not seated": "Машина сменилась или недоступна. Сядь за руль и повтори.",
        "Car: stopped": "Персонаж сменился. Действие с транспортом остановлено.",
        "Car: gone": "Игра убрала машину до подтверждения."
    ]
    if let s = messages[raw] { return s }
    if raw.hasPrefix("CAR|") {
        let parts = raw.components(separatedBy: "|")
        guard parts.count == 4 else { return "Проверь состояние машины в игре." }
        var bits: [String] = []
        if !parts[1].isEmpty { bits.append("Создано: \(parts[1]).") }
        if parts[2] == "driver" { bits.append("Персонаж за рулём.") }
        if parts[2] == "miss" { bits.append("Посадку подтвердить не удалось.") }
        switch parts[3] {
        case "ready": bits.append("Двери разблокированы, ключ не требуется.")
        case "sent": bits.append("Команда отправлена. Проверь запуск без ключа.")
        case "failed": bits.append("Не удалось снять блокировку запуска.")
        case "locked": bits.append("Ключ ещё нужен. Попробуй из салона.")
        default: break
        }
        return bits.joined(separator: " ")
    }
    if raw.hasPrefix("Loading the ") { return "Загружаю модель транспорта." }
    if raw.hasPrefix("Couldn't load the ") { return "Модель не загрузилась за 15 секунд. Выбери другую." }
    if raw.contains("isn't a valid vehicle") || raw.contains("can't be spawned") { return "Модель недоступна для создания в этой сборке." }
    if raw.hasPrefix("The game couldn't create") { return "Игра не смогла создать транспорт. Смени место или модель." }
    if raw.hasPrefix("Money added.") { return "Игра подтвердила баланс: " + (raw.components(separatedBy: ": ").last ?? "") }
    if raw.hasPrefix("Adding $") { return "Зачисление денег. Дождись подтверждения." }
    if raw.hasPrefix("Money stopped") { return "Игра не подтвердила сумму. Проверь баланс перед повтором." }
    if raw.hasPrefix("The game refused") { return "Игра отклонила действие. Проверь персонажа и сюжетный этап." }
    if raw.hasPrefix("Gave you ") && raw.contains("weapons and items") {
        return "Отправлено заявок на новые предметы: " + String(raw.dropFirst(9).prefix(while: \.isNumber)) + "."
    }
    if raw.hasPrefix("Gave you the ") { return "Выдача: " + raw.dropFirst(13) }
    if raw.hasPrefix("Equipped the ") { return "В руках: " + raw.dropFirst(13) }
    if raw.hasPrefix("You don't have") { return "Сначала выдай этот предмет." }
    if raw.hasPrefix("Requested ") { return "Оружие уже есть. Запрошены дополнительные патроны." }
    if raw.contains("isn't in this game build") { return "Предмет недоступен в этой версии игры." }
    if raw.hasPrefix("Healed to") { return "Здоровье восстановлено." }
    if raw.hasPrefix("Relationship set to ") { return "Отношения героев: " + raw.dropFirst(20) }
    if raw.hasPrefix("The game kept") { return "Сейчас игра не даёт снять розыск." }
    return raw
}

@MainActor
final class PanelModel: ObservableObject {
    @Published var phase: Phase = .idle
    @Published var live = Live()
    @Published var info = ""
    @Published var pending = 0
    @Published var selectedPage = 0
    @Published var pinned = true
    @Published var lastLog: URL?
    @Published private(set) var mode: DisplayMode
    @Published private(set) var currentMode: DisplayMode?
    let items: [Item]
    let vehicles: [Vehicle]
    var process: Process?
    var session: URL?
    var lastAction: Action?
    private var timer: Timer?
    private var begin = Date()
    private var lastStamp = Date.distantPast
    private var lastSeq = 0
    var canSend: Bool { phase == .live && live.ready && live.busy == 0 && pending == 0 }
    var running: Bool { process?.isRunning == true || phase == .checking }
    var retry: Bool { phase == .idle || phase == .occupied || phase == .finished || (phase == .failed && !running) }
    init(_ items: [Item]) throws {
        self.items = items
        vehicles = try Vehicle.read()
        mode = DisplayMode(rawValue: UserDefaults.standard.string(forKey: "plusDisplay") ?? "") ?? .fast
    }
    func choose(_ choice: DisplayMode) {
        mode = choice
        UserDefaults.standard.set(choice.rawValue, forKey: "plusDisplay")
    }
    var nextRun: Bool { currentMode != nil && currentMode != mode }
    var phaseName: String {
        switch phase {
        case .idle: return "До запуска"
        case .checking: return "Проверка"
        case .occupied: return "Другая игра"
        case .starting: return "Запуск"
        case .waiting: return "Загрузка"
        case .live: return live.busy == 0 ? "На связи" : "В работе"
        case .finished: return "Игра закрыта"
        case .failed: return "Нет связи"
        }
    }
    var message: String {
        if !info.isEmpty { return info }
        if pending != 0 { return "Запрос отправлен. Вернись в игру, если она на паузе." }
        if phase == .idle { return "Выбери графику внизу панели и нажми «Запустить»." }
        if phase != .live { return "Пока нет персонажа, действия недоступны." }
        if live.result != 0 { return [1:"Персонаж недоступен. Возобнови игру.", 2:"Проверь выбранные значения.", 3:"Подожди завершения текущей операции.", 4:"Запрос устарел и отменён."][live.result] ?? "Действие недоступно." }
        switch live.busy {
        case 1: return "Деньги поступают частями. Дождись подтверждения баланса."
        case 2: return "Выдача по одному предмету. Не переключай персонажа."
        case 3: return "Игра обновляет отношения героев."
        case 4: return "Загрузка и поиск новой машины. Не переключай персонажа."
        case 5: return "Проверяю машину и блокировку запуска в игре."
        default: break
        }
        switch lastAction {
        case .god: return live.god ? "Бессмертие включено в F4." : "Бессмертие выключено."
        case .npc, .restore: return "F4 · " + (live.npc == "Original Character" ? "Основной персонаж" : live.npc)
        case .copyClothes, .baseClothes: return "F4 · Одежда: " + live.clothes
        default: return translated(live.note)
        }
    }
    func start() {
        guard !running else { return }
        pending = 0; lastAction = nil; live = Live(); lastLog = nil; session = nil; currentMode = nil
        phase = .checking; info = "Проверяю игру, графику и сохранения Plus."
        do {
            if try gameBusy() {
                phase = .occupied
                info = "Закрой текущий WinMac и нажми «Запустить». Этот сеанс не изменён."
                return
            }
            let id = runID()
            let p = try plan(id, mode: mode)
            let (dir,log) = try prepareRun(id, process: p)
            lastLog = log
            session = dir
            p.terminationHandler = { [weak self] child in
                let result = child.terminationStatus
                DispatchQueue.main.async { self?.ended(result, dir: dir) }
            }
            try p.run()
            process = p; currentMode = mode
            begin = Date(); lastStamp = .distantPast
            phase = .starting
            info = "Сейв скопирован в резерв. Запускаю игру и подготавливаю графику."
            timer?.invalidate()
            let watch = Timer(timeInterval: 0.28, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            }
            RunLoop.main.add(watch, forMode: .common)
            timer = watch
        } catch {
            phase = .failed; info = error.localizedDescription
        }
    }
    func ended(_ code: Int32, dir: URL) {
        guard session == dir else { return }
        timer?.invalidate(); timer = nil
        phase = code == 0 ? .finished : .failed
        info = code == 0 ? "Сеанс завершён. Сохранения Plus остаются у тебя на Mac." : "Игра завершилась с кодом \(code). Открой журнал запуска."
        if let f = process?.standardOutput as? FileHandle { try? f.close() }
        process = nil; pending = 0; session = nil; live = Live(); currentMode = nil
        if dir.deletingLastPathComponent() == plusRun && dir.lastPathComponent.hasPrefix("run-") {
            for leaf in ["owner", "state", "state.tmp", "request"] {
                try? FileManager.default.removeItem(at: dir.appendingPathComponent(leaf))
            }
            _ = rmdir(dir.path)
        }
    }
    func poll() {
        guard let dir = session else { return }
        if pending > 0 && Date().timeIntervalSince1970 - Double(pending)/1000 > 10 {
            pending = 0
            info = "Нет подтверждения. Сверь результат в игре перед повтором."
        }
        let url = dir.appendingPathComponent("state")
        guard let m = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else {
            if lastStamp != .distantPast {
                phase = .waiting; info = "Жду обновления данных игры."
            } else if Date().timeIntervalSince(begin) > 120 {
                info = "Жду модуль игры. Если загрузка зависла, проверь журнал."
            }
            return
        }
        if Date().timeIntervalSince(m) > 5 {
            phase = .waiting; info = "Нет свежих данных. Возобнови игру или проверь журнал."
            return
        }
        guard m != lastStamp else { return }
        guard let s = try? String(contentsOf: url, encoding: .utf8), let value = Live(s) else {
            phase = .waiting; info = "Жду корректные данные игрового модуля."; return
        }
        lastStamp = m
        if live != value { live = value }
        if pending > 0 && value.ack == pending { pending = 0; info = "" }
        if value.engine < 0 {
            phase = .failed; info = "Тренер остановлен (\(value.engine)). Проверь журнал Plus."
            return
        }
        if value.ready {
            if phase != .live { info = ""; phase = .live }
        } else {
            phase = .waiting; info = "Модуль подключён. Загрузи сюжет и выйди из паузы."
        }
    }
    func send(_ action: Action, _ params: [Int] = []) {
        guard canSend, params.count <= 5, let dir = session else { return }
        if action == .spawn {
            guard params.count == 3, vehicles.indices.contains(params[0]),
                  params.dropFirst().allSatisfy({ $0 == 0 || $0 == 1 }) else {
                info = "Выбери модель из каталога."; return
            }
        }
        if action == .access && params != [live.inVehicle ? 0 : 1] {
            info = "Цель изменилась. Проверь машину и повтори."; return
        }
        let now = max(lastSeq+1, Int(Date().timeIntervalSince1970 * 1000))
        let file = dir.appendingPathComponent("request")
        do {
            try require(!FileManager.default.fileExists(atPath: file.path), "Подожди ответа игры.")
            try Data(action.line(now, params).utf8).write(to: file, options: .atomic)
            lastSeq = now; pending = now; lastAction = action; info = ""
        } catch { info = "Запрос не отправлен: " + error.localizedDescription }
    }
}
