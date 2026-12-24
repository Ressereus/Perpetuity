// Real doors for owned homes, using the same verified build 1.0.2.1 research
// as Vice Living v1.20 (pictoe/vice-living) and VISE's world-doors notes:
//   * the door registry is a Swiss table at image+0x7C22880;
//   * a record has its id at +0x10, object handle at +0x2C, flags at +0x34;
//   * flags bit 0 is the lock. _REQUEST_DOOR_FLAGS(id, true, 1, 0, 0) clears
//     it; _REQUEST_DOOR_FLAGS(id, true, 1, 1, 0) restores it.
// Door ids are only taken from this registry (bulk _GET_DOOR_FROM_HASH calls
// faulted the game's scripts). Only lockable doors on an owned home's
// footprint are touched, and their original lock state is put back when the
// home is sold, the campaign changes, or the player walks away.
#include "doors.hpp"
#include "doors_core.hpp"
#include "game.hpp"

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>

namespace inperpetuity::doors {
namespace {
constexpr uintptr_t kDoorTableRva = 0x7C22880;  // u32 groups, u32 doors, ptr at +8
constexpr uintptr_t kObjPoolRva = 0xABBE2E8;

constexpr uint64_t kRequestDoorFlags = 0x395269F19E3F424Eull;   // (u64 id, bool, i32 mask, i32 value, i32)
constexpr uint64_t kGetInteriorAtCoords = 0xA3B96F8F322C9361ull;  // v3 -> i32
constexpr uint64_t kPlayerPedId = 0x6471F11FF69D8A77ull;          // -> ped handle
constexpr uint64_t kDoesEntityExist = 0xD1F0E9882BD42914ull;      // handle -> bool
constexpr uint64_t kIsEntityDead = 0x18AFB44582A4E077ull;         // handle -> bool
constexpr uint64_t kGetEntityCoords = 0x6C660BB25792A0F9ull;      // handle, bool -> v3
constexpr uint64_t kIsPedShooting = 0x32F80E5ECB9E97D7ull;        // handle -> bool
constexpr uint64_t kIsPedJacking = 0xE2049E25B51B006Eull;         // handle -> bool
constexpr uint64_t kIsPedInMeleeCombat = 0xE152AEA6B1DF64D3ull;   // handle -> bool
constexpr uint64_t kGetPlayerWantedLevel = 0xF6740262543ACD06ull; // handle -> i32
constexpr uint64_t kClearPlayerWantedLevel = 0x6D738559B1B46693ull;  // player index or ped handle
constexpr uint64_t kGetPlayerIndex = 0x26A8372BB81C7A4Full;       // -> i32

constexpr std::string_view kStateEvent = "inperpetuity.doors.state";

template <class T>
bool read(uintptr_t p, T& out) noexcept {
    if (p < 0x10000) return false;
    SIZE_T got = 0;
    return ReadProcessMemory(GetCurrentProcess(), reinterpret_cast<LPCVOID>(p), &out, sizeof(T),
                             &got) != FALSE &&
           got == sizeof(T);
}
bool readBytes(uintptr_t p, void* out, size_t size) noexcept {
    if (p < 0x10000 || size == 0) return false;
    SIZE_T got = 0;
    return ReadProcessMemory(GetCurrentProcess(), reinterpret_cast<LPCVOID>(p), out, size, &got) !=
               FALSE &&
           got == size;
}

// The object a pool handle names, or 0 (the pool's own validity test), as in
// Vice Living doors.cpp. Coordinates come from [object+0x38]+0x90.
uintptr_t objectOf(uintptr_t base, uint32_t h) noexcept {
    uintptr_t pool = 0, items = 0, flagsPtr = 0;
    uint32_t size = 0, cap = 0, mask = 0;
    if (!read(base + kObjPoolRva, pool) || pool < 0x10000 || !read(pool, items) ||
        !read(pool + 8, size) || !read(pool + 12, cap) || !read(pool + 40, flagsPtr) ||
        !read(pool + 48, mask))
        return 0;
    const uint32_t idx = h & 0x1FFFFu;
    uint32_t f = 0;
    if (cap == 0 || cap > 65536 || size < 0x40 || size > 0x2000 || idx >= cap ||
        !read(flagsPtr + uint64_t(idx) * 4u, f))
        return 0;
    if ((f & 0x7FE0000u) != (h & 0xFFFE0000u) || (~f & mask) != 0) return 0;
    return items + uintptr_t(uint64_t(idx) * size);
}

struct DoorRecord {
    Door door{};
    uint32_t handle = 0x1FFFFu;
};

// Walk every door record. Only records whose object is streamed in get a
// position; the caller filters by distance. A failed read aborts the walk and
// returns false so no door native is called on a half-read registry.
bool enumerate(uintptr_t base, std::vector<Door>& out) noexcept {
    out.clear();
    uint32_t groups = 0, count = 0;
    uint64_t g = 0;
    if (!read(base + kDoorTableRva, groups) || !read(base + kDoorTableRva + 4, count) ||
        !read(base + kDoorTableRva + 8, g))
        return false;
    if (groups == 0 || groups > 4096 || (groups & (groups - 1)) != 0 || g < 0x10000 ||
        count > 200000)
        return false;
    out.reserve(std::min<uint32_t>(count, 4096));
    for (uint32_t i = 0; i < groups; ++i) {
        alignas(8) uint8_t grp[0x110]{};
        if (!readBytes(g + uint64_t(i) * 0x110u, grp, sizeof(grp))) {
            out.clear();
            return false;
        }
        for (int s = 0; s < 16; ++s) {
            if ((grp[s] & 0x80u) != 0) continue;
            uint64_t id = 0, rec = 0;
            std::memcpy(&id, grp + 16 + s * 16, sizeof(id));
            std::memcpy(&rec, grp + 24 + s * 16, sizeof(rec));
            if (rec < 0x10000 || id == 0) continue;
            uint64_t idAt = 0;
            if (!read(rec + 0x10, idAt) || idAt != id) continue;
            Door d{};
            d.id = id;
            uint32_t handle = 0x1FFFFu, flags = 0;
            read(rec + 0x2C, handle);
            read(rec + 0x34, flags);
            d.flags = flags;
            if (handle != 0x1FFFFu) {
                const uintptr_t obj = objectOf(base, handle);
                uint64_t m = 0;
                float v[3]{};
                if (obj != 0 && read(obj + 0x38, m) && m >= 0x10000 && read(m + 0x90, v) &&
                    std::isfinite(v[0]) && std::isfinite(v[1]) && std::isfinite(v[2]) &&
                    std::fabs(v[0]) < 20000.0f && std::fabs(v[1]) < 20000.0f &&
                    std::fabs(v[2]) < 20000.0f) {
                    d.at = {v[0], v[1], v[2]};
                    d.placed = true;
                }
            }
            out.push_back(d);
        }
    }
    return true;
}

struct Service {
    vise::Host host{};
    Keeper keeper{};
    Trespass trespass{};
    vise_handle_t subscription{};
    uintptr_t base = 0;
    bool matched = false;
    bool disabled = false;
    uint64_t lastClearLog = 0, lastWarn = 0;
    int loggedOwned = -1;
    bool loggedExpired = false;
};
Service service{};

bool match() noexcept {
    if (service.matched) return true;
    if (service.disabled || !service.host || !service.host.has_natives()) return false;
    vise_target_image_info_v1 image{};
    image.size = sizeof(image);
    if (service.host.target_image(&image) != VISE_OK) return false;
    if (!game::identity(image)) return false;
    if (!game::signatures(uintptr_t(image.base_address))) {
        service.disabled = true;
        service.host.log(VISE_LOG_ERROR,
                         "InPerpetuityDoors: unsupported game code, door helper disabled");
        return false;
    }
    service.base = uintptr_t(image.base_address);
    service.matched = true;
    return true;
}

bool requestDoor(uint64_t id, bool locked) noexcept {
    if (!service.host || !service.matched || id == 0) return false;
    vise::NativeCall call;
    call.push_u64(id);
    call.push_bool(true);
    call.push_i32(1);
    call.push_i32(locked ? 1 : 0);
    call.push_i32(0);
    return service.host.invoke_native(kRequestDoorFlags, call) == VISE_OK;
}

void VISE_CALL onEvent(void*, vise_str_view_t name, vise_str_view_t data) noexcept {
    if (vise::view(name) != kStateEvent) return;
    const uint64_t now = GetTickCount64();
    const bool wasActive = service.keeper.active();
    const int before = service.keeper.ownedCount();
    if (!service.keeper.setState(vise::view(data), now)) {
        if (now >= service.lastWarn && now - service.lastWarn > 10000) {
            service.lastWarn = now;
            service.host.log(VISE_LOG_WARN, "InPerpetuityDoors: invalid home state ignored");
        }
        return;
    }
    const int count = service.keeper.ownedCount();
    if (!wasActive || count != before || count != service.loggedOwned) {
        service.loggedOwned = count;
        service.loggedExpired = false;
        char line[128]{};
        std::snprintf(line, sizeof(line), "InPerpetuityDoors: %d owned vacant home%s active",
                      count, count == 1 ? "" : "s");
        service.host.log(VISE_LOG_INFO, line);
    }
}

bool getPlayer(vise::NativeHandle& ped, Vec3& pos) noexcept {
    vise::NativeCall call;
    if (service.host.invoke_native(kPlayerPedId, call) != VISE_OK) return false;
    ped = call.return_handle();
    if (!ped.valid()) return false;
    call.reset();
    call.push_handle(ped);
    if (service.host.invoke_native(kDoesEntityExist, call) != VISE_OK || !call.return_bool())
        return false;
    call.reset();
    call.push_handle(ped);
    if (service.host.invoke_native(kIsEntityDead, call) != VISE_OK || call.return_bool())
        return false;
    call.reset();
    call.push_handle(ped);
    call.push_bool(false);
    if (service.host.invoke_native(kGetEntityCoords, call) != VISE_OK) return false;
    const auto v = call.return_vec3();
    if (!std::isfinite(v.x) || !std::isfinite(v.y) || !std::isfinite(v.z)) return false;
    pos = {v.x, v.y, v.z};
    return true;
}

// Vice Living resolves the layout's turn direction once by asking whether the
// living room's local point lands in an interior. Try +turn then -turn; keep
// the default +1 while neither answer is available (not streamed in yet).
void resolveSigns(const Vec3& me) noexcept {
    for (int i = 0; i < kHomeCount; ++i) {
        if (!service.keeper.owned(i + 1) || service.keeper.signKnown(i)) continue;
        const data::Home& h = data::homes[i];
        const Vec3 origin{h.ox, h.oy, h.oz};
        if (dist2(me, origin) >= 80.0 * 80.0) continue;
        int found = 0;
        for (int t : {1, -1}) {
            const Vec3 p = world(h, h.lx, h.ly, h.lz + 0.05f, t);
            vise::NativeCall call;
            call.push_vec3({p.x, p.y, p.z + 1.0f});
            if (service.host.invoke_native(kGetInteriorAtCoords, call) == VISE_OK &&
                call.return_i32() != 0) {
                found = t;
                break;
            }
        }
        if (found != 0) service.keeper.setSign(i + 1, found);
    }
}

bool handleBool(uint64_t hash, const vise::NativeHandle& ped) noexcept {
    vise::NativeCall call;
    call.push_handle(ped);
    return service.host.invoke_native(hash, call) == VISE_OK && call.return_bool();
}

bool handleInt(uint64_t hash, const vise::NativeHandle& ped, int& out) noexcept {
    vise::NativeCall call;
    call.push_handle(ped);
    if (service.host.invoke_native(hash, call) != VISE_OK) return false;
    out = call.return_i32();
    return true;
}

void tickTrespass(const vise::NativeHandle& ped, const Vec3& me, uint64_t now) noexcept {
    if (!service.keeper.hasAnyOwned()) {
        service.trespass.reset();
        return;
    }
    const bool here = service.keeper.here(me);
    const bool around = service.keeper.around(me);
    const bool crime = handleBool(kIsPedShooting, ped) || handleBool(kIsPedJacking, ped) ||
                       handleBool(kIsPedInMeleeCombat, ped);
    int wanted = 0;
    if (!handleInt(kGetPlayerWantedLevel, ped, wanted)) return;
    if (!service.trespass.update(now, here, around, wanted, crime)) return;
    // Clear by player index and by ped handle, as Vice Living does.
    vise::NativeCall call;
    if (service.host.invoke_native(kGetPlayerIndex, call) == VISE_OK) {
        const uint64_t index = uint64_t(uint32_t(call.return_i32()));
        call.reset();
        call.push_u64(index);
        service.host.invoke_native(kClearPlayerWantedLevel, call);
    }
    call.reset();
    call.push_handle(ped);
    const bool cleared = service.host.invoke_native(kClearPlayerWantedLevel, call) == VISE_OK;
    if (cleared && (service.lastClearLog == 0 || now - service.lastClearLog > 2000)) {
        service.lastClearLog = now;
        char line[144]{};
        std::snprintf(line, sizeof(line),
                      "InPerpetuityDoors: cleared trespassing wanted level %d at an owned home",
                      wanted);
        service.host.log(VISE_LOG_INFO, line);
    }
}
}  // namespace

vise_status_t start(vise::Host host) noexcept {
    if (service.host) return VISE_ERR_ALREADY_REGISTERED;
    if (!host || !host.has_natives() || !host.has_events()) return VISE_ERR_NOT_SUPPORTED;
    service.host = host;
    const auto rc = host.subscribe_event(kStateEvent, onEvent, nullptr, &service.subscription);
    if (rc != VISE_OK) {
        service = Service{};
        return rc;
    }
    return VISE_OK;
}

void tick() noexcept {
    if (!service.host) return;
    const uint64_t now = GetTickCount64();
    if (service.keeper.expire(now) && !service.loggedExpired) {
        service.loggedExpired = true;
        service.loggedOwned = 0;
        service.host.log(VISE_LOG_INFO,
                         "InPerpetuityDoors: home state expired, restoring changed doors");
    }
    if (!service.keeper.hasAnyOwned() && service.keeper.changedCount() == 0) {
        service.trespass.reset();
        return;
    }
    if (!match()) return;
    vise::NativeHandle ped{};
    Vec3 me{};
    if (!getPlayer(ped, me)) return;
    if (service.keeper.due(now)) {
        if (service.keeper.hasAnyOwned()) resolveSigns(me);
        std::vector<Door> doors;
        if (service.keeper.nearOwned(me, 80.0f)) {
            if (!enumerate(service.base, doors)) doors.clear();
        }
        service.keeper.noteChecked(now);
        service.keeper.reconcile(now, me, doors, requestDoor);
    }
    tickTrespass(ped, me, now);
}

void stop() noexcept {
    if (!service.host) return;
    if (service.matched && service.keeper.changedCount() > 0)
        service.keeper.restoreAll(requestDoor);
    if (vise_handle_valid(service.subscription))
        service.host.unsubscribe_event(service.subscription);
    service = Service{};
}
}  // namespace inperpetuity::doors
