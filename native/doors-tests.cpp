// Offline tests for the home-door helper. No game code or VISE host is used.
#include "doors_core.hpp"

#pragma warning(disable : 4702)  // MSVC /O2 reports the final printf as unreachable in this test TU
#include <array>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

using namespace inperpetuity::doors;
namespace {
int cases = 0;
void check(bool ok, const char* name) {
    if (!ok) {
        std::fprintf(stderr, "FAIL %s\n", name);
        std::exit(1);
    }
    ++cases;
}
constexpr int kTrailer5 = 29;  // Ambrosia, next to Trailer 6
constexpr int kTrailer6 = 30;
constexpr int kHouse1 = 1;

Vec3 originOf(int id) {
    const data::Home& h = data::homes[size_t(id - 1)];
    return {h.ox, h.oy, h.oz};
}
Vec3 floorPoint(int id, float x, float y, float up = 0.5f) {
    const data::Home& h = data::homes[size_t(id - 1)];
    return world(h, x, y, h.lz + up, 1);
}

void parserTests() {
    std::array<bool, kHomeCount> out{};
    check(parseState(R"({"v":1,"ids":"1,15,128"})", out) && out[0] && out[14] && out[127] &&
              !out[1],
          "valid state");
    check(parseState(" \n{ \"ids\" : \"\" , \"v\" : 1 } \t", out) && !out[0] && !out[127],
          "reversed empty state");
    for (const char* s :
         {"", "null", "{}", "[]", R"({"v":1})", R"({"ids":"1"})", R"({"v":2,"ids":"1"})",
          R"({"v":"1","ids":"1"})", R"({"v":1,"ids":1})", R"({"v":1,"ids":"1",})",
          R"({"v":1,"ids":"1,1"})", R"({"v":1,"ids":"0"})", R"({"v":1,"ids":"129"})",
          R"({"v":1,"ids":"-1"})", R"({"v":1,"ids":"1,"})", R"({"v":1,"ids":",1"})",
          R"({"v":1,"ids":"1 2"})", R"({"v":1,"ids":"01"})", R"({"v":1,"ids":"1","x":0})",
          R"({"v":1,"v":1,"ids":"1"})", R"({"v":1,"ids":"1"}[])"})
        check(!parseState(s, out), "malformed state rejected");
    out.fill(true);
    check(!parseState(R"({"v":1,"ids":"1,0"})", out) && out[0], "invalid state leaves output alone");
    std::string all;
    for (int i = 1; i <= kHomeCount; ++i) {
        if (i > 1) all += ',';
        all += std::to_string(i);
    }
    check(parseState(R"({"v":1,"ids":")" + all + R"("})", out) &&
              std::all_of(out.begin(), out.end(), [](bool v) { return v; }),
          "all 128 homes accepted");
}

void geometryTests() {
    check(kHomeCount == 128 && data::kRoomCount == 583, "generated catalogue size");
    const data::Home& t5 = data::homes[kTrailer5 - 1];
    const data::Home& t6 = data::homes[kTrailer6 - 1];
    check(std::fabs(t5.ox - (-3104.325f)) < 0.001f && t5.count == 3, "Trailer 5, Ambrosia row");
    check(std::fabs(t6.ox - (-3104.049f)) < 0.001f && std::fabs(t6.oy - 3902.932f) < 0.001f,
          "Trailer 6, Ambrosia row");
    // Every room's centre is on the footprint in the home's own turn.
    for (int i = 0; i < kHomeCount; ++i) {
        const data::Home& h = data::homes[i];
        check(h.count > 0 && h.count <= 12 && int(h.first) + int(h.count) <= data::kRoomCount,
              "room range valid");
        const data::Room& r = data::rooms[h.first];
        const Vec3 p = world(h, r.x, r.y, h.lz + 0.5f, 1);
        check(onFootprint(h, 1, p, 0.0f), "room centre on footprint");
        check(insideHome(h, 1, p), "room centre inside home");
    }
    // Trailer 5's porch is on its footprint with 2 m margin, but its
    // neighbour's own footprint is 18 m away and must not match.
    check(onFootprint(t5, 1, floorPoint(kTrailer5, 0.12f, -3.0f), 2.0f), "own porch within margin");
    check(!onFootprint(t5, 1, floorPoint(kTrailer5, 0.12f, -3.0f), 0.0f),
          "porch outside strict walls");
    const Vec3 neighbour = floorPoint(kTrailer6, 0.12f, -3.0f);
    check(!onFootprint(t5, 1, neighbour, 2.0f), "neighbour trailer door rejected");
    check(onFootprint(t6, 1, neighbour, 2.0f), "neighbour's own door accepted for it");
    check(!onFootprint(t5, 1, {t5.ox, t5.oy, t5.oz + t5.lz - 2.5f}, 2.0f),
          "below floor rejected");
    check(!onFootprint(t5, 1, {t5.ox, t5.oy, t5.oz + t5.lz + 15.5f}, 2.0f),
          "above home rejected");
    // A rotated home: +turn and -turn are distinct plans; the resolved sign
    // must be used consistently by world() and onFootprint().
    const data::Home& h1 = data::homes[kHouse1 - 1];
    const data::Room& far = data::rooms[h1.first + 5];
    const Vec3 plus = world(h1, far.x, far.y, h1.lz + 0.5f, 1);
    const Vec3 minus = world(h1, far.x, far.y, h1.lz + 0.5f, -1);
    check(onFootprint(h1, 1, plus, 0.0f) && onFootprint(h1, -1, minus, 0.0f),
          "both turn directions self-consistent");
    check(dist2(plus, minus) > 1.0, "turn sign changes the plan");
}

void keeperTests() {
    Keeper k;
    check(!k.active() && !k.hasAnyOwned() && k.ownedCount() == 0, "initially idle");
    check(k.setState(R"({"v":1,"ids":"29,30"})", 100000), "accept owned homes");
    check(k.active() && k.hasAnyOwned() && k.ownedCount() == 2 && k.owned(kTrailer5) &&
              k.owned(kTrailer6) && !k.owned(kHouse1),
          "owned set applied");
    check(!k.setState(R"({"v":1,"ids":"29,129"})", 101000) && k.ownedCount() == 2,
          "bad heartbeat leaves state alone");
    check(!k.expire(111999), "lease still valid");
    check(k.expire(112001) && !k.active() && !k.hasAnyOwned(), "lease expires after 12 s");
    check(k.setState(R"({"v":1,"ids":"29"})", 200000) && k.owned(kTrailer5) &&
              !k.owned(kTrailer6),
          "new state after expiry");
    check(k.setState(R"({"v":1,"ids":""})", 201000) && k.hasAnyOwned() == false,
          "empty list means no active home");
    Keeper place;
    check(place.setState(R"({"v":1,"ids":"29"})", 1000), "own Trailer 5");
    const Vec3 ownPorch = floorPoint(kTrailer5, 0.12f, -3.0f);
    const Vec3 neighbourPorch = floorPoint(kTrailer6, 0.12f, -3.0f);
    check(place.here(ownPorch) && place.doorIsYours(ownPorch), "own porch counts as home");
    check(!place.here(neighbourPorch) && !place.doorIsYours(neighbourPorch),
          "neighbour's porch is not your home");
    check(place.onOwnedLot(ownPorch, 8.0f) && !place.onOwnedLot(neighbourPorch, 8.0f),
          "proactive calming only covers your own lot, not the neighbour's");
    check(place.onOwnedLot(floorPoint(kTrailer5, 0.12f, -8.0f), 8.0f),
          "yard inside the generous lot margin is covered");
    check(place.nearOwned(neighbourPorch, 120.0f) && !place.nearOwned(neighbourPorch, 10.0f),
          "neighbour is nearby for arrival tracking but not at home");
}

void reconcileTests() {
    Keeper k;
    check(k.setState(R"({"v":1,"ids":"29"})", 1000), "own Trailer 5 only");
    const Vec3 home = originOf(kTrailer5);
    const Vec3 porch = floorPoint(kTrailer5, 0.12f, -3.0f);
    const Vec3 neighbour = floorPoint(kTrailer6, 0.12f, -3.0f);
    const uint64_t ownDoor = 0x1111, neighbourDoor = 0x2222, fixedDoor = 0x3333, openDoor = 0x4444;
    Door a{ownDoor, 0x01001FC3u, porch, true};
    Door b{neighbourDoor, 0x01001FC3u, neighbour, true};
    Door c{fixedDoor, 0x01000001u, floorPoint(kTrailer5, 0.12f, 1.0f), true};
    Door d{openDoor, 0x01036000u, floorPoint(kTrailer5, 0.12f, -1.0f), true};
    std::vector<Door> doors{a, b, c, d};
    std::vector<std::pair<uint64_t, bool>> calls;
    auto ok = [&](uint64_t id, bool locked) {
        calls.push_back({id, locked});
        return true;
    };
    const Vec3 me{porch.x, porch.y, porch.z};
    k.reconcile(1000, me, doors, ok);
    check(calls.size() == 1 && calls[0].first == ownDoor && !calls[0].second,
          "only the owned home's locked door is unlocked");
    check(k.changedCount() == 1, "changed door remembered");
    // Next check sees the unlocked flag: no duplicate native request.
    calls.clear();
    a.flags &= ~1u;
    doors[0] = a;
    k.reconcile(1750, me, doors, ok);
    check(calls.empty() && k.changedCount() == 1, "already unlocked is left alone");
    // Walk 70 m away: restore the original locked state and forget it.
    const Vec3 far{home.x + 70.0f, home.y, home.z};
    calls.clear();
    k.reconcile(2500, far, {}, ok);
    check(calls.size() == 1 && calls[0].first == ownDoor && calls[0].second,
          "leaving 60 m restores the lock");
    check(k.changedCount() == 0, "restored door forgotten");
    // A failed restore stays queued and is retried.
    k.reconcile(3000, me, doors, ok);  // a is already unlocked, nothing to do
    Keeper retry;
    retry.setState(R"({"v":1,"ids":"29"})", 1000);
    Door locked{ownDoor, 0x01001FC3u, porch, true};
    int attempts = 0;
    auto flaky = [&](uint64_t, bool) {
        ++attempts;
        return attempts >= 4;  // two failed unlocks, one failed restore, then success
    };
    retry.reconcile(1000, me, {locked}, flaky);
    check(attempts == 1 && retry.changedCount() == 1, "failed unlock queued");
    retry.reconcile(1750, me, {locked}, flaky);
    check(attempts == 2 && retry.changedCount() == 1, "unlock retried");
    const Vec3 away{home.x + 70.0f, home.y, home.z};
    retry.reconcile(2500, away, {}, flaky);
    check(attempts == 3 && retry.changedCount() == 1, "failed restore kept");
    retry.reconcile(3250, away, {}, flaky);
    check(attempts == 4 && retry.changedCount() == 0, "restore retried and forgotten");
    // Sold: even standing at the door, the changed door is put back.
    Keeper sold;
    sold.setState(R"({"v":1,"ids":"29"})", 1000);
    std::vector<std::pair<uint64_t, bool>> soldCalls;
    auto okSold = [&](uint64_t id, bool locked) {
        soldCalls.push_back({id, locked});
        return true;
    };
    Door s{ownDoor, 0x01001FC3u, porch, true};
    sold.reconcile(1000, me, {s}, okSold);
    s.flags &= ~1u;
    sold.setState(R"({"v":1,"ids":""})", 1500);
    soldCalls.clear();
    sold.reconcile(2000, me, {s}, okSold);
    check(soldCalls.size() == 1 && soldCalls[0].first == ownDoor && soldCalls[0].second,
          "selling relocks at the door");
    check(sold.changedCount() == 0, "sold home door restored");
    // Rented homes are filtered out by the Luau payload, so an empty list
    // while standing at the door is enough to restore it.
    // stop()/restoreAll() path.
    Keeper stopping;
    stopping.setState(R"({"v":1,"ids":"29"})", 1000);
    Door t{ownDoor, 0x01001FC3u, porch, true};
    stopping.reconcile(1000, me, {t}, okSold);
    stopping.restoreAll(okSold);
    check(stopping.changedCount() == 0, "restoreAll empties queue");
}

void trespassTests() {
    Trespass t;
    uint64_t now = 1'000'000;
    check(!t.update(now, true, true, 0, false), "no wanted level");
    check(!t.update(now + 100, true, true, 3, false), "throttled within 500 ms");
    check(t.update(now + 500, true, true, 3, false), "trespassing stars at owned home cleared");
    // Stars already present on arrival are kept.
    Trespass brought;
    check(!brought.update(now, false, false, 2, false), "arrive with stars");
    check(!brought.update(now + 500, true, true, 2, false), "brought stars kept");
    check(!brought.update(now + 1000, true, true, 2, false), "brought stars still kept");
    // After the wanted level has been gone for a minute, a new one that starts
    // at the owned home can be cleared again.
    check(!brought.update(now + 1500, true, true, 0, false), "stars cleared by player");
    check(!brought.update(now + 62000, true, true, 0, false), "minute elapsed");
    check(brought.update(now + 62500, true, true, 1, false), "fresh trespass stars cleared at once");
    // A crime in the previous minute is not trespassing.
    Trespass crime;
    check(!crime.update(now, true, true, 0, true), "shooting sampled");
    check(!crime.update(now + 500, true, true, 3, false), "stars after shooting kept");
    check(!crime.update(now + 1000, true, true, 3, false), "stars after shooting kept again");
    // An old crime does not block a later trespass clear.
    Trespass old;
    check(!old.update(now, true, true, 0, true), "old shooting sampled");
    check(!old.update(now + 61000, true, true, 0, false), "minute passed");
    check(old.update(now + 61500, true, true, 2, false), "old crime does not block clear");
}

void calmPolicyTests() {
    // A healthy, human, non-player NPC actively fighting the player, with no
    // mission flag and not hurt by the player, is called off.
    check(shouldCalm(true, false, true, false, 150, false, false, false), "hostile guard calmed");
    check(!shouldCalm(false, false, true, false, 150, false, false, false), "not fighting: untouched");
    check(!shouldCalm(true, true, true, false, 150, false, false, false), "player never calmed");
    check(!shouldCalm(true, false, false, false, 150, false, false, false), "animal untouched");
    check(!shouldCalm(true, false, true, true, 150, false, false, false), "dead ped untouched");
    check(!shouldCalm(true, false, true, false, 150, false, true, false), "mission ped untouched");
    check(!shouldCalm(true, false, true, false, 150, false, false, true), "provoked ped untouched");
    check(!shouldCalm(true, false, true, false, 20, false, false, false), "downed ped untouched");
    check(!shouldCalm(true, false, true, false, 80, true, false, false), "ragdolled ped untouched");
    check(shouldCalm(true, false, true, false, 120, true, false, false), "standing wounded ped calmed");
    // The crime timestamp used to decide whether calming is allowed.
    Trespass t;
    check(!t.crimeRecently(1000000), "no crime yet");
    check(!t.update(1000000, true, true, 0, true), "shooting recorded");
    check(t.crimeRecently(1000000) && t.crimeRecently(1059999), "crime blocks calming for a minute");
    check(!t.crimeRecently(1060000), "minute after crime elapsed");
}
}  // namespace

int main() {
    parserTests();
    geometryTests();
    keeperTests();
    reconcileTests();
    trespassTests();
    calmPolicyTests();
    std::printf("PASS %d home-door tests\n", cases);
    return 0;
}
