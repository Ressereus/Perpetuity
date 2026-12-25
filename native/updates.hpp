#pragma once
#include <vise.hpp>
#include <atomic>
#include <string>

namespace updates {
// Only the script thread touches the host. Tests supply a local release feed.
using Fetch = std::string (*)(const std::atomic_bool& cancelled);
std::string github(const std::atomic_bool& cancelled);
void start(vise::Host host, Fetch fetch=github) noexcept;
void tick() noexcept;
void stop() noexcept;
}
