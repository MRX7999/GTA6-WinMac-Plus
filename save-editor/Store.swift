import Foundation
import CryptoKit
import Darwin

struct Save: Decodable, Identifiable, Equatable {
    let id, header, name, progress, about, ref, url, group, note: String
    let slot, version, saved, mtime, bytes: Int
    let primary: Int?
    let featured: Bool
    var short: String {
        name.replacingOccurrences(of: "(Автосохранение) ", with: "")
            .replacingOccurrences(of: "(Autosave) ", with: "")
    }
    var stamp: String { readableTime(saved) }
    var fileStamp: String { readableTime(mtime) }
    private func readableTime(_ time: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd.MM.yyyy  HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(time)))
    }
    func matches(_ text: String) -> Bool {
        let s = [name, progress, about, group, note].joined(separator: " ")
        return text.split(whereSeparator: \.isWhitespace).allSatisfy { s.localizedCaseInsensitiveContains(String($0)) }
    }
}

struct SaveProblem: LocalizedError {
    let message: String
    init(_ text: String) { message = text }
    var errorDescription: String? { message }
}
private func ensure(_ ok: Bool, _ text: String) throws {
    if !ok { throw SaveProblem(text) }
}
private let fm = FileManager.default
private let userHome = fm.homeDirectoryForCurrentUser
private let plusHome = userHome.appendingPathComponent("Library/Application Support/WinMac/Odyssey/Plus")
private let plusRun = userHome.appendingPathComponent("Games/WinMac-Plus/target/plus")
private let gamePath = userHome.appendingPathComponent("Games/Play WinMac Plus.command")
private let relative = "7952987A/saves/0009000000000001/00000000-0000-0000-0000-00007952987a"
private let perms: [FileAttributeKey:Any] = [.posixPermissions: 0o700]
private let fileKeys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey, .linkCountKey, .fileSizeKey]

