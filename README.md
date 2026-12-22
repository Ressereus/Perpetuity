<p align="center">
  <img src="assets/perpetuity.png" alt="Perpetuity" width="360">
</p>

# Perpetuity 0.5.10 Alpha

**An offline Story Mode mod for Grand Theft Auto VI on Windows x64.**

The gunman who escaped your last fight might come back for revenge. He might take his boss’s place. And if you agree to a truce, he could be the one who warns you about a raid.
Is John Dog the generic NPC behind the e-mails that he seems?

**[Download Perpetuity 0.5.10 Alpha for Windows](https://github.com/wShimp/Perpetuity/releases/download/v0.5.10-alpha/Perpetuity-0.5.10-Alpha-Windows.zip)** · [Release notes](https://github.com/wShimp/Perpetuity/releases/tag/v0.5.10-alpha) · [Player guide](GUIDE.md)

> **Alpha build for playtesting.** Expect bugs, especially with NPC behavior, spawning and runner compatibility. Back up your Story Mode saves and any existing Perpetuity campaign before playing. Use a separate save slot for testing.

## What changes in Story Mode

- **Up to 10,000 persistent NPCs per campaign.** Survivors remember wounds, interrogations and broken truces. Rivals can earn nicknames, come back stronger or join your crew.
- **38 bases you can capture and staff with your gang.** Eight rival gangs fight for territory even when you’re elsewhere. Follow the money, hunt down officers and watch who takes over when a leader falls.
- **Your own crew.** Hire up to 12 recruits, assign managers and fund raids. Bring a bodyguard along on foot, in a car or on a two-seat bike. Get to them in time if they go down.
- **50 contracts from John Dog.** A story unfolds across 100 emails. Read the clues, find the landmark and pick your target out of a crowd with binoculars.
- **Street encounters.** Interrupt a shakedown, protect a defector, survive a drive-by or attend a funeral for someone you killed. Look for white question marks.
- **Interrogations and hit history.** Question wounded enemies about raids and weak sites. Inspect recorded poses and estimated bullet paths on 3D wireframes of people and wildlife.
- **Campaign news.** Read about betrayals, promotions and takeovers you missed. Each Story Mode save slot keeps its own campaign.

## Upgrading from 0.5.9

The installer can upgrade the original bundled VISE 0.9.1 files to [0.9.7](https://github.com/letilav0/VISE/releases/tag/v0.9.7). It backs up replacements and checks each old runtime file by path and SHA-256. Check compatibility with other mods sharing your runner. Back up your saves and `scripts\.data` together before upgrading.

VISE 0.9.7 addresses [a reported Defender false positive](https://github.com/letilav0/VISE/issues/414). [Read the scan results and remaining warnings](https://github.com/wShimp/Perpetuity/releases/tag/v0.5.10-alpha) before installing. Keep antivirus enabled and pause if it blocks a file.

## Install

You need a working copy of the game on build **1.0.2.1** and a compatible Windows x64 runner. The installer includes the **VISE 0.9.7** components Perpetuity uses. No separate trainer is required.

1. Close the game and runner. Download **Perpetuity-0.5.10-Alpha-Windows.zip** from the link above. Use the Windows ZIP for installation.
2. Choose **Extract All** and keep the `Files` folder next to `Install Perpetuity.exe`.
3. Run **Install Perpetuity.exe**. Check the detected runner path or choose **Browse** to select the executable you use. Click **Install Perpetuity**.
4. Load Story Mode and wait for free roam. Press **F3** or hold **R3** and tap **D-pad Down**.

The installer is unsigned. [Manual installation, upgrade and removal instructions](INSTALL.txt) are included. The installer backs up files it replaces and stops if a different loader occupies a required path. [Check the ZIP’s SHA-256](SHA256SUMS.txt).

## Report an alpha bug

[Open an issue](https://github.com/wShimp/Perpetuity/issues/new) with the runner and version, what you did, what you expected and what happened. For a spawn or turf war problem, include the site or NPC name. Remove personal information from screenshots and log excerpts. Keep saves, keys and game files private.

## Open source

Perpetuity is open source under the [MIT license](LICENSE). [Build from source](BUILD.md) or explore the [gameplay scripts](source/src), [native plugin](native) and [installer](installer). Third-party components retain their own licenses.

## Unofficial project

Perpetuity contains **no Rockstar Games or Take-Two Interactive game source code**. The download includes no game executable, game scripts, extracted game art or audio, game keys or runner. It includes third-party VISE compatibility data such as build identifiers, offsets and short byte signatures. You supply the game.

This independent project has no affiliation with or endorsement from Rockstar Games or Take-Two Interactive. Grand Theft Auto and related marks belong to their respective owners. [Third-party credits and distribution notice](NOTICE.md).
