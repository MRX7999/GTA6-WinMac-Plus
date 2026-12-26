import Foundation

// The render size, the console's output plane and the final Metal drawable
// are distinct. Full RG never gets a >1080 output. QHD uses Lite tier 2160.
enum DisplayMode: String, CaseIterable, Identifiable {
    case fast, balanced, metalFX, qhd, hd, classic
    var id: String { rawValue }
    var label: String {
        switch self {
        case .fast: "1440p · Быстрый"
        case .balanced: "1440p · Баланс"
        case .metalFX: "1440p · MetalFX + FG"
        case .qhd: "1440p · QHD Lite"
        case .hd: "1080p · FSR 4.1.1"
        case .classic: "720p · Исходный"
        }
    }
    var configName: String {
        self == .classic ? "Odyssey 720p · FSR 4.1.1 RG + FG" : "Odyssey " + label
    }
    var filename: String {
        switch self {
        case .fast: "05-Odyssey-Fast-1440p.json"
        case .balanced: "06-Odyssey-Balanced-1440p.json"
        case .metalFX: "09-Odyssey-MetalFX-1440p.json"
        case .qhd: "07-Odyssey-QHD-1440p.json"
        case .hd: "08-Odyssey-FSR411-1080p.json"
        case .classic: "01-FSR411-RG-720p.json"
        }
    }
    var detail: String {
        switch self {
        case .fast: "720p → 1440p · FSR 4.1.1 RG"
        case .balanced: "1080p → 1440p · FSR 4.1.1 RG"
        case .metalFX: "1080p → 1440p · Temporal, без FSR"
        case .qhd: "Вывод игры 1440p · Series X · FSR 4.1.2 Lite"
        case .hd: "Вывод игры 1080p · FSR 4.1.1 RG"
        case .classic: "Прежнее окно 720p · FSR 4.1.1 RG"
        }
    }
    var output: String {
        switch self {
        case .hd, .balanced, .metalFX: "1920x1080"
        case .fast, .classic: "1280x720"
        case .qhd: "2560x1440"
        }
    }
    var window: String? { self == .classic ? nil : self == .hd ? "1920x1080" : "2560x1440" }
    var model: String? { self == .metalFX ? nil : self == .qhd ? "lite" : "full-rg" }
    var quality: String? {
        switch self {
        case .fast, .classic: nil
        case .metalFX: "50%"
        default: "44%"
        }
    }
    var filter: String { self == .fast || self == .balanced || self == .metalFX ? "metalfx" : "linear" }
    func apply(to base: Settings) -> Settings {
        var s = base
        s.values["WINMAC_CONSOLE"] = self == .qhd ? "series-x" : nil
        s.values["WINMAC_OUTPUT"] = output
        s.values[renderQuality.id] = quality
        // An unset choice asks Launch.swift for FSR Lite, not Apple Temporal.
        s.values[upscaler.id] = self == .metalFX ? "temporal" : self == .qhd ? nil : "fsr4-full-rg"
        s.extra["WINMAC_FSR4"] = self == .metalFX ? "0" : nil
        s.extra["WINMAC_FSR4_MODE"] = nil
        s.extra["WINMAC_FSR4_ROOT"] = nil
        s.values["WINMAC_METAL_PRESENT_FILTER"] = filter
        s.values["WINMAC_METAL_ASPECT_16_9"] = nil
        s.values["WINMAC_METALFX_FG"] = "1"
        s.values["WINMAC_METALFX_FG_CLEAN"] = "1"
        s.extra["WINMAC_METAL_DRAWABLE"] = self == .classic ? "game" : nil
        s.extra["WINMAC_ODYSSEY_WINDOW"] = window
        s.extra["WINMAC_UPSCALER"] = self == .qhd ? "metalfx" : nil
        s.extra["WINMAC_METAL_ASPECT_16_9"] = nil
        s.extra["WINMAC_ODYSSEY_ENTER_FULL_SCREEN"] = nil
        return s
    }
    func matches(_ e: [String:String]) -> Bool {
        e["WINMAC_CONSOLE"] == (self == .qhd ? "series-x" : nil) &&
        e["WINMAC_OUTPUT"] == output && e["WINMAC_ODYSSEY_WINDOW"] == window &&
        e["WINMAC_UPSCALER_MODE"] == quality && e["WINMAC_FSR4_MODE"] == model &&
        e["WINMAC_FSR4"] == (self == .metalFX ? "0" : "412") &&
        e["WINMAC_UPSCALER"] == (self == .qhd ? "metalfx" : nil) &&
        e["WINMAC_METALFX_FG"] == "1" && e["WINMAC_METALFX_FG_CLEAN"] == "1" &&
        e["WINMAC_METAL_PRESENT_FILTER"] == filter && e["WINMAC_FIDELITYFX_METALFX"] == "temporal" &&
        e["WINMAC_METAL_DRAWABLE"] == (self == .classic ? "game" : nil) &&
        e["WINMAC_METAL_ASPECT_16_9"] == nil && e["WINMAC_ODYSSEY_ENTER_FULL_SCREEN"] == nil
    }
}
