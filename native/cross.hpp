#pragma once
#include <Windows.h>
#include <mmsystem.h>
#include <cstdio>
#include <optional>
#include <string_view>
#pragma comment(lib, "winmm.lib")
#pragma comment(lib, "user32.lib")

namespace inperpetuity {
enum class PadMode { off, menu, drive, query };

// Standard DualSense on WinMM. Report only the controls requested by the script.
// Do not apply the mapping to virtual pads or other controller layouts.
struct CrossReader {
    UINT slot = JOYSTICKID1;
    bool connected = false;
    ULONGLONG nextScan = 0;

    static constexpr bool matches(WORD vendor, WORD product, UINT buttons) noexcept {
        return vendor == 0x054C && product == 0x0CE6 && buttons >= 12;
    }
    static constexpr bool cross(DWORD buttons) noexcept {
        return (buttons & JOY_BUTTON2) != 0;
    }

    // Watch requests are flat objects of boolean flags, in any order.
    static constexpr PadMode watchMode(std::string_view text) noexcept {
        const auto take=[&](std::string_view token) {
            constexpr std::string_view spaces=" \t\r\n";
            while (!text.empty() && spaces.find(text.front())!=std::string_view::npos)
                text.remove_prefix(1);
            if (!text.starts_with(token)) return false;
            text.remove_prefix(token.size());
            return true;
        };
        if (!take("{")) return PadMode::off;
        constexpr unsigned active=1u, drive=2u, query=4u;
        unsigned seen=0, enabled=0;
        do {
            const unsigned key=take(R"("active")") ? active : take(R"("drive")") ? drive :
                               take(R"("query")") ? query : 0u;
            if (!key || (seen & key) || !take(":")) return PadMode::off;
            seen|=key;
            if (take("true")) enabled|=key;
            else if (!take("false")) return PadMode::off;
        } while (take(","));
        if (!take("}") || text.find_first_not_of(" \t\r\n")!=std::string_view::npos)
            return PadMode::off;
        switch (enabled) {
            case active: return PadMode::menu;
            case active | drive: return PadMode::drive;
            case active | query: return PadMode::query;
            default: return PadMode::off;
        }
    }
    static constexpr unsigned navigation(DWORD buttons,DWORD pov,PadMode mode) noexcept {
        if (mode==PadMode::off) return 0;
        if (mode==PadMode::query)
            return ((buttons & JOY_BUTTON7) ? 512u : 0u) | (pov==9000u ? 128u : 0u);
        unsigned mask=(buttons & JOY_BUTTON12) ? 256u : 0u;
        if (pov==18000u) mask|=32u;
        if (mode==PadMode::drive) return mask;
        if (cross(buttons)) mask|=1u;
        if (buttons & JOY_BUTTON3) mask|=2u;
        if (buttons & JOY_BUTTON5) mask|=4u;
        if (buttons & JOY_BUTTON6) mask|=8u;
        if (pov==0u) mask|=16u;
        if (pov==27000u) mask|=64u;
        if (pov==9000u) mask|=128u;
        return mask;
    }
    static std::string_view response(char (&payload)[96],unsigned held,PadMode mode) noexcept {
        const int n=std::snprintf(payload,sizeof payload,R"({"down":%s,"nav":%u,"drive":%s%s})",
            (held & 1u) ? "true" : "false",held,mode==PadMode::drive ? "true" : "false",
            mode==PadMode::query ? R"(,"query":true)" : "");
        return {payload,static_cast<std::size_t>(n)};
    }
    std::optional<unsigned> sample(ULONGLONG now,PadMode mode) noexcept {
        if (mode==PadMode::off) return {};
        // Enumerating the entire WinMM device list can stall the game thread.
        // A working pad needs only a state read. Retry absent devices slowly.
        if (!connected && now >= nextScan) {
            nextScan = now + 6000;
            const UINT count = joyGetNumDevs();
            for (UINT i=0; i<count; ++i) {
                JOYCAPSW caps{};
                if (joyGetDevCapsW(i,&caps,sizeof caps) == JOYERR_NOERROR &&
                    matches(caps.wMid,caps.wPid,caps.wNumButtons) && (caps.wCaps & JOYCAPS_HASPOV)) {
                    slot = i;
                    connected = true;
                    break;
                }
            }
        }
        if (!connected) return {};
        JOYINFOEX state{};
        state.dwSize = sizeof state;
        state.dwFlags = JOY_RETURNBUTTONS | JOY_RETURNPOV;
        state.dwPOV = JOY_POVCENTERED;
        if (joyGetPosEx(slot,&state) != JOYERR_NOERROR) {
            connected = false;
            nextScan = now + 750;
            return {};
        }
        return navigation(state.dwButtons,state.dwPOV,mode);
    }
};
} // namespace inperpetuity
