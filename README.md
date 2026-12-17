<p align="center">
  <img src="docs/Icon.png" width="116" alt="">
</p>
<h1 align="center">LidChest</h1>
<p align="center"><b>Play your MacBook hinge like a guitar. Or a creaky wooden chest.</b></p>
<p align="center">
  <a href="https://github.com/ahmadTorkaman/LidChest/releases/latest">Download for Mac</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#privacy-and-permissions">Privacy</a>
</p>

<img align="right" src="docs/Controls.png" width="254" alt="LidChest desktop controls with Fret Slide selected and Live perspective off">

LidChest turns the angle of your MacBook screen into sound and motion. The controls live on your desktop, out of the Dock and menu bar.

- **Fret Slide** follows your hand with recorded guitar slides. Slow movements give a light squeak. Faster ones slide up or down the strings.
- **Wood** plays dry timber creaks in both directions. The optional end cue is a wood snap, or a muted chord in Fret Slide.
- **Angle display** shows the moving angle to a tenth of a degree where supported. It fades at rest.
- **Lid reveal** darkens and blurs the top of the display as it closes. **Live perspective** tilts the desktop and angle display together. The view returns to normal at 100°.
- **Window resize** adds a quiet wood rub when you resize a window in a compatible app.

<br clear="right">

## Install

You need an **Apple silicon MacBook running macOS 26 or later** with a readable built-in lid angle sensor. Development and physical testing used an M4 Pro MacBook Pro. Other models and OS versions are unverified. A Mac that reports only open or closed cannot drive the effect.

> [!IMPORTANT]
> The downloadable app is ad hoc signed. It has no Apple Developer ID signature or notarization. macOS may block it on first launch. You can [build locally from the source](#build-from-source) with Apple's command line tools.

1. [Download the disk image](https://github.com/ahmadTorkaman/LidChest/releases/download/v1.18.0/LidChest-1.18.0-arm64.dmg) and open it. To check the download, put the release's `SHA256SUMS` file beside the disk image and run `shasum -a 256 -c SHA256SUMS` in that folder.
2. Drag **LidChest** into **Applications**, eject the disk image, then open the installed copy in Finder.
3. Reveal the desktop. Select **Wood** or **Fret Slide** and move your lid gently. Use **Preview** to try the visual effect without moving the hinge.

The snap or chord plays once when opening across 131° and rearms at 105° or below. **Never force the hinge to reach the trigger.** Some models may never reach it.

**All effects** pauses everything and remembers your individual switches. The × button hides the panel while effects keep running. Open LidChest again from Finder to bring the panel back. Choose **… → Quit LidChest** to stop it. LidChest does not add a login item.

## Privacy and permissions

The lid sounds, angle readout and standard glass reveal work without screen recording or Accessibility access. LidChest reads the built-in hinge sensor locally through IOKit. It has no analytics, network service, keyboard monitoring or microphone input.

| Optional feature | How to enable it | What it uses |
| --- | --- | --- |
| Live perspective | Enable **Lid reveal**, turn on **Live perspective** and approve Screen Recording in macOS. Reopen if asked. | ScreenCaptureKit supplies the built-in display to a local Metal shader during the effect or Preview. Frames stay in memory and are never saved or shared. The app excludes its own windows and disables audio capture. |
| Window resize | Choose **… → Enable Window Sounds…** and allow LidChest in **System Settings → Privacy & Security → Accessibility**. | The app listens for window resize notifications from the frontmost app. It does not read window contents. Some apps do not send these notifications. |

macOS grants broad permissions for these features. Leave either one off if you prefer. While a tilted view is active, including when you hold the lid below 100°, the system may show its recording indicator. The tilt is visual only. Clicks still land at the original desktop coordinates.

**Reduce Motion** or **Reduce Transparency** pauses the reveal and Preview. If you see only blur, check the Live perspective switch and **System Settings → Privacy & Security → Screen & System Audio Recording**. After replacing an ad hoc build, macOS may need you to remove only LidChest from the relevant permission list, add the current installed copy, then quit and reopen the app.

## Build from source

Use Xcode or Command Line Tools with the macOS 26 SDK or newer on an Apple silicon Mac. There are no external packages to fetch. For the published version, run these commands in Terminal.

```sh
git clone --branch v1.18.0 --depth 1 https://github.com/ahmadTorkaman/LidChest.git
cd LidChest
make test
make install
open "$HOME/Applications/LidChest.app"
```

`make install` installs under your user account without administrator privileges. It refuses to overwrite an installed copy. You can also run `make build` and copy `build/LidChest.app` yourself. See [development and testing](docs/Development.md) for the UI tests, sensor probe and disk image build.

## Updates and removal

Quit LidChest before replacing the app. Keep a single installed copy so the system can identify it for optional permissions. To uninstall, quit and move the app to the Trash. To clear saved choices and panel position, remove `~/Library/Application Support/LidChest/Controls.plist` in Finder. You can revoke optional permissions in System Settings.

## Credits and license

The code, shader and original icon are available under the [MIT license](LICENSE). The recordings have their own terms. See the [wood credits](Resources/Sources.txt) and [guitar credits](Resources/Guitar-Credits.txt), also available via **… → Audio Credits**. Retain the CC BY 3.0 attribution and license link for the edited recordings by svurucu when redistributing.
