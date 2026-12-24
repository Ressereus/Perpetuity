#pragma once
// Pure door/home ownership logic shared by the native plugin and its offline
// tests. No Windows or VISE dependency here. The memory layout constants and
// native invocation live in doors.cpp.
#include "homedata.hpp"

#include <algorithm>
#include <array>
#include <charconv>
#include <cmath>
#include <cstdint>
#include <functional>
#include <map>
#include <string_view>
#include <system_error>
#include <vector>

namespace inperpetuity::doors {
inline constexpr int kHomeCount = data::kHomeCount;
inline constexpr uint64_t kLeaseMs = 12000;
inline constexpr uint64_t kIntervalMs = 750;

struct Vec3 {
    float x = 0.0f, y = 0.0f, z = 0.0f;
};

struct Door {
    uint64_t id = 0;
    uint32_t flags = 0;
    Vec3 at{};
    bool placed = false;  // object is streamed in and its position was read
};

struct Changed {
    uint32_t flags = 0;  // original flags before this plugin changed the lock bit
    Vec3 at{};
};

inline double dist2(const Vec3& a, const Vec3& b) noexcept {
    const double dx = double(a.x) - double(b.x);
    const double dy = double(a.y) - double(b.y);
    const double dz = double(a.z) - double(b.z);
    return dx * dx + dy * dy + dz * dz;
}

// A door a script may unlock: a map door with a lock flag, not one of the
// doors that never open (0x01000001).
inline bool lockable(uint32_t flags) noexcept {
    return (flags & 0x01000000u) != 0u && flags != 0x01000001u;
}

inline Vec3 world(const data::Home& h, float x, float y, float z, int sign) noexcept {
    const float a = h.turn * float(sign);
    const float c = std::cos(a), s = std::sin(a);
    return {h.ox + x * c - y * s, h.oy + x * s + y * c, h.oz + z};
}

// On the house's plan, with a margin, from just under the floor to well above
// it. Mirrors Vice Living's homes::onFootprint so a trailer's doors are not
// confused with a neighbour's.
inline bool onFootprint(const data::Home& h, int sign, const Vec3& p, float margin) noexcept {
    const float a = -h.turn * float(sign), c = std::cos(a), sn = std::sin(a);
    const float dx = p.x - h.ox, dy = p.y - h.oy;
    const float x = dx * c - dy * sn, y = dx * sn + dy * c;
    const float floorZ = h.oz + h.lz;
    if (p.z < floorZ - 2.0f || p.z > floorZ + 15.0f) return false;
    for (int k = 0; k < int(h.count); ++k) {
        const data::Room& r = data::rooms[int(h.first) + k];
        if (std::fabs(x - r.x) <= r.w / 2.0f + margin &&
            std::fabs(y - r.y) <= r.d / 2.0f + margin)
            return true;
    }
    return false;
}

inline bool insideHome(const data::Home& h, int sign, const Vec3& p) noexcept {
    const float a = -h.turn * float(sign), c = std::cos(a), sn = std::sin(a);
    const float dx = p.x - h.ox, dy = p.y - h.oy;
    const float x = dx * c - dy * sn, y = dx * sn + dy * c;
    const float floorZ = h.oz + h.lz;
    if (p.z < floorZ - 1.5f || p.z > floorZ + 9.0f) return false;
    for (int k = 0; k < int(h.count); ++k) {
        const data::Room& r = data::rooms[int(h.first) + k];
        if (std::fabs(x - r.x) <= r.w / 2.0f + 0.3f &&
            std::fabs(y - r.y) <= r.d / 2.0f + 0.3f)
            return true;
    }
    return false;
}

// Whether an NPC chasing the player at an owned home should be called off.
// Mirrors Vice Living's calmGuards filter: only a living, human, non-player
// ped actively in combat with the player, not part of a mission, not already
// hurt by the player, and not down/ragdolled. Anyone the player provoked is
// left alone.
inline bool shouldCalm(bool inCombatWithPlayer, bool isPlayer, bool human, bool dead,
                       int health, bool ragdoll, bool missionEntity,
                       bool damagedByPlayer) noexcept {
    if (!inCombatWithPlayer || isPlayer || !human || dead || missionEntity || damagedByPlayer)
        return false;
    if (health <= 20) return false;
    if (health <= 100 && ragdoll) return false;
    return true;
}

namespace detail {
inline void trim(std::string_view& s) noexcept {
    while (!s.empty() && (s.front() == ' ' || s.front() == '\n' || s.front() == '\r' ||
                          s.front() == '\t'))
        s.remove_prefix(1);
    while (!s.empty() && (s.back() == ' ' || s.back() == '\n' || s.back() == '\r' ||
                          s.back() == '\t'))
        s.remove_suffix(1);
}
}  // namespace detail

// Accept exactly the event payload the Luau side emits, in either field order:
//   {"v":1,"ids":"1,15,128"}    (empty ids means no active owned home)
// Only the two known fields, integer version 1, and unique home ids 1..128.
inline bool parseState(std::string_view s, std::array<bool, kHomeCount>& out) noexcept {
    using detail::trim;
    trim(s);
    if (s.empty() || s.front() != '{') return false;
    s.remove_prefix(1);
    std::array<bool, kHomeCount> next{};
    bool haveVersion = false, haveIds = false;
    trim(s);
    if (s.empty() || s.front() == '}') return false;
    for (;;) {
        trim(s);
        if (s.empty() || s.front() != '"') return false;
        s.remove_prefix(1);
        const size_t endKey = s.find('"');
        if (endKey == std::string_view::npos || endKey == 0 || endKey > 8) return false;
        const std::string_view key = s.substr(0, endKey);
        s.remove_prefix(endKey + 1);
        trim(s);
        if (s.empty() || s.front() != ':') return false;
        s.remove_prefix(1);
        trim(s);
        if (key == "v") {
            if (haveVersion || s.empty()) return false;
            size_t n = 0;
            while (n < s.size() && s[n] != ',' && s[n] != '}' && s[n] != ' ' && s[n] != '\t' &&
                   s[n] != '\r' && s[n] != '\n')
                ++n;
            int v = 0;
            const auto [ptr, ec] = std::from_chars(s.data(), s.data() + n, v);
            if (ec != std::errc{} || ptr != s.data() + n || v != 1) return false;
            s.remove_prefix(n);
            haveVersion = true;
        } else if (key == "ids") {
            if (haveIds || s.empty() || s.front() != '"') return false;
            s.remove_prefix(1);
            const size_t end = s.find('"');
            if (end == std::string_view::npos) return false;
            const std::string_view ids = s.substr(0, end);
            s.remove_prefix(end + 1);
            if (ids.size() > 600) return false;
            if (!ids.empty()) {
                size_t pos = 0;
                int count = 0;
                for (;;) {
                    const size_t comma = ids.find(',', pos);
                    const std::string_view token =
                        ids.substr(pos, comma == std::string_view::npos ? std::string_view::npos
                                                                       : comma - pos);
                    if (token.empty() || token.size() > 3) return false;
                    if (token.size() > 1 && token.front() == '0') return false;
                    int id = 0;
                    const auto [ptr, ec] =
                        std::from_chars(token.data(), token.data() + token.size(), id);
                    if (ec != std::errc{} || ptr != token.data() + token.size() || id < 1 ||
                        id > kHomeCount || next[size_t(id - 1)])
                        return false;
                    next[size_t(id - 1)] = true;
                    if (++count > kHomeCount) return false;
                    if (comma == std::string_view::npos) break;
                    pos = comma + 1;
                    if (pos == ids.size()) return false;  // trailing comma
                }
            }
            haveIds = true;
        } else {
            return false;
        }
        trim(s);
        if (s.empty()) return false;
        if (s.front() == '}') {
            s.remove_prefix(1);
            break;
        }
        if (s.front() != ',') return false;
        s.remove_prefix(1);
    }
    trim(s);
    if (!s.empty() || !haveVersion || !haveIds) return false;
    out = next;
    return true;
}

// Owns the active home list, remembers which doors this plugin changed, and
// restores their original lock state when the home is sold, the campaign is
// reset, the script stops sending its heartbeat, or the player walks away.
class Keeper {
public:
    bool setState(std::string_view json, uint64_t now) noexcept {
        std::array<bool, kHomeCount> next{};
        if (!parseState(json, next)) return false;
        const bool changed = !active_ || next != owned_;
        owned_ = next;
        active_ = true;
        last_ = now;
        if (changed) nextCheck_ = 0;  // act at once on a real ownership change
        return true;
    }
    bool expire(uint64_t now) noexcept {
        if (active_ && now >= last_ && now - last_ > kLeaseMs) {
            active_ = false;
            owned_.fill(false);
            return true;
        }
        return false;
    }
    bool active() const noexcept { return active_; }
    bool hasAnyOwned() const noexcept {
        return active_ && std::any_of(owned_.begin(), owned_.end(), [](bool v) { return v; });
    }
    bool owned(int id) const noexcept {
        return active_ && id >= 1 && id <= kHomeCount && owned_[size_t(id - 1)];
    }
    int ownedCount() const noexcept {
        if (!active_) return 0;
        return int(std::count(owned_.begin(), owned_.end(), true));
    }
    void setSign(int id, int sign) noexcept {
        if (id >= 1 && id <= kHomeCount && (sign == 1 || sign == -1))
            sign_[size_t(id - 1)] = int8_t(sign);
    }
    bool signKnown(int index) const noexcept {
        return index >= 0 && index < kHomeCount && sign_[size_t(index)] != 0;
    }
    int signOf(int index) const noexcept {
        return sign_[size_t(index)] != 0 ? int(sign_[size_t(index)]) : 1;
    }
    bool due(uint64_t now) const noexcept { return nextCheck_ == 0 || now >= nextCheck_; }
    void noteChecked(uint64_t now) noexcept { nextCheck_ = now + kIntervalMs; }

