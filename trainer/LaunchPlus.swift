// Local WinMac Plus only. Never consult or modify the stock/F4 user defaults.
// Compile alongside tools/macos/launcher/{Launch,CommunityModel}.swift.
import AppKit
import Foundation
import Metal
import MetalFX
import CryptoKit

private let fm = FileManager.default
let root: URL = {
    let bundle = Bundle.main.bundleURL
    if bundle.pathExtension == "app" { return bundle.deletingLastPathComponent().standardizedFileURL }
    return URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
}()
let plusHome = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/WinMac/Odyssey/Plus", isDirectory: true)
let backups = plusHome.appendingPathComponent("Backups", isDirectory: true)
let saves = plusHome.appendingPathComponent("Saves", isDirectory: true)
let logs = root.appendingPathComponent("bench-logs", isDirectory: true)
let plusRun = root.appendingPathComponent("target/plus", isDirectory: true)
let gameStamp = "e95020b2fa4a721db3df59fdecf75621730ac559d8835252f6c3b658d5a08993"
private let target = root.appendingPathComponent("target", isDirectory: true)
private let prefix = target.appendingPathComponent("wineprefix-play", isDirectory: true)
private let wine = target.appendingPathComponent("wine-cx/bin/wine")
private var dataDir: String { "Z:" + saves.path.replacingOccurrences(of: "/", with: "\\") }

