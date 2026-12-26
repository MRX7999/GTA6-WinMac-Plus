// WinMac Plus, local single-player interface to IkBrian's VI Trainer.
// Built against the pinned MIT sources next to this file (see their LICENSE
// and THIRD_PARTY_NOTICES). No D3D, process attachment, second update hook,
// DLL loader, arbitrary console, network or background controller.
#define WM_PLUS_HOST 1
#include <vector>
#include "VI-Trainer/src/runtime.cpp"
namespace plus::transport {
bool snapshot(std::vector<std::uint32_t>&);
void seek_spawn();
}
#include "VI-Trainer/src/features.cpp"
#include <iterator>
#include "Transport.hpp"

namespace plus {
struct State {
    std::int64_t cash;
    std::int32_t ready, health, max_health, wanted, flags, busy;
    char text[256];
};
static_assert(sizeof(State) == 288);
static bool bound = false;
static bool have_player = false;
static bool present_now = false;
static auto catalog_size() {
    std::size_t n = 0;
    features::weapon_list(n);
    return n;
}
bool accepts(int op, const int* p) {
    auto between = [](int v, int lo, int hi) { return v >= lo && v <= hi; };
    switch (op) {
        case 1: return between(p[0], 10000, 10000000);
        case 2: return between(p[0], 0, 1) && std::all_of(p + 1, p + 5, [](int x) { return x >= 0 && x <= 100; });
        case 3: return between(p[0], 0, 100);
        case 4: return between(p[0], 0, int(catalog_size())-1) && between(p[1], 1, 9999);
        case 5: return between(p[0], 1, 9999);
        case 6: return between(p[0], 0, int(catalog_size())-1);
        case 8: case 9: case 12: return p[0] == 0 || p[0] == 1;
        case 15: return between(p[0], 0, int(std::size(features::kVehicles))-1) &&
                        between(p[1], 0, 1) && between(p[2], 0, 1) && !p[3] && !p[4];
        case 16: return between(p[0], 0, 1) && !p[1] && !p[2] && !p[3] && !p[4];
        case 7: case 10: case 11: case 13: case 14: return true;
        default: return false;
    }
}
// Host calls only on the elected F4 game script thread.
void issue(int op, const int* p) {
    std::size_t count = 0;
    const auto* weapons = features::weapon_list(count);
    switch (op) {
        case 1: features::give_cash(p[0]); break;
        case 2: features::set_stats(p[0], p+1); break;
        case 3: features::set_relationship(p[0]); break;
        case 4: features::give_weapon(weapons[p[0]], p[1]); break;
        case 5: features::give_all_weapons(p[0]); break;
        case 6: features::equip_weapon(weapons[p[0]]); break;
        case 7: features::refill_ammo(); break;
        case 8: features::infinite_ammo = bool(p[0]); rt::set_status(p[0] ? "Ammo on" : "Ammo off"); break;
        case 9: features::no_reload = bool(p[0]); rt::set_status(p[0] ? "Clip on" : "Clip off"); break;
        case 10: features::heal(); break;
        case 11: features::refill_armour(); break;
        case 12: features::infinite_stamina = bool(p[0]); rt::set_status(p[0] ? "Stamina on" : "Stamina off"); break;
        case 13: features::clear_wanted(); break;
        case 14: features::clean_character(); break;
        case 15: transport::spawn(p[0], p[1] != 0, p[2] != 0); break;
        case 16: transport::keys(p[0] != 0); break;
    }
}
int ongoing() {
    if (features::cash.active) return 1;
    if (!features::weapon_queue.empty()) return 2;
    if (features::relation.points >= 0) return 3;
    if (features::spawn.active || features::enter.active) return 4;
    if (transport::job.ped.ok()) return 5;
    return 0;
}
void update() {
    std::vector<std::function<void()>> actions;
    {
        std::lock_guard lock(rt::g_queue_mutex);
        actions.swap(rt::g_queue);
    }
    for (auto& f : actions) f();
    transport::check_owner(present_now);
    features::tick();
    transport::observe();
}
} // namespace plus

// This is a normal link-time dependency of the Plus runner, not a global
// mods folder. No other program is ever opened or modified by this module.
extern "C" __declspec(dllexport)
int story_open(std::uintptr_t base, std::size_t size) noexcept {
    try {
        if (plus::bound || size != rt::kBuildImageSize || !rt::image_matches(base)) return -1;
        rt::Image image{};
        if (!rt::read_sections(base, image) || image.text_end > base + size ||
            image.pdata + image.pdata_count * sizeof(RUNTIME_FUNCTION) > base + size) return -2;
        const auto n = rt::collect_handlers(image);
        if (n < 5000 || plus::catalog_size() != 106) return -3;
        for (const auto id : native::kAll) {
            if (!rt::has_native(id)) {
                rt::log("WinMac Plus: missing VI Trainer action %llx", (unsigned long long)id);
                return -4;
            }
        }
        if (!plus::transport::supported()) return -8;
        rt::g_image = image;
        rt::set_status("Ready");
        plus::bound = true;
        return static_cast<int>(n);
    } catch (...) { return -5; }
}

// Zero op is a read-only poll. At most one allow-listed action per frame.
// No game request at boot, during loading or through stale player handles.
extern "C" __declspec(dllexport)
int story_frame(int present, int op, const int* args, plus::State* out) noexcept {
    try {
        if (!plus::bound || !out || !args) return -9;
        int rc = 0;
        if (op != 0) {
            if (!present || !plus::have_player) rc = 1;
            else if (!plus::accepts(op, args)) rc = 2;
            else if (plus::ongoing()) rc = 3;
            else plus::issue(op, args);
        }
        if (present || plus::have_player) {
            plus::present_now = present != 0;
            if (!rt::guarded_tick(&plus::update)) {
                plus::bound = false;
                return -6;
            }
        }
        const auto s = features::snapshot();
        plus::have_player = present && s.in_game;
        out->ready = plus::have_player;
        out->cash = plus::have_player ? s.cash : -1;
        out->health = s.health;
        out->max_health = s.max_health;
        out->wanted = s.wanted;
        out->flags = (features::infinite_ammo ? 1 : 0) | (features::no_reload ? 2 : 0)
                   | (features::infinite_stamina ? 4 : 0) | (plus::have_player && s.in_vehicle ? 8 : 0);
        out->busy = plus::ongoing();
        std::snprintf(out->text, sizeof(out->text), "%s", rt::status().c_str());
        return rc;
    } catch (...) {
        plus::bound = false;
        return -7;
    }
}
