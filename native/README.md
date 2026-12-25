# Perpetuity native plugin

## Story slot helper

InPerpetuity.asi includes the story slot helper, the DualSense fallback and the payment adapter. Remove the former separate Bank and Slots plugins before installing. It uses the ABI 1.5 event interface to answer a script query on a story load. This version recognizes both the older root-only startup line and VISE 0.9.7's versioned line. It reads the VISE log beside vise_core.dll, counts new title loads since bootstrap and ignores repeated reads of the same load. Keep info logging enabled. The script compares the count with the generation from vise.gameui.save_get. A missing, incomplete or ambiguous result keeps the script waiting. It retries once per second. The plugin has no save writer and does not modify GTA saves. The included build.cmd compiles the combined plugin and runs the offline tests.

When VISE reports no gamepad, the script can request [Windows controller input](https://learn.microsoft.com/en-us/windows/win32/api/joystickapi/ns-joystickapi-joyinfoex) for a standard DualSense (054C/0CE6). With the game in the foreground, the helper reports the D-pad, ×, ○, L1, R1 and R3 to an open menu. While driving with the menu closed, it reports only R3 and D-pad Down for the shortcut. For questioning on foot, it reports only L2 and D-pad Right. Each request expires after 1.1 seconds without a renewal. The helper leaves the controller bindings alone.

The controller helper accepts boolean flags on `inperpetuity.pad.watch`. Send `{"active":true}` for menu input. Set `drive` or `query` to true for the corresponding shortcut. Both flags default to false. Disabling `active`, enabling both shortcuts at once or sending a malformed request stops polling. Only questioning responses on `inperpetuity.pad.cross` include `"query":true`. Their `nav` mask uses bit 512 for L2 (JOY_BUTTON7) and bit 128 for D-pad Right, with `down` and `drive` both false.

## Manual release check

Selecting **Options → Check for updates** sends `inperpetuity.update.check` with a numeric request ID. A Windows worker fetches public release metadata from a fixed GitHub endpoint over HTTPS. It uses the same tag and Windows package rules as Setup, including alpha releases. The request contains no save data, paths or IDs. The script thread returns the matching ID, tag and a bounded notes excerpt or an error via `inperpetuity.update.result`. Checks never install anything. The plugin can unload without waiting for the network.

Build tests use a local fixture. To exercise the public endpoint separately, run `build\release-tests.exe --check-public-release` from the repository root. No game or installer is required.

## InPerpetuityBank

The combined plugin contains the optional Windows x64 story-mode payment adapter. It uses the original VISE 0.5.0 ABI 1.5 headers with VISE 0.9.7 and game build 1.0.2.1. Perpetuity 0.3.0 prefers the VISE bank functions and can use the plugin when those functions are absent. It never submits to both for one payment. Copy only the compiled .asi into the VISE plugins folder. Leave these sources and notices in the distribution. No ViceHook or Kerosene installation is required.

## Scope and test status

This is an experimental build. Offline tests exercise plugin startup, wire messages, request handling and simulated banking. They cannot confirm acceptance, persistence, display or spendability of real credits in a running game. The $2,000,000 ceiling is a rule chosen for Perpetuity. The game may reject smaller credits.

The companion checks the host and build, checks function signatures, allows only story protagonist models, and uses the game's bank balance getter and bank transaction path. It never writes balances directly. A response confirms a credit only if the controlled character and inventory remain unchanged and the balance increases by exactly the submitted amount. A coincident unrelated transfer of precisely that amount cannot be distinguished. Use a separate test save, keep other currency tools off, avoid switching characters during settlement and verify one small deposit from the in-game bank app before booking more.

If the transaction is refused or the bank is full, Perpetuity queues the unpaid amount. On a native fault or ambiguous result, check the in-game account before reconciling the held payment. The companion disables further credits until restart on those outcomes. An interrupted response also needs reconciliation. Do not reissue a request automatically. The plugin does not inject a stock bank notification. Perpetuity displays the receipt.

## Home door helper

The same plugin unlocks the real GTA doors on homes owned and kept vacant in the active Perpetuity campaign. It uses the build 1.0.2.1 door registry and `_REQUEST_DOOR_FLAGS` as documented by VISE's world-doors research and Vice Living v1.20. The Luau side sends `inperpetuity.doors.state` once a second as `{"v":1,"ids":"1,15,128"}`; the native side leases that state for 12 seconds, so a stopped script, sold home, campaign reset or slot change puts changed doors back to their original lock state. Only lockable doors on an owned home's footprint (the 128 generated footprints in `homedata.hpp`, from Vice Living's `homes.txt`) are touched, within 45 m of the player; no other door is changed. Rented-out homes are omitted by the Luau side.

At an owned home the helper also mirrors Vice Living's trespass rule: a wanted level that starts while the player is at the owned home is cleared, unless stars were already present on arrival or the player shot or carjacked a vehicle in the previous minute. It does not clear a wanted level earned elsewhere. The same pass handles NPCs like Vice Living's `calmGuards`, one step earlier: while an owned home is within 120 m of the player, with no wanted level and no recent crime, every living human non-player ped within 60 m of the player that is either (a) standing on the owned home's lot (footprint plus 8 m, not in a vehicle) or (b) actively in combat with the player gets `SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(TRUE)`. In-combat peds also get `CLEAR_PED_TASKS`. The point of (a) is to stop resident/guard NPCs from deciding to expel or phone in the owner at all; (b) covers anyone already chasing the player within 60 m. Mission entities, other players, the player's party, downed peds and anyone the player has already damaged are skipped. The original blocking flag is remembered and restored when the player leaves, commits a crime, becomes wanted, the heartbeat expires or the plugin stops. Nearby peds are read through `GET_PED_NEARBY_PEDS`'s managed array with a `GET_CLOSEST_PED` ring fallback, as in Kerosene/Vice Living. This uses the same game build guard and code signatures as the bank adapter. `doors-tests.cpp` exercises the parser, the generated footprints (including two neighbouring trailers), unlock/restore/retry logic, the trespass rule and the NPC calming filter offline; it never calls game code. A dispatch call the game queued before the helper reacted may still play on the scanner even after the wanted level is cleared. Restoring a lock uses the game scripts' lock mask `1 | 0x200000` (value 1), not mask `1` alone, which was observed to leave a rented-out home's doors usable; every restore logs `restored lock on door <id>`.

## Build and tests

Run build.cmd from a Visual Studio 2022 x64 developer prompt or with MSVC Build Tools 2022 in its default location. The script builds InPerpetuity.asi in ../release/plugins with intermediate files and three test executables in ../build. It runs offline checks using synthetic balances and a mock VISE host. The official VISE SDK's vise-sdk-host.exe can separately check the lifecycle with the full absolute plugin path. Neither test starts the game. The static C++ runtime and bundled SDK headers avoid extra runtime dependencies.

## Event contract

Use VISE's script-thread event bridge. Only load trusted scripts in the same runner. VISE event names are shared within the process.

* Send inperpetuity.bank.ping to request inperpetuity.bank.ready with a version of 1. The companion answers only on a compatible target. This checks compatibility, not current availability of the player's account.
* Persist a journal entry before emitting inperpetuity.bank.request with exactly two positive signed 32-bit integer fields, id and amount. Amounts are in whole dollars. IDs must increase monotonically for this process. Use one in-flight request. Replays, malformed messages and stale IDs are ignored.
* Listen for inperpetuity.bank.result with id, status, before, after and amount. A value of -1 means the corresponding balance was unavailable. Amount is the confirmed credit, zero for every status except paid. Other statuses are full, rejected, unavailable and uncertain.
* Expect a deferred callback. Verify the ID and exact delta again before reducing the pending amount. Keep the remainder of any partial credit. A timeout or interrupted game session cannot prove the transaction failed.

## Third-party code

The transaction adapter is adapted from [ACDevkit/Kerosene PR 125](https://github.com/ACDevkit/Kerosene/pull/125) by AC-Storm-YT, commit e5c6d78eec654e7460d17ddef6f27f00bee228b2, src/wallet.cpp. It uses the upstream bank transaction sequence and build checks. InPerpetuityBank omits the trainer, other buckets and direct-write fallback. The upstream project credits woxa99 and worldsmith contributors for earlier transaction research. See LICENSE-KEROSENE.txt.

VISE public headers and build metadata are from [letilav0/VISE](https://github.com/letilav0/VISE) at 64e08a19a3322dfa526a4c59d3ff502d7c775131. See LICENSE-VISE.txt. No proprietary game files, textures, models or audio are included.

The home-door footprint data in `homedata.hpp` and the layout offsets used by `doors.cpp` are adapted from [pictoe/vice-living](https://github.com/pictoe/vice-living) v1.20 (`homes.txt`, `src/doors.cpp`, `src/homes.cpp`), whose build 1.0.2.1 door registry notes in turn credit VISE's world-doors research. As with the Vice Living catalogue already used by Perpetuity, no general licence covers that project's own data; credit is kept here and the author's agreement is needed before any public redistribution.
