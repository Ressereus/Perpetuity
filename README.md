<p align="center">
  <img src="assets/perpetuity.png" alt="Perpetuity" width="360">
</p>

# Perpetuity 0.5.14 Alpha

**An offline Story Mode mod for Grand Theft Auto VI on Windows x64.**

The gunman who escaped your last fight might come back for revenge. He might take his boss’s place. And if you agree to a truce, he could be the one who warns you about a raid.
Is John Dog the generic NPC behind the e-mails that he seems?

**[Get the Windows installer](https://github.com/wShimp/Perpetuity/releases/download/v0.5.14-alpha/Install-Perpetuity.exe)** | [Offline ZIP](https://github.com/wShimp/Perpetuity/releases/download/v0.5.14-alpha/Perpetuity-0.5.14-Alpha-Windows.zip) | [Release notes](https://github.com/wShimp/Perpetuity/releases/tag/v0.5.14-alpha) | [Player guide](GUIDE.md) | [Join the Discord for release announcements](https://discord.gg/apZ7tyZ4EK)

> **Alpha build for playtesting.** Expect bugs, especially with NPC behavior, spawning and runner compatibility. Back up your Story Mode saves and any existing Perpetuity campaign before playing. Use a separate save slot for testing.

## What changes in Story Mode

- **Up to 10,000 persistent NPCs per campaign.** Survivors remember wounds, interrogations and broken truces. Rivals can earn nicknames, come back stronger or join your crew.
- **38 bases you can capture and staff with your gang.** Eight rival gangs fight for territory even when you’re elsewhere. Follow the money, hunt down officers and watch who takes over when a leader falls.
- **Your own crew.** Hire up to 12 recruits, assign managers and fund raids. Bring a bodyguard along on foot, in a car or on a two-seat bike. Get to them in time if they go down.
- **50 contracts from John Dog.** A story unfolds across 100 emails. Read the clues, find the landmark and pick your target out of a crowd with binoculars.
- **Street encounters.** Interrupt a shakedown, protect a defector, survive a drive-by or attend a funeral for someone you killed. Look for white question marks.
- **Interrogations and hit history.** Question wounded enemies about raids and weak sites. Inspect recorded poses and estimated bullet paths on 3D wireframes of people and wildlife.
- **Campaign news.** Read about betrayals, promotions and takeovers you missed. Each Story Mode save slot keeps its own campaign.

## Install or update

You need game build **1.0.2.1** and a compatible Windows x64 runner. Back up your saves and the runner's `scripts\.data` folder together. Close the game and runner before updating.

1. **Get the 0.5.14 installer once** to enable Setup updates. Earlier installers only update mod files. The installer is unsigned. Keep antivirus enabled and pause if anything is blocked.
2. Select the runner you play with. Use **Browse** if needed.
3. Click **Check for updates**. If a newer Setup is available, you can approve a verified download and restart or keep the current installer. Review the release notes, then choose **Install** or **Update to** to change the game files. Setup backs up changed files.
4. In Story Mode free roam, press **F3** or hold **R3** and tap **D-pad Down**.

For offline setup, extract the full ZIP and run `Install Perpetuity.exe` beside the Files folder. If you opt into a Setup update from this kit, keep using the new copy in `Online Setup`. The offline kit stays intact.

Standalone Setup automatically downloads the latest official Windows VISE bundle and checks its SHA-256 against GitHub. You can also keep a recognized recent installation. No separate trainer is required. If the new VISE fails in game, close the runner, choose **Roll back VISE to known good build (0.9.7)** and click **Verify / repair**. Other mods sharing that runner use the same VISE files.

If Setup cannot verify a loader such as `xinput1_4.dll`, it stops before changing files. Leave the DLL in place and follow the verification prompt. [Setup, backups and removal](INSTALL.txt) | [SHA-256 checksums](SHA256SUMS.txt) | [Scan notes and limitations](https://github.com/wShimp/Perpetuity/releases/tag/v0.5.14-alpha)

## Report an alpha bug

[Open an issue](https://github.com/wShimp/Perpetuity/issues/new) with the runner and version, what you did, what you expected and what happened. For a spawn or turf war problem, include the site or NPC name. Remove personal information from screenshots and log excerpts. Keep saves, keys and game files private.

## Open source

Perpetuity is open source under the [MIT license](LICENSE). [Build from source](BUILD.md) or explore the [gameplay scripts](source/src), [native plugin](native) and [installer](installer). Third-party components retain their own licenses.

## Unofficial project

Perpetuity contains **no Rockstar Games or Take-Two Interactive game source code**. The download includes no game executable, game scripts, extracted game art or audio, game keys or runner. It includes third-party VISE compatibility data such as build identifiers, offsets and short byte signatures. You supply the game.

This independent project has no affiliation with or endorsement from Rockstar Games or Take-Two Interactive. Grand Theft Auto and related marks belong to their respective owners. [Third-party credits and distribution notice](NOTICE.md).
