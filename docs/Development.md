# Developing LidChest

Build on an Apple silicon Mac with the macOS 26 SDK or newer. Run `xcrun --show-sdk-version` to check the selected SDK. The Makefile uses the Apple toolchain and system frameworks. It requires no package manager, external audio downloads or developer account.

## Local checks

| Command | What it does |
| --- | --- |
| `make build` | Compiles and ad hoc signs `build/LidChest.app`. |
| `make test` | Builds a separate test executable, checks audio and shader hashes, then exercises synthetic hinge reports, tracking, motion thresholds and permission routing. |
| `make test-ui` | Uses a logged-in desktop, briefly displays generated patterns and controls, and plays test sounds. The tests render synthetic pixels and save only their own control views under `build/Interactive.*`. |
| `make install` | Builds and copies the app to the current user's Applications folder if there is no installed copy. |
| `make package` | Builds, tests and verifies a compressed disk image. The image and SHA-256 manifest go to `dist/`. |
| `make icon` | Regenerates the icon and README image from the original AppKit drawing in `scripts/Icon.m`. |

For a one-second **hardware probe** after `make test`, run the command below on a supported MacBook. It samples the lid only, reports the high-rate read cadence and exits. A low rate may fail the test even if the device responds.

```sh
build/Tests/LidChest.app/Contents/MacOS/LidChest --test-sampling
```

The included [GitHub Actions example](build.yml.example) is inactive. Maintainers who want continuous integration can review it and add it as `.github/workflows/build.yml` with workflow write access. It only needs repository read permission at runtime. Hardware and interactive checks stay local.

## Source map

- [Sources/LidChest.m](../Sources/LidChest.m) reads the built-in `las` sensor through IOKit, filters motion, plays audio, manages the AppKit panel and coordinates screen effects. This hardware report format can vary across Macs. The reader validates the fine report against whole degrees and falls back when necessary.
- [Resources/Hinge.metal](../Resources/Hinge.metal) projects the built-in display and draws the angle display in the same coordinate system. The app compiles this shader at runtime. Live perspective is opt-in.
- [Tests/Checks.inc](../Tests/Checks.inc) is compiled only with `LIDCHEST_TESTS`. Test bundles have a separate identifier. Tests simulate permission decisions without changing macOS settings.
- [Resources](../Resources) contains sensor-independent audio banks, one-shot cues, the app icon, bundle metadata and recording credits.

## Before releasing

1. Bump both version fields in `Resources/Info.plist`. Check the download link and the install guide. Update hashes in `Tests/Assets.sha256` only for intentional, reviewed asset changes.
2. Build from a clean checkout. Run `make package` and, on a physical Mac, `make test-ui`. Test startup, sleep, settings persistence and effects at a comfortable hinge angle. Use Preview for the reveal.
3. Mount the disk image, verify the signature and Applications link, and confirm the app and credits match the build. Run `shasum -a 256 -c SHA256SUMS` inside `dist`.
4. Tag the checked commit and attach the disk image and manifest to the release. Label ad hoc builds clearly. For distribution with a verified developer identity, use Developer ID signing, hardened runtime and Apple notarization before publishing. Keep all signing material outside the repository.

When reporting a problem, include the Mac model, macOS version, app version, preset, affected feature and steps. Avoid serial numbers, personal screenshots and screen recordings. Never push the hinge against its stop for a test.