    bool nearOwned(const Vec3& p, float radius) const noexcept {
        if (!active_) return false;
        const double r2 = double(radius) * double(radius);
        for (int i = 0; i < kHomeCount; ++i) {
            if (!owned_[size_t(i)]) continue;
            const data::Home& h = data::homes[i];
            const Vec3 origin{h.ox, h.oy, h.oz};
            if (dist2(p, origin) < r2) return true;
        }
        return false;
    }
    // The player's place for the trespass rule: inside an owned home or on its
    // footprint with a 5 m margin (the porch and yard), within 40 m of the
    // origin. Unlike a plain 25 m radius this does not include the neighbour's
    // trailer in the dense parks, where homes are about 18 m apart.
    bool here(const Vec3& p) const noexcept {
        if (!active_) return false;
        for (int i = 0; i < kHomeCount; ++i) {
            if (!owned_[size_t(i)]) continue;
            const data::Home& h = data::homes[i];
            const Vec3 origin{h.ox, h.oy, h.oz};
            const double d2 = dist2(p, origin);
            if (d2 >= 40.0 * 40.0) continue;
            if (d2 < 10.0 * 10.0 || insideHome(h, signOf(i), p) ||
                onFootprint(h, signOf(i), p, 5.0f))
                return true;
        }
        return false;
    }
    bool around(const Vec3& p) const noexcept { return here(p) || nearOwned(p, 120.0f); }