// The window fix is independent of the upscaler. Keep the original 720p path.
private func stockBridge(_ s: Settings) -> String {
    if s.extra["WINMAC_ODYSSEY_WINDOW"] != nil { return "metal-odyssey-fit" }
    if s.fsrMode != nil { return "metal-fsr4" }
    return s.environment["BRIDGE_DIR"] == "metal-speaker-trial" ? "metal-speaker-trial" : "metal"
}
struct Problem: LocalizedError {
    let reason: String
    init(_ reason: String) { self.reason = reason }
    var errorDescription: String? { reason }
}
func require(_ ok: Bool, _ reason: String) throws {
    if !ok { throw Problem(reason) }
}
private func digest(_ file: URL) throws -> String {
    let input = try FileHandle(forReadingFrom: file)
    defer { try? input.close() }
    var hash = SHA256()
    while let bytes = try input.read(upToCount: 1 << 20), !bytes.isEmpty { hash.update(data: bytes) }
    return hash.finalize().map { String(format: "%02x", $0) }.joined()
}
private func check(_ s: Settings, mode: DisplayMode) throws {
    if let reason = s.problem(root: root) { throw Problem(reason) }
    try require(try digest(URL(fileURLWithPath: s.exe)) == gameStamp,
                "EXE изменился. Plus предназначен только для проверенной версии 1.0.2.1.")
    try require(s.supportsOutput(mode.output) && mode.matches(s.environment),
                "Несовместимый режим графики Plus: \(mode.label).")
    try require(!s.wineArm64, "Модуль Odyssey собран для Wine x86_64. Для ARM64 используй WinMac.app.")
    let bridge = stockBridge(s)
    let files = [".winmac-root", "tools/macos/play-main-mac.sh", "tools/macos/winmac.sh",
                 "target/x86_64-pc-windows-gnullvm/release/wmplus-story.dll",
                 "target/wine-cx/bin/wine", "target/wine-cx/lib/external/D3DMetal.framework/Versions/A/Resources/libmetalirconverter.dylib",
                 "target/x86_64-pc-windows-gnullvm/release/winmac.exe", "target/metal/x86_64-windows/winmac_metal.dll",
                 "target/\(bridge)/x86_64-windows/winmac_metal.dll", "target/\(bridge)/x86_64-unix/winmac_metal.so",
                 "target/\(bridge)/arm64-unix/winmac_metal.dylib", "target/\(bridge)/gpu-family"]
    for file in files {
        try require(fm.isReadableFile(atPath: root.appendingPathComponent(file).path), "Отсутствует \(file)")
    }
    let lib = target.appendingPathComponent("x86_64-pc-windows-gnullvm/release/wmplus-story.dll")
    let original = bundleData("Story.bin")
    try require(try digest(lib) == digest(original), "Версия модуля мода не совпала с версией панели.")
    try require(fm.isExecutableFile(atPath: root.appendingPathComponent("target/wine-cx/bin/wine").path), "Wine не готов.")
    let signature = Process()
    signature.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    signature.currentDirectoryURL = root
    signature.arguments = ["--verify", "--strict", "target/\(bridge)/x86_64-unix/winmac_metal.so",
                           "target/\(bridge)/arm64-unix/winmac_metal.dylib", "target/\(bridge)/gpu-family"]
    try signature.run()
    signature.waitUntilExit()
    try require(signature.terminationStatus == 0, "Не прошла проверка подписи \(bridge).")
    if let mode = s.fsrMode {
        let runtime = Settings.fsrRuntime(root: root)
        let noted = try String(contentsOf: root.appendingPathComponent("target/\(bridge)/fsr4-root"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        try require(Settings.fsrInstalled(root: root) && runtime.path == noted,
                    "FSR 4 отсутствует или изменился. Проверь System → FSR 4 в WinMac.app.")
        let family = mode.hasPrefix("full") ? "411" : "412"
        let variant = mode == "full-lossy" ? "_lossy" : ""
        let tier = mode == "lite" && s.values["WINMAC_OUTPUT"] == "2560x1440" ? "2160" : "1080"
        var required = ["fsr\(family)_native_\(tier)\(variant)/fsr411_native_weights.bin"]
        if mode.hasSuffix("-rg") {
            try require(Settings.fsrReducedGrid(root: root), "FSR 4 Reduced Grid не установлен.")
            required.append(mode == "full-rg" ? "rg_heads_full_normal.bin" : "rg_heads_lite_normal.bin")
        }
        for item in required {
            let u = runtime.appendingPathComponent("build/" + item)
            try require((try u.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) > 0, "Нет модели \(item)")
        }
    }
    if s.environment["WINMAC_METALFX_FG"] == "1" {
        guard #available(macOS 26, *), Settings.frameGeneration,
              let device = MTLCreateSystemDefaultDevice(), MTLFXFrameInterpolatorDescriptor.supportsDevice(device)
        else { throw Problem("MetalFX Frame Interpolation недоступна на этом GPU.") }
        if mode == .metalFX {
            try require(s.fsrMode == nil && MTLFXTemporalScalerDescriptor.supportsDevice(device) &&
                        MTLFXTemporalScalerDescriptor.supportedInputContentMaxScale(device: device) >= 2,
                        "На этом GPU недоступно масштабирование MetalFX Temporal ×2.")
        }
    }
}

// Refuse to fall back to the launcher's shared Saves folder or to another prefix.
func checkIsolation() throws {
    try require(root.lastPathComponent == "WinMac-Plus", "Приложение должно находиться в WinMac-Plus.")
    for dir in [root, target, prefix, prefix.appendingPathComponent("drive_c"), plusHome, backups, plusRun, logs, saves, saves.appendingPathComponent("7952987A/saves")] {
        var isDir: ObjCBool = false
        try require(dir.resolvingSymlinksInPath().path == dir.path && fm.fileExists(atPath: dir.path, isDirectory: &isDir)
                    && isDir.boolValue && fm.isWritableFile(atPath: dir.path), "Проверь отдельную папку: \(dir.path)")
    }
    for path in [prefix.appendingPathComponent("user.reg"), saves.appendingPathComponent("controls.ini"),
                 target.appendingPathComponent("release/winmac"), target.appendingPathComponent("dxc-d3dmetal")] {
        try require(fm.isReadableFile(atPath: path.path) && path.resolvingSymlinksInPath().path == path.path, "Проверь файл: \(path.path)")
    }
    for (drive, to) in [("c:", "../drive_c"), ("z:", "/")] {
        let link = prefix.appendingPathComponent("dosdevices/" + drive)
        try require(try fm.destinationOfSymbolicLink(atPath: link.path) == to, "Проверь диск Wine \(drive)")
    }
    guard let files = fm.enumerator(at: saves, includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey,.linkCountKey]) else {
        throw Problem("Не читаются сохранения Plus.")
    }
    for case let file as URL in files {
        let v = try file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .linkCountKey])
        try require(v.isSymbolicLink != true && !(v.isRegularFile == true && (v.linkCount ?? 1) > 1),
                    "В сохранениях Plus найдена ссылка. Запуск отменён.")
    }
}

