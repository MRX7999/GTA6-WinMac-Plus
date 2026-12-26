// Plus only, story mode, Scarlett 1.0.2.1. Included in Story.cpp, never in
// the standalone trainer. All calls stay on WinMac's elected script thread.
// Sources and MIT notices: Transport-NOTICES.md. No changes to inventory,
// story milestones, ownership, garages or saves; no automatic nearby sweep.
#pragma once
#include <limits>

namespace plus::transport {
using rt::Guid;
using rt::Vec3;
using features::exists;
using features::vehicle_of;
static_assert(std::size(features::kVehicles) == 329);
constexpr std::uint64_t key_a = 0xE0EF4FFB6A7C23C7ULL;
constexpr std::uint64_t key_b = 0xEF7185CF3B34C7C6ULL;
// GET_PED_IN_VEHICLE_SEAT, not GET_LAST_PED_IN_VEHICLE_SEAT. The latter
// reports an empty seat as occupied just after the driver gets out.
constexpr std::uint64_t ped_in_seat = 0x8F49AC9944BF22DDULL;
constexpr std::uint64_t door_status = 0xB0DB962C379802EBULL;
constexpr std::uint64_t is_running = 0xD33613CFE552CF8AULL;
bool supported() {
    return rt::has_native(key_a) && rt::has_native(key_b) && rt::has_native(ped_in_seat) &&
           rt::has_native(door_status) && rt::has_native(native::SET_VEHICLE_DOORS_LOCKED);
}
struct Car {
    Guid id{};
    std::uintptr_t entity{};
};
struct Job {
    Guid ped{};
    const features::VehicleModel* model{}; // only for a spawn
    bool seat{}, no_key{};
    Car car{};
    ULONGLONG since{};
    unsigned retry{};
    bool sent{};
    features::Pool pool{};
    Guid pending{};
    ULONGLONG next_report{};
} job;

template<class T> bool read(std::uintptr_t at, T& v) {
    return at && at <= std::numeric_limits<std::uintptr_t>::max() - sizeof(T) &&
           rt::read_memory(at, &v, sizeof(v));
}
template<class... A> bool command(std::uint64_t hash, A... args) {
    rt::Call c{};
    c.args = c.argv;
    c.ret = c.retv;
    (rt::push(c, args), ...);
    return rt::invoke_raw(hash, c);
}
// On Scarlett an allocated entry has all low 17 bits set. Other values
// link the free list: never turn those entries into script handles.
bool allocated(const features::Pool& p, std::uint32_t s) { return (s & p.mask) == p.mask; }
bool same_pool(const features::Pool& p) {
    features::Pool q{};
    return features::read_pool(q) && p.storage == q.storage && p.slots == q.slots && p.capacity == q.capacity;
}
bool snapshot(std::vector<std::uint32_t>& states) {
    auto& p = job.pool;
    if (!job.model || !features::read_pool(p)) return false;
    states.resize(p.capacity);
    return rt::read_memory(p.slots, states.data(), states.size() * sizeof(states[0])) && same_pool(p);
}
Guid driver(Guid car) { return rt::call<Guid>(ped_in_seat, car, std::int32_t{-1}); }
bool stable(const features::Pool& p, std::size_t i, std::uint32_t stamp) {
    std::uint32_t check{};
    return read(p.slots + i * sizeof(check), check) && stamp == check;
}
bool model_of(std::uintptr_t entity, std::uint64_t& model) {
    std::uint8_t type{};
    std::uintptr_t archetype{};
    return read(entity + 0x30, type) && type == 2 && read(entity + 0x20, archetype) && archetype &&
           read(archetype + 0x60, model) && model;
}
// Look up a current or parked vehicle once, never on idle ticks. A stale
// "current" command cannot turn into "nearby" if the player has got out.
Car find_car(Guid ped, bool nearby) {
    const Guid current = vehicle_of(ped);
    if (exists(current) == nearby) return {};
    const Vec3 origin = rt::call<Vec3>(native::GET_ENTITY_COORDS, ped, true);
    if (nearby && !features::finite(origin)) return {};
    features::Pool pool{};
    if (!features::read_pool(pool)) return {};
    std::vector<std::uint32_t> slots(pool.capacity);
    if (!rt::read_memory(pool.slots, slots.data(), slots.size() * sizeof(slots[0]))) return {};
    Car candidate{};
    float best = 5.0f;
    float nearest = -1.0f;
    for (std::size_t i = 0; i < slots.size(); ++i) {
        if (!allocated(pool, slots[i])) continue;
        const auto entity = pool.storage + i * pool.stride;
        std::uint64_t model{};
        if (entity < pool.storage || !model_of(entity, model)) continue;
        features::GuidArgs g{entity, {}};
        if (!rt::guarded(&features::entity_to_guid_call, &g) || !g.out.ok() ||
            (!nearby && !(current == g.out)) || !exists(g.out)) continue;
        if (!stable(pool, i, slots[i])) continue;
        if (!nearby) {
            if (!same_pool(pool) || !(vehicle_of(ped) == g.out)) return {};
            rt::log("Transport: current vehicle verified, slot=%zu tag=%08x", i, slots[i]);
            return {g.out, entity};
        }
        const auto p = rt::call<Vec3>(native::GET_ENTITY_COORDS, g.out, true);
        if (!features::finite(p)) continue;
        const float d = std::hypot(p.x-origin.x, p.y-origin.y, p.z-origin.z);
        if (nearest < 0 || d < nearest) nearest = d;
        if (d <= best && !exists(driver(g.out))) {
            candidate = {g.out, entity};
            best = d;
        }
    }
    if (nearby && !candidate.id.ok()) rt::log("Transport: no free vehicle within 5 m; closest=%.2f", nearest);
    if (!candidate.id.ok() || !same_pool(pool) || exists(vehicle_of(ped)) ||
        !exists(candidate.id) || exists(driver(candidate.id))) return {};
    rt::log("Transport: nearby unoccupied car at %.2f m", best);
    return candidate;
}
// Confirmation only. The game's publicized build-specific powertrain
// component is read, never patched. Missing data is not treated as success.
std::optional<unsigned> key_flags(Car car) {
    const auto base = rt::game_base();
    features::GuidArgs check{car.entity, {}};
    if (!base || !car.entity || !exists(car.id) ||
        !rt::guarded(&features::entity_to_guid_call, &check) || !(check.out == car.id)) return {};
    constexpr unsigned type = 18;
    std::uint32_t handle{}, columns{}, flags{};
    std::uintptr_t indices{}, pages{}, page{}, stride{};
    if (!read(car.entity + 0x9c, handle) || (handle & 0x3e0000) != 0x40000 ||
        !read(base + 0x0ABBDFE4, columns) || columns <= type || columns > 256 ||
        !read(base + 0x0ABBDFF0, indices) || !indices ||
        !read(base + 0x0ABBE000, pages) || !pages) return {};
    const auto row = (handle & 0x1ffff) * columns + type;
    std::uint16_t index{};
    if (!read(indices + row * sizeof(index), index) || index == 0xffff ||
        !read(pages + type*16, page) || !page || !read(pages + type*16 + 8, stride) ||
        stride < 0x14 || stride > 0x100000) return {};
    const auto offset = index*stride + 0x10;
    if (page + offset < page || !read(page + offset, flags)) return {};
    return flags & 0x3000;
}
void access() {
    const auto car = job.car.id;
    if (!exists(car)) return;
    const bool door = command(native::SET_VEHICLE_DOORS_LOCKED, car, std::int32_t{1});
    job.sent = false;
    if (job.no_key && door) {
        const bool a = command(key_a, car, false);
        const bool b = command(key_b, car, false);
        job.sent = a && b;
    }
}
void matched(Guid car, std::uintptr_t entity) {
    if (!job.ped.ok() || !(features::player() == job.ped) || !exists(car)) return;
    job.car = {car, entity};
    job.since = GetTickCount64();
    if (job.no_key) {
        const auto before = key_flags(job.car);
        rt::log("Transport: key state before=%d doors=%d", before ? int(*before) : -1,
                rt::call<std::int32_t>(door_status, car));
    }
    if (job.seat || job.no_key) access();
    if (job.seat) command(native::SET_PED_INTO_VEHICLE, job.ped, car, std::int32_t{-1});
}
void stop_search(const char* error = nullptr) {
    if (features::enter.active) rt::call(native::RELEASE_MODEL, features::enter.model);
    features::enter = {};
    if (error) rt::set_status(error);
}
void seek_spawn() {
    auto& e = features::enter;
    const auto now = GetTickCount64();
    if (now - e.started > 8500) return stop_search("Car: unconfirmed");
    if (now < e.next) return;
    e.next = now + 100;
    const auto& p = job.pool;
    if (!same_pool(p) || e.before.size() != p.capacity) return stop_search("Car: unconfirmed");
    std::vector<std::uint32_t> states(p.capacity);
    if (!rt::read_memory(p.slots, states.data(), states.size() * sizeof(states[0]))) return;
    unsigned taken = 0, freed = 0, cars = 0, models = 0, ready = 0;
    float distance = -1.0f;
    Car match{};
    std::size_t slot{};
    for (std::size_t i = 0; i < states.size(); ++i) {
        if (states[i] == e.before[i]) continue;
        if (!allocated(p, states[i])) { ++freed; continue; }
        ++taken;
        const auto entity = p.storage + i * p.stride;
        std::uint64_t model{};
        if (entity < p.storage || !model_of(entity, model)) continue;
        ++cars;
        if (model != e.model) continue;
        ++models;
        features::GuidArgs g{entity, {}};
        if (!rt::guarded(&features::entity_to_guid_call, &g) || !exists(g.out)) continue;
        const auto pos = rt::call<Vec3>(native::GET_ENTITY_COORDS, g.out, true);
        if (!features::finite(pos) || !stable(p, i, states[i])) continue;
        ++ready;
        const float d = std::hypot(pos.x-e.where.x, pos.y-e.where.y, pos.z-e.where.z);
        if (distance < 0 || d < distance) distance = d;
        if (d > 7.0f || std::abs(pos.z - e.where.z) > 5.0f) continue;
        if (match.id.ok()) return stop_search("Car: ambiguous");
        match = {g.out, entity};
        slot = i;
    }
    if (now >= job.next_report || match.id.ok()) {
        rt::log("Transport: +%llu ms changed allocated=%u other=%u cars=%u model=%u ready=%u distance=%.2f",
                now-e.started, taken, freed, cars, models, ready, distance);
        job.next_report = now + 1500;
    }
    // Require the same unique, empty vehicle on two different polls.
    if (!match.id.ok() || !(match.id == job.pending)) { job.pending = match.id; return; }
    if (!same_pool(p) || !stable(p, slot, states[slot]) || !exists(match.id)) return stop_search("Car: unconfirmed");
    if (exists(driver(match.id))) return stop_search("Car: occupied");
    rt::log("Transport: matched slot=%zu state=%08x -> %08x", slot, e.before[slot], states[slot]);
    matched(match.id, match.entity);
    stop_search();
}
void spawn(int index, bool seat, bool no_key) {
    const auto* model = &features::kVehicles[index];
    // Let the existing spawner observe the new slot, even for "spawn only".
    // Its host callback separates matching from the optional seat request.
    features::auto_enter = true;
    features::spawn_vehicle(*model);
    rt::post([=] {
        if (!features::spawn.active) return;
        const auto ped = features::player();
        if (!exists(ped)) return features::end_spawn("Your character isn't loaded.");
        job = {ped, model, seat, no_key};
    });
}
void keys(bool nearby) {
    rt::post([nearby] {
        const Guid ped = features::player();
        if (!exists(ped)) return rt::set_status("Your character isn't loaded.");
        const auto car = find_car(ped, nearby);
        if (!car.id.ok()) return rt::set_status(nearby ? "Car: no nearby" : "Car: not seated");
        job = {ped, nullptr, false, true};
        matched(car.id, car.entity);
    });
}
void check_owner(bool present) {
    if (!job.ped.ok() || (present && job.ped == features::player() && exists(job.ped))) return;
    if (features::spawn.active) features::end_spawn("Car: stopped");
    stop_search();
    job = {};
    rt::set_status("Car: stopped");
}
void observe() {
    if (!job.ped.ok() || features::spawn.active || features::enter.active) return;
    if (!job.car.id.ok()) {
        // Preserve invalid model, no room and timeout errors from VI Trainer.
        if (rt::status().starts_with("Spawned a ")) rt::set_status("Car: unconfirmed");
        job = {};
        return;
    }
    const auto age = GetTickCount64() - job.since;
    if (!exists(job.car.id)) {
        job = {};
        return rt::set_status("Car: gone");
    }
    // The title can set the key requirement a little after creation. Limit
    // follow-ups to the *same* game handle, never search for another target.
    if (job.no_key && job.model && age < 4800 && job.retry < 2 &&
        age >= (job.retry == 0 ? 1000u : 4000u)) {
        access();
        job.retry = age >= 4000 ? 2 : 1;
    }
    if (age < (job.no_key && job.model ? 4300u : job.seat ? 1600u : job.no_key ? 700u : 0u)) return;
    std::string result = "CAR|";
    if (job.model) result += job.model->name;
    if (job.seat) {
        const bool inside = vehicle_of(job.ped) == job.car.id;
        const bool at_wheel = inside && driver(job.car.id) == job.ped;
        rt::log("Transport: in requested vehicle=%d, driver=%d", int(inside), int(at_wheel));
        result += at_wheel ? "|driver" : "|miss";
    } else result += "|-";
    if (job.no_key) {
        const auto flags = key_flags(job.car);
        const auto doors = rt::call<std::int32_t>(door_status, job.car.id);
        const int running = rt::has_native(is_running) ? int(rt::call<bool>(is_running, job.car.id)) : -1;
        rt::log("Transport: key state after=%d doors=%d engine=%d calls=%d",
                flags ? int(*flags) : -1, doors, running, int(job.sent));
        // No claim that a locked engine was changed if the car arrived open.
        // Starting the engine is the player's choice; only check eligibility.
        if (!job.sent) result += "|failed";
        else if (!flags || doors < 1 || doors > 20) result += "|sent";
        else result += (*flags == 0 && doors == 1) ? "|ready" : "|locked";
    } else result += "|-";
    job = {};
    rt::set_status(result);
}
} // namespace plus::transport