    // A point on an owned home's lot, with a generous yard margin. Used to
    // recognise the residents/guards standing next to the house before they
    // decide to expel or report the owner.
    bool onOwnedLot(const Vec3& p, float margin) const noexcept {
        if (!active_) return false;
        for (int i = 0; i < kHomeCount; ++i) {
            if (!owned_[size_t(i)]) continue;
            const data::Home& h = data::homes[i];
            const Vec3 origin{h.ox, h.oy, h.oz};
            if (dist2(p, origin) >= 60.0 * 60.0) continue;
            if (onFootprint(h, signOf(i), p, margin)) return true;
        }
        return false;
    }

    // A door on the lot of an owned home: within 80 m of its origin and on its
    // footprint with 2 m of margin.
    bool doorIsYours(const Vec3& p) const noexcept {
        if (!active_) return false;
        for (int i = 0; i < kHomeCount; ++i) {
            if (!owned_[size_t(i)]) continue;
            const data::Home& h = data::homes[i];
            const Vec3 origin{h.ox, h.oy, h.oz};
            if (dist2(p, origin) >= 80.0 * 80.0) continue;
            if (onFootprint(h, signOf(i), p, 2.0f)) return true;
        }
        return false;
    }

    // Unlock every lockable door on an owned home's footprint near the player;
    // put back doors we changed once their home is gone or the player is 60 m
    // away. `request(id, locked)` performs the native call and reports whether
    // it was dispatched; failed restores stay queued for the next check.
    void reconcile(uint64_t now, const Vec3& me, const std::vector<Door>& doors,
                   const std::function<bool(uint64_t, bool)>& request) {
        (void)now;
        std::map<uint64_t, bool> seen;
        const bool mineNear = nearOwned(me, 80.0f);
        if (mineNear) {
            for (const Door& d : doors) {
                if (!d.placed || d.id == 0) continue;
                if (dist2(d.at, me) >= 45.0 * 45.0) continue;
                if (!lockable(d.flags) && changed_.find(d.id) == changed_.end()) continue;
                if (!doorIsYours(d.at)) continue;
                seen.emplace(d.id, true);
                const bool wantLocked = false;  // homes are never locked by Perpetuity
                if (((d.flags & 1u) != 0u) == wantLocked) continue;
                if (changed_.find(d.id) == changed_.end())
                    changed_.emplace(d.id, Changed{d.flags, d.at});
                request(d.id, wantLocked);
            }
        }
        for (auto it = changed_.begin(); it != changed_.end();) {
            if (seen.find(it->first) != seen.end()) {
                ++it;
                continue;
            }
            if (dist2(me, it->second.at) < 60.0 * 60.0 && doorIsYours(it->second.at)) {
                ++it;
                continue;
            }
            const bool originalLocked = (it->second.flags & 1u) != 0u;
            if (request(it->first, originalLocked))
                it = changed_.erase(it);
            else
                ++it;
        }
    }

