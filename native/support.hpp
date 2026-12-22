#pragma once
#include <vise.hpp>
namespace support {
vise_status_t start(vise::Host host) noexcept;
void tick() noexcept;
void stop() noexcept;
}
