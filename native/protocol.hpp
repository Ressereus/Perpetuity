#pragma once
// Single outstanding request. The Luau journal, not the plugin, is durable.
#include "vise.hpp"
#include <algorithm>
#include <charconv>
#include <cstdint>
#include <cstdio>
#include <string_view>

namespace inperpetuity {
constexpr int64_t ceiling = 2'000'000;
constexpr std::string_view requestName = "inperpetuity.bank.request";
constexpr std::string_view resultName = "inperpetuity.bank.result";
struct Request { int id = 0; int amount = 0; };
enum class Status { pending, paid, full, rejected, uncertain, unavailable };
inline const char* label(Status s) noexcept {
    switch (s) {
        case Status::paid: return "paid";
        case Status::full: return "full";
        case Status::rejected: return "rejected";
        case Status::uncertain: return "uncertain";
        case Status::unavailable: return "unavailable";
        default: return "pending";
    }
}

struct Result {
    int id = 0;
    Status status = Status::pending;
    int64_t before = -1, after = -1, amount = 0;
    template<size_t N>
    std::string_view json(char (&out)[N]) const noexcept {
        const int n = std::snprintf(out, N,
            R"({"id":%d,"status":"%s","before":%lld,"after":%lld,"amount":%lld})",
            id, label(status), static_cast<long long>(before),
            static_cast<long long>(after), static_cast<long long>(amount));
        return n > 0 && size_t(n) < N ? std::string_view(out, size_t(n)) : std::string_view{};
    }
};

// Accept exactly the two positive integer fields VISE serializes, in either order.
inline bool parse(std::string_view s, Request& r) noexcept {
    if (s.empty() || s.size() > 120) return false;
    auto trim = [&]() {
        while (!s.empty() && (s.front()==' ' || s.front()=='\n' || s.front()=='\r' || s.front()=='\t'))
            s.remove_prefix(1);
    };
    auto eat = [&](std::string_view prefix) {
        trim();
        if (!s.starts_with(prefix)) return false;
        s.remove_prefix(prefix.size());
        return true;
    };
    Request next;
    if (!eat("{")) return false;
    for (int j=0; j<2; ++j) {
        if (j && !eat(",")) return false;
        int* dst = eat("\"id\"") ? &next.id : eat("\"amount\"") ? &next.amount : nullptr;
        if (!dst || *dst || !eat(":")) return false;
        trim();
        if (s.empty() || s.front()<'1' || s.front()>'9') return false;
        const auto [end, ec] = std::from_chars(s.data(), s.data()+s.size(), *dst);
        if (ec!=std::errc{}) return false;
        s.remove_prefix(size_t(end-s.data()));
    }
    if (!eat("}")) return false;
    trim();
    if (!s.empty()) return false;
    r = next;
    return true;
}

struct Actor {
    vise::NativeHandle ped{};
    uint64_t model = 0, inventory = 0, query = 0, storage = 0;
    uint32_t itemId = 0;
    bool operator==(const Actor&) const = default;
};
struct Sample { Actor actor{}; int64_t balance = -1; };

enum class Submit { submitted, refused, fault };
enum class Action { ignored, accepted, busy };
struct Session {
    int highWater = 0;
    bool frozen = false;
    Request request{};
    Sample original{};
    int64_t offered = 0;
    uint64_t requestedAt = 0, submittedAt = 0, nextCheck = 0;
    int polls = 0;
    Result result{};
    bool busy() const noexcept { return request.id != 0; }

    template<class Backend>
    Action start(Backend& bank, Request r, uint64_t now) noexcept {
        if (r.id<=highWater || r.amount<=0) return Action::ignored;
        highWater = r.id;
        if (busy()) return Action::busy;
        request = r;
        result = Result{r.id};
        offered = 0;
        requestedAt = now;
        polls = 0;
        original = {};
        if (frozen || !bank.read(original) || original.balance < 0) {
            result.status = Status::unavailable;
        } else {
            result.before = original.balance;
            if (original.balance >= ceiling) {
                result.status = Status::full;
                result.after = original.balance;
            }
        }
        return Action::accepted;
    }

    template<class Backend>
    Result advance(Backend& bank, uint64_t now) noexcept {
        if (!busy()) return {};
        if (result.status != Status::pending) return finish(result.status);
        if (!offered) {
            // Revalidate immediately before submission. Never post a stale request
            // after the game stalls or after the player switches character.
            Sample check{};
            if (now-requestedAt>1500 || !bank.read(check) || check.actor!=original.actor
                || check.balance!=original.balance) return finish(Status::unavailable);
            offered = std::min<int64_t>(request.amount, ceiling-original.balance);
            if (offered<=0) return finish(Status::full);
            submittedAt = now;
            nextCheck = now+100;
            switch (bank.post(original.actor,offered)) {
                case Submit::submitted: return {};
                case Submit::refused: return finish(Status::rejected);
                case Submit::fault: return finish(Status::uncertain);
            }
            return finish(Status::uncertain);
        }
        if (now<nextCheck) return {};
        nextCheck = now+100;
        Sample check{};
        if (now-submittedAt>3000 || !bank.read(check) || check.actor!=original.actor)
            return finish(Status::uncertain);
        result.after = check.balance;
        if (check.balance==original.balance+offered) {
            result.amount = offered;
            return finish(Status::paid);
        }
        if (check.balance!=original.balance || ++polls>=15) return finish(Status::uncertain);
        return {};
    }
private:
    Result finish(Status s) noexcept {
        if (s==Status::uncertain) frozen = true;
        result.status = s;
        request = {};
        original = {};
        return result;
    }
};
} // namespace inperpetuity