private func modSettings(_ current: Settings) -> Settings {
    var s = current
    // This build only ships the x86-64 Wine runtime. Fit and windowed startup
    // are invariant even if the launcher or a shell provides a stretch switch.
    s.values[wineRuntime.id] = nil
    s.values["WINMAC_METAL_ASPECT_16_9"] = nil
    s.values["WINMAC_PREWARM"] = nil
    // Only carry the Odyssey graphics overrides, not arbitrary plugin or path overrides.
    s.extra = [
        "WINMAC_FRAME_RATE": current.extra["WINMAC_FRAME_RATE"] ?? "30",
        "WINMAC_METAL_DISPLAY_SYNC": current.extra["WINMAC_METAL_DISPLAY_SYNC"] ?? "1",
        "WINMAC_METAL_DRAWABLE": "game",
        "WINMAC_COMPUTE_WAIT_MS": "200", "WINMAC_EARLY_CACHED": "0",
        "WINMAC_TRAINER": "1", "WINMAC_REVISION": "Plus 1.1 · F4 + VI",
        "WINMAC_SAVES_FOLDER": "0", "WINMAC_DATA_DIR": dataDir,
        "WINMAC_CONTROLS_FILE": dataDir + "\\controls.ini"
    ]
    return s
}

private func launch(_ s: Settings, recent: Bool, session: String) throws -> Process {
    let p = s.process(root: root)
    let keep: Set<String> = ["HOME", "USER", "LOGNAME", "SHELL", "TMPDIR", "LANG", "TERM", "TZ",
                             "__CF_USER_TEXT_ENCODING", "SSH_TTY", "TERM_PROGRAM", "COLORTERM"]
    var env = ProcessInfo.processInfo.environment.filter { keep.contains($0.key) || $0.key.hasPrefix("LC_") }
    env.merge(s.environment) { _, explicit in explicit }
    env["PATH"] = "/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:/usr/local/bin:\(NSHomeDirectory())/.cargo/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    env["WINEPREFIX"] = prefix.path
    env["WINE"] = wine.path
    env["CARGO_TARGET_DIR"] = target.path
    env["CARGO_NET_OFFLINE"] = "true"
    env["RUSTUP_TOOLCHAIN"] = "1.98.1"
    env["WINMAC_DXC_JOBS"] = "3"
    env["CARGO_BUILD_JOBS"] = "3"
    env["WINMAC_GPU"] = "metal"
    // repro-native auto-selects Fit for FSR only. Explicitly route Temporal
    // through the same signed bridge with its FSR adapter switched off.
    if s.fsrMode == nil && s.extra["WINMAC_ODYSSEY_WINDOW"] != nil {
        env["BRIDGE_DIR"] = stockBridge(s)
    }
    if !recent { env["WINMAC_PLUS_SESSION"] = session }
    env["WINMAC_HELPER_DXC"] = target.appendingPathComponent("dxc-d3dmetal").path
    env["DXC_LIB"] = wine.deletingLastPathComponent().path + "/../lib/external/D3DMetal.framework/Versions/A/Resources/libdxcompiler.dylib"
    for k in ["WINMAC_MODS", "WINMAC_MODS_DIR", "WINMAC_CONFIG", "WINMAC_SET", "WINMAC_CACHE_DIR",
              "WINMAC_WINE_ARM64", "WINMAC_METAL_ASPECT_16_9", "WINMAC_ODYSSEY_ENTER_FULL_SCREEN"] {
        env[k] = nil
    }
    env["WINMAC_PREWARM"] = recent ? "recent" : "auto"
    if recent { env["WINMAC_PREWARM_WINDOW"] = "0" }
    try require(env["WINMAC_TRAINER"] == "1" && env["WINMAC_SAVES_FOLDER"] == "0"
                && env["WINMAC_DATA_DIR"] == dataDir && env["WINMAC_CONTROLS_FILE"] == dataDir + "\\controls.ini",
                "Не подтверждены отдельные сохранения Plus. Запуск отменён.")
    p.environment = env
    p.standardInput = FileHandle.nullDevice
    return p
}

