LidChest turns a MacBook hinge into a playable guitar or a creaky wooden chest. This first public build includes two recorded sound presets, a live angle display, the glass reveal, optional live perspective and optional window resize sounds.

**Compatibility** — Apple silicon MacBooks with macOS 26 or newer and a readable lid angle sensor. Tested on an M4 Pro MacBook Pro. Other models are unverified.

**Install** — Download `LidChest-1.18.0-arm64.dmg`, drag LidChest into Applications, eject the image and open the installed copy. Reveal the desktop to see the controls. Try Preview or move the lid gently within its normal range.

**Signing** — The app is ad hoc signed, without Developer ID or Apple notarization. macOS may block the download. [Build from source](https://github.com/ahmadTorkaman/LidChest/tree/v1.18.0#build-from-source) with Apple's command line tools if preferred. To check the download, put both release files in one directory and run `shasum -a 256 -c SHA256SUMS` there.

Live perspective is off by default. It requires Screen Recording and processes the built-in display locally in memory. Window resize sounds require Accessibility. All other effects work without either optional permission.

[Controls and privacy guide](https://github.com/ahmadTorkaman/LidChest/tree/v1.18.0#privacy-and-permissions) · [License and audio credits](https://github.com/ahmadTorkaman/LidChest/tree/v1.18.0#credits-and-license)