func verified(_ url: URL, folder: Bool = true) throws {
    let v = try url.resourceValues(forKeys: fileKeys)
    let plain = v.isRegularFile == true && v.linkCount == 1
    try ensure(v.isSymbolicLink != true && (folder ? v.isDirectory == true : plain)
        && url.resolvingSymlinksInPath().path == url.path, "Неподходящий путь или ссылка: \(url.lastPathComponent)")
}
private func children(_ dir: URL) throws -> [String] { try fm.contentsOfDirectory(atPath: dir.path) }
private func ordinaryTree(_ dir: URL) throws {
    try verified(dir)
    for item in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(fileKeys)) {
        let v = try item.resourceValues(forKeys: fileKeys)
        if v.isDirectory == true && v.isSymbolicLink != true {
            try ordinaryTree(item)
        } else {
            try ensure(v.isRegularFile == true && v.linkCount == 1 && v.isSymbolicLink != true,
                       "В профиле есть ссылка либо особый файл. Изменений нет.")
        }
    }
}
private func load(_ url: URL, max: Int) throws -> Data {
    try verified(url, folder: false)
    let n = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
    try ensure((0...max).contains(n), "Неожиданный размер: \(url.lastPathComponent)")
    let data = try Data(contentsOf: url)
    try ensure(data.count == n, "Файл изменился. Обнови список.")
    return data
}
private func digest(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
private func u32(_ data: Data, _ at: Int) -> Int {
    (0..<4).reduce(0) { $0 | (Int(data[at+$1]) << ($1*8)) }
}
private func longName(_ data: Data, _ at: Int) -> String {
    let words = stride(from:at, to:at+260, by:2).map { UInt16(data[$0]) | (UInt16(data[$0+1]) << 8) }
    return String(decoding: words.prefix(while: { $0 != 0 }), as: UTF16.self)
}
private func plainName(_ n: Int) -> String { String(format: "SARC%04d", n) }
func folderName(_ n: Int) -> String {
    let s = plainName(n)
    let hash = s.utf8.reduce(0xcbf29ce484222325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
    return s + String(format: "~%016llx", hash)
}
private func meta(_ n: Int) -> Data {
    let name = plainName(n)
    var bytes = Data()
    for s in [name,name,"Save Game Data","Save Game Header"] {
        var len = UInt32(s.utf8.count).littleEndian
        withUnsafeBytes(of: &len) { bytes.append(contentsOf: $0) }
        bytes.append(contentsOf: s.utf8)
    }
    return bytes
}
struct Choice: Equatable {
    let index: Int
    let previous: String?
}
struct State {
    var installed: [String:Int] = [:]
    var choice: Choice?
    var busy = false
}
private struct Mark: Codable {
    let slot: Int
    let id: String
}

struct Store {
    let plus, root, run, saves, provider, backups: URL
    let all: [Save]
    private let lookup: [String:Save]
    private var marker: URL { root.appendingPathComponent("selection.json") }

    static func local() throws -> Store {
        guard let index = Bundle.main.url(forResource: "Catalog", withExtension: "json") else {
            throw SaveProblem("Не найден каталог.")
        }
        return try Store(plus: plusHome, run: plusRun, index: index)
    }
    init(plus: URL, run: URL, index: URL) throws {
        #if QA
        // The fixture build may operate only inside a new private temporary tree.
        let work = URL(fileURLWithPath: fm.currentDirectoryPath).resolvingSymlinksInPath()
        try ensure(work.lastPathComponent.hasPrefix("save-build.")
                   && work.deletingLastPathComponent().lastPathComponent == "build"
                   && plus.deletingLastPathComponent().path == work.path
                   && plus.lastPathComponent.hasPrefix("PlusSaves-QA-")
                   && run.path == plus.appendingPathComponent("TestRun").path
                   && index.path == plus.appendingPathComponent("SaveLibrary/Catalog.json").path,
                   "Expected an isolated QA fixture")
        #endif
        self.plus = plus
        self.run = run
        self.root = plus.appendingPathComponent("SaveLibrary")
        self.saves = plus.appendingPathComponent("Saves")
        self.provider = saves.appendingPathComponent(relative)
        self.backups = plus.appendingPathComponent("Backups")
        let items = try JSONDecoder().decode([Save].self, from: load(index, max: 2_000_000))
        try ensure(!items.isEmpty && items.count == Set(items.map(\.id)).count, "Неоднозначный каталог.")
        for entry in items {
            try ensure([entry.id,entry.header].allSatisfy { $0.count == 64 && $0.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } }
                       && entry.url.hasPrefix("https://vgtimes.ru/games/gta-6/files/")
                       && (100_000...8_388_608).contains(entry.bytes), "Неверная запись в каталоге.")
        }
        all = items
        lookup = Dictionary(uniqueKeysWithValues: items.map { ($0.id,$0) })
        for p in [plus,root,root.appendingPathComponent("Items"),run,saves,provider,backups] { try verified(p) }
    }
    func material(_ item: Save) throws -> (Data,Data) {
        let dir = root.appendingPathComponent("Items").appendingPathComponent(item.id)
        try verified(dir)
        let data = try load(dir.appendingPathComponent("0"), max: 8_388_608)
        let h = try load(dir.appendingPathComponent("1"), max: 296)
        try ensure(data.count == item.bytes && data.count >= 300 && h.count == 296 && digest(data) == item.id
            && digest(h) == item.header && data.prefix(4) == Data("ASAV".utf8) && u32(h,0) == 6
            && u32(h,4) == data.count && data[32..<40] == h[16..<24] && u32(h,16) == item.saved
            && longName(h,36) == item.name && longName(data,40) == item.name, "Повреждена копия «\(item.name)».")
        return (data,h)
    }
    // An unknown file, a second version or any in-game edit retires a managed slot.
    private func knownID(_ dir: URL, _ slot: Int) throws -> String? {
        try verified(dir)
        guard try children(dir) == ["v1"] else { return nil }
        let v = dir.appendingPathComponent("v1")
        try verified(v)
        guard try Set(children(v)) == ["0","1","manifest"],
              try load(v.appendingPathComponent("manifest"), max: 512) == meta(slot) else {return nil}
        let id = digest(try load(v.appendingPathComponent("0"), max: 8_388_608))
        guard let e = lookup[id], digest(try load(v.appendingPathComponent("1"), max: 296)) == e.header else { return nil }
        return id
    }
    func gameBusy() throws -> Bool {
        if try children(run).contains(where: { $0.hasPrefix("run-") }) { return true }
        #if QA
        // QA simulates a running game with run-*; no processes or live data are involved.
        return false
        #else
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath:"/bin/ps")
        p.arguments = ["-axo","comm="]
        p.standardOutput = pipe
        try p.run()
        let lines = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        try ensure(p.terminationStatus == 0 && !lines.isEmpty, "Не удалось проверить запущенные игры.")
        let names: Set<String> = ["winmac.exe","game_scarlett_master.exe","winmacplus","odyssey-f4","odyssey-launch","startup-fit"]
        return String(decoding:lines,as:UTF8.self).split(separator:"\n").contains { line in
            let s = line.trimmingCharacters(in:.whitespaces).replacingOccurrences(of:"\\", with:"/")
            return names.contains((s as NSString).lastPathComponent.lowercased())
        }
        #endif
    }
    func state() throws -> State {
        for dir in [root,provider,run] { try verified(dir) }
        var info = State()
        info.busy = try gameBusy()
        let dirs = try children(provider)
        let mark = try? JSONDecoder().decode(Mark.self, from: load(marker, max:1024))
        for slot in 0...14 {
            let reserved = dirs.filter { $0.uppercased().hasPrefix(plainName(slot)) }
            if reserved.isEmpty {
                if info.choice == nil && slot >= 5 { info.choice = Choice(index:slot,previous:nil) }
                continue
            }
            guard reserved == [folderName(slot)],
                  let id = try? knownID(provider.appendingPathComponent(folderName(slot)),slot) else { continue }
            info.installed[id] = info.installed[id] ?? slot
            if slot >= 5 && mark?.slot == slot && mark?.id == id {
                info.choice = Choice(index:slot, previous:id)
            }
        }
        return info
    }
    private func fresh(_ item: Save, _ proposed: Choice) throws {
        let current = try state()
        try ensure(!current.busy, "Выйди из игры и закрой панель Plus.")
        try ensure(current.choice == proposed && current.installed[item.id] == nil && (5...14).contains(proposed.index),
                   "Список слотов изменился. Обнови его перед выбором.")
    }
    @discardableResult
    func put(_ item: Save, in dest: Choice) throws -> URL {
        try ensure(lookup[item.id] == item, "Выбери файл из каталога.")
        try verified(root)
        let fd = Darwin.open(root.appendingPathComponent(".lock").path, O_RDWR | O_CREAT | O_EXLOCK | O_NONBLOCK | O_NOFOLLOW, 0o600)
        try ensure(fd >= 0, "Библиотека уже занята. Попробуй ещё раз.")
        defer { Darwin.close(fd) }
        try fresh(item,dest)
        let (d,h) = try material(item)
        for dir in [plus,backups,root] { try verified(dir) }
        try ordinaryTree(saves)
        let stamp = ISO8601DateFormatter().string(from:Date()).replacingOccurrences(of:":", with:".")
        let key = stamp + "-" + UUID().uuidString.prefix(8)
        let backup = backups.appendingPathComponent("library-" + key)
        try fm.copyItem(at:saves,to:backup)
        try ensure(fm.contentsEqual(atPath:saves.path,andPath:backup.path), "Не удалась проверка резервной копии.")
        let stage = root.appendingPathComponent("copy-" + key)
        let dir = stage.appendingPathComponent("v1")
        try fm.createDirectory(at:stage, withIntermediateDirectories:false, attributes:perms)
        try fm.createDirectory(at:dir, withIntermediateDirectories:false, attributes:perms)
        for (name,bytes) in [("0",d),("1",h),("manifest",meta(dest.index))] {
            let path = dir.appendingPathComponent(name)
            try bytes.write(to:path,options:.withoutOverwriting)
            try fm.setAttributes([.posixPermissions:0o600, .modificationDate:Date(timeIntervalSince1970:TimeInterval(item.mtime))],ofItemAtPath:path.path)
        }
        let live = provider.appendingPathComponent(folderName(dest.index))
        try ensure(try knownID(stage,dest.index) == item.id && fm.contentsEqual(atPath:saves.path,andPath:backup.path),
                   "Во время подготовки сейвы изменились. Профиль не затронут.")
        try fresh(item,dest)
        let mode = dest.previous == nil ? UInt32(RENAME_EXCL) : UInt32(RENAME_SWAP)
        try ensure(renamex_np(stage.path,live.path,mode) == 0, "Не удалось безопасно поместить копию в слот.")
        // Only a byte-identical library copy is eligible for an exchange. The original
        // profile is also retained in Backups, outside the provider's enumeration.
        if let prev = dest.previous {
            guard (try? knownID(stage,dest.index)) == prev else {
                if (try? knownID(live,dest.index)) == item.id { _ = renamex_np(stage.path, live.path, UInt32(RENAME_SWAP)) }
                throw SaveProblem("Слот изменился во время выбора. Резервная копия: \(backup.lastPathComponent)")
            }
        }
        try ensure(try knownID(live,dest.index) == item.id, "Проверь добавленный слот. Копия: \(backup.lastPathComponent)")
        try JSONEncoder().encode(Mark(slot:dest.index,id:item.id)).write(to:marker,options:.atomic)
        if dest.previous != nil && fm.contentsEqual(atPath:stage.path,andPath:backup.appendingPathComponent(relative).appendingPathComponent(folderName(dest.index)).path) {
            try? fm.removeItem(at:stage)
        }
        return backup
    }
    func check() throws {
        for item in all { _ = try material(item) }
        let details = try state()
        print("OK: \(all.count) checked pairs, \(all.filter(\.featured).count) checkpoints, \(details.installed.count) in Plus, busy=\(details.busy)")
        for entry in all where details.installed[entry.id] != nil {
            print("Slot \(details.installed[entry.id]!+1): \(entry.progress) \(entry.name) / \(entry.stamp)")
        }
        try verified(gamePath,folder:false)
        try ensure(fm.isExecutableFile(atPath: gamePath.path), "Проверь запуск Plus.")
    }
    func play() throws {
        try ensure(try !gameBusy(), "Игра или панель уже запущена.")
        try verified(gamePath,folder:false)
        let task = Process()
        task.executableURL = gamePath
        task.currentDirectoryURL = gamePath.deletingLastPathComponent()
        try task.run()
        task.waitUntilExit()
        try ensure(task.terminationStatus == 0, "Не удалось запустить WinMac Plus.")
    }
}
