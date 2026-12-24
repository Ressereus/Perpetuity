#pragma once
// Perpetuity door helper: unlocks the real GTA doors on a home owned in the
// current campaign and stops the game treating the owner as a trespasser there.
// Story Mode build 1.0.2.1 only. See doors.cpp for the verified layout.
#include "vise.hpp"

namespace inperpetuity::doors {
vise_status_t start(vise::Host host) noexcept;
void tick() noexcept;
void stop() noexcept;
}  // namespace inperpetuity::doors
