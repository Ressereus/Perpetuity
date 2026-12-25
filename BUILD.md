# Building Perpetuity 0.5.16 Alpha

Setup uses the VISE paths in `installer/Payload.cs` to detect a complete installation for Perpetuity-only mode. This check permits writing only Perpetuity files. Keep the normal loader verification and replacement rules separate.

For the pinned VISE runtime, use the [0.5.16 Windows download](https://github.com/wShimp/Perpetuity/releases/tag/v0.5.16-alpha). These steps are for developers.

## Windows x64

Install Node.js (tested with 24), Visual Studio 2022 Build Tools with Desktop development with C++ and the Windows SDK, and the .NET Framework 4.x compiler. Open an x64 Native Tools prompt and run this from the repository root.

    powershell -NoProfile -File .\build.ps1

The build packages the Luau modules, compiles the native plugin, runs its bank, save-slot and release checks, stages the mod in `build/Files/Perpetuity`, and compiles `build/Install Perpetuity.exe`. It never launches the game. To work on scripts alone, run `node source/build.cjs --release`. The generated scripts are under `source/release/Perpetuity/scripts`. With the Luau CLI available, run the headless suites after packaging:

    luau source/tests/contracts.luau   # module boundaries and public surfaces
    luau source/tests/golden.luau      # 30-day golden, save round-trip, invariants
    luau source/tests/memory.luau      # typed memory bus, rings, witness propagation
    luau source/tests/memory-campaign.luau  # campaign tick, save/restore, migration
    luau source/tests/memory-decision.luau  # memory-weighted gang attacks
    luau source/tests/causality.luau   # player-readable causal feedback
    luau source/tests/causality_memory.luau  # real Memory reports to player lines
    luau source/tests/runtime_feedback.luau  # defended fact, witnesses, toast/rumor anti-spam
    luau source/tests/testlab.luau     # manual Tests tab events and decision
    luau source/tests/bases-tab-mock.luau  # Bases command tab: order, actions, failures, quota, real-font rendering, 38-row rail
    luau source/tests/basesview.luau   # pure Bases presenter and malformed-state tolerance
    luau source/tests/basesquota.luau  # crew quota with posted and travelling staff, payroll on arrival
    luau source/tests/test-mode-prices.luau  # price test mode purchases, resales and UI
    luau source/tests/test-mode-settings.luau  # Options toggle persistence and row layout
    luau source/tests/Run.luau         # campaign regression suite
    luau source/tests/fronts.luau      # standalone fronts simulation and interface

The golden test compares against `source/tests/golden.expected.luau`. Regenerate that reference only for a deliberate simulation change, never to make an unrelated refactor pass. The headless tests need no VISE install, game save, bank account or running game.

## Try a local build

Extract the [0.5.16 Alpha Windows ZIP](https://github.com/wShimp/Perpetuity/releases/download/v0.5.16-alpha/Perpetuity-0.5.16-Alpha-Windows.zip) into a fresh staging folder. Keep its `Files/VISE` runtime and license notices. Copy the contents of `build` listed below into the matching locations in that folder.

- `Files/Perpetuity` contains your plugin, scripts, fonts and sound cues.
- `Install Perpetuity.exe` checks your rebuilt files and the pinned VISE 0.9.7 runtime against the embedded manifest.
- Include `VISE-compatible.txt` at the ZIP root. Each row gives the version and lowercase SHA-256 hashes of xinput1_4.dll, vise_core.dll and plugins/vise-luau.asi, separated by spaces. List only sets whose remaining files match the baseline. The online updater reads this list from the verified Perpetuity package.

Follow [the installation guide](INSTALL.txt). Back up saves and campaign data before playtesting. Keep the manifest in `installer/Payload.cs` up to date if you add or rename files. The build refreshes hashes for existing mod files automatically.

## GitHub updates

The build runs the offline installer tests in `installer/UpdateTests.cs`. Release the same setup binary as both Install-Perpetuity.exe and the ZIP's Install Perpetuity.exe. Keep version numbers in sync in setup, native plugin and Luau. The script header identifies the installed version.

The installer checks the most recent 30 public releases for the highest numeric vX.Y.Z-alpha or vX.Y.Z with a matching Windows ZIP. Publish SHA-256 for both the ZIP and Install-Perpetuity.exe in SHA256SUMS.txt at the tagged commit, with two spaces before each filename. GitHub's asset digests must match. Both checks trust the project’s GitHub account. They do not authenticate the publisher independently. Keep the assembly name “Install Perpetuity” and version X.Y.Z.0 for restart verification. Run the ZIP through a prior installer before publishing.

## Where to edit

- [Luau modules](source/src) cover gameplay, menus, contracts and the simulation. [The packager](source/build.cjs) enforces the VISE script size limit.
- [Luau module contracts](source/CONTRACTS.md) list every packaged library, its dependencies and its public surface. [The machine-readable manifest](source/contracts.cjs) is consumed by the packager; [the contract tests](source/tests/contracts.luau) exercise it.
- [Memory feedback design](source/MEMORY_FEEDBACK.md) documents the player-readable causal feedback: what is shown for a direct fact, a named witness account, an unconfirmed rumor and a motivated decision, and where the runtime consumes it.
- [Art and audio](source/art) contain the portrait, fonts and sound cues.
- [Native plugin](native/README.md) covers story slots, input fallback and the payment adapter.
- [Installer](installer) contains the Windows installer and baseline file manifest.
- [Tests](source/tests) include simulation scenarios and mock host fixtures.

The [MIT license](LICENSE) covers original Perpetuity code. Third-party code, fonts and other components retain their own licenses. See [credits](NOTICE.md), [catalog notices](NOTICES.txt), [Kerosene](native/LICENSE-KEROSENE.txt), [VISE](native/LICENSE-VISE.txt) and the [font licenses](source/art/InPerpetuityFonts).