    void restoreAll(const std::function<bool(uint64_t, bool)>& request) {
        for (auto it = changed_.begin(); it != changed_.end();) {
            if (request(it->first, (it->second.flags & 1u) != 0u))
                it = changed_.erase(it);
            else
                ++it;
        }
    }
    size_t changedCount() const noexcept { return changed_.size(); }
    void reset() noexcept {
        owned_.fill(false);
        sign_.fill(0);
        changed_.clear();
        active_ = false;
        last_ = nextCheck_ = 0;
    }

private:
    std::array<bool, kHomeCount> owned_{};
    std::array<int8_t, kHomeCount> sign_{};
    std::map<uint64_t, Changed> changed_;
    uint64_t last_ = 0, nextCheck_ = 0;
    bool active_ = false;
};

// Mirrors Vice Living's homeWanted: a wanted level that starts while the
// player is at an owned home is trespassing, not a crime, and is cleared. A
// level already present on arrival stays, and so does one earned by shooting
// or carjacking in the previous minute. (The calm pass additionally spares any
// individual NPC the player has already damaged.)
class Trespass {
public:
    bool update(uint64_t now, bool here, bool around, int wanted, bool crime) noexcept {
        if (crime) crimeAt_ = now;
        if (next_ != 0 && now < next_) return false;
        next_ = now + 500;
        if (around && !wasAround_) arrived_ = wanted;
        wasAround_ = around;
        if (wanted > 0) wantedAt_ = now;
        if (wanted == 0 && arrived_ > 0 && now >= wantedAt_ && now - wantedAt_ > 60000)
            arrived_ = 0;
        if (around && wanted > 0 && arrived_ == 0 && now >= crimeAt_ && now - crimeAt_ < 60000 &&
            !here)
            arrived_ = wanted;
        if (!here || wanted == 0 || arrived_ > 0) return false;
        if (now >= crimeAt_ && now - crimeAt_ < 60000) {
            arrived_ = wanted;
            return false;
        }
        return true;
    }
    void reset() noexcept {
        next_ = wantedAt_ = crimeAt_ = 0;
        wasAround_ = false;
        arrived_ = 0;
    }
    bool crimeRecently(uint64_t now) const noexcept {
        return now >= crimeAt_ && now - crimeAt_ < 60000;
    }

private:
    uint64_t next_ = 0, wantedAt_ = 0, crimeAt_ = 0;
    bool wasAround_ = false;
    int arrived_ = 0;
};
}  // namespace inperpetuity::doors