func bundleData(_ name: String) -> URL {
    if Bundle.main.bundleURL.pathExtension == "app", let resources = Bundle.main.resourceURL {
        return resources.appendingPathComponent(name)
    }
    return root.appendingPathComponent("WinMac Plus.app/Contents/Resources/" + name)
}
func gameBusy() throws -> Bool {
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/bin/ps")
    p.arguments = ["-ax", "-o", "comm="]
    p.standardOutput = pipe
    try p.run()
    let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    try require(p.terminationStatus == 0, "Не удалось проверить запущенные игры.")
    let names: Set<String> = ["winmac.exe", "game_scarlett_master.exe", "odyssey-f4", "odyssey-launch"]
    return String(decoding: bytes, as: UTF8.self).split(separator: "\n").contains { raw in
        let p = String(raw).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\", with: "/")
        return names.contains((p as NSString).lastPathComponent.lowercased())
    }
}
func plan(_ id: String, mode: DisplayMode = .fast, recent: Bool = false) throws -> Process {
    try checkIsolation()
    let profile = try LaunchProfile(path: root.appendingPathComponent("plus/graphics.json").path)
    let s = mode.apply(to: modSettings(profile.restore(nil)))
    try check(s, mode: mode)
    let p = try launch(s, recent: recent, session: id)
    let e = p.environment ?? [:]
    try require(e["WINEPREFIX"] == prefix.path && e["WINMAC_DATA_DIR"] == dataDir &&
                e["WINMAC_METAL_ASPECT_16_9"] == nil && e["WINMAC_ODYSSEY_ENTER_FULL_SCREEN"] == nil &&
                e["WINMAC_MODS"] == nil && e["WINMAC_MODS_DIR"] == nil &&
                (mode != .metalFX || (e["BRIDGE_DIR"] == "metal-odyssey-fit" && e["WINMAC_FSR4_ROOT"] == nil)) &&
                mode.matches(e) &&
                (recent || e["WINMAC_PLUS_SESSION"] == id),
                "Отменён запуск: неверный профиль Plus.")
    return p
}
func runID() -> String { UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }
func prepareRun(_ id: String, process: Process) throws -> (URL, URL) {
    let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: ".")
    let dir = plusRun.appendingPathComponent("run-" + id, isDirectory: true)
    let log = logs.appendingPathComponent("plus-\(stamp)-\(id.prefix(6)).log")
    try require(!(try gameBusy()), "Сначала закрой другой сеанс игры.")
    try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    try Data(id.utf8).write(to: dir.appendingPathComponent("owner"), options: .withoutOverwriting)
    let snapshot = backups.appendingPathComponent("\(stamp)-\(id.prefix(6))", isDirectory: true)
    try fm.copyItem(at: saves, to: snapshot)
    try require(fm.contentsEqual(atPath: saves.path, andPath: snapshot.path), "Не удалось проверить резервную копию. Запуск отменён.")
    try require(fm.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600]), "Не удалось создать журнал игры.")
    let file = try FileHandle(forWritingTo: log)
    process.standardOutput = file
    process.standardError = file
    return (dir, log)
}
