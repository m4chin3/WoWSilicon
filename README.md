<p align="center">
  <img src="Sources/WoWSiliconSwift/Resources/Icons/turtlesilicon_icon.png" alt="WoWSilicon icon" width="96" height="96">
</p>

<h1 align="center">WoWSilicon</h1>

## PandaSilicon fork

This branch adds Whitemane Rebuffed MoP 5.4.8, the Rosetta x87 recovery
fix and the optional Whitemane Wrath SkinLevels fix. See the
[compatibility notes](docs/compatibility-fixes.md) for sources and limitations.

## Build on Apple Silicon

Install WoWSilicon 3.2.2 in Applications for its Wine revision 17, audio helper
and icon. Install Xcode and Rust for Apple Silicon. The bundled Wine loader
requires macOS 26.2 or later and Rosetta. Run the following in this checkout.

```sh
GIT_CONFIG_GLOBAL=/dev/null swift test
make bundle
open .build/WoWSilicon-MoP.app
```

Use `WOWSILICON_APP` for a different source app path. For subsequent builds,
move the previous app aside or run `tools/build-fork.sh /path/to/new.app`.
The result is ad-hoc signed for local use. Automatic updates are disabled.
The upstream release workflow is separate and requires its own signing setup.

## Play

Install the client separately. Select **PandaSilicon (5.4.8)** or use **+**
to create a named profile based on it. Choose the folder containing
`Wow-64-rebuffed.exe`, `rebuffed.dll` and `Data/rebuffed.mpq` and press Play.
The default Whitemane folder is detected automatically. MoP uses its own
64-bit bottle at `~/WoWSilicon-MoP`, borderless display and Direct3D 9.
Keep using Whitemane for client updates. Select the folder again if it moves.

Click the current profile name and choose **Manage Profiles…** to rename
profiles, reorder them by dragging or using the arrows, and hide built-in
entries with the eye button. **Show All** restores hidden entries. Click
**Save** to keep changes. Hiding a profile preserves the setup and leaves
its template available under **+**. The last selected profile is remembered.

The fork copies missing settings from the stable launcher on first use.
It stores preferences separately in `~/Library/Application Support/WoWSilicon-MoP`.
Existing Wrath profiles still share the original game files and Wrath bottle.
Changes made to the game folders apply to both launchers. Force Quit stops
the selected bottle, including any other games using that same bottle.

## Credits

WoWSilicon builds on the work of these open-source projects:

- [D9VK](https://github.com/Sikarugir-App/d9vk) — Direct3D 9 translation through Vulkan
- [rosettax87_jit](https://github.com/Lifeisawful/rosettax87_jit) — accelerated x87 translation for Rosetta 2
- [vanilla-tweaks](https://github.com/brndd/vanilla-tweaks) — quality-of-life patches for the Vanilla WoW client
- [x87sidecar](https://github.com/athei/x87sidecar) — isolated, cooperative x87 acceleration
- [MTLd3D](https://github.com/athei/mtld3d) — Direct3D 9 translation through Metal

## Disclaimer

WoWSilicon is not affiliated with or endorsed by Blizzard Entertainment.

This project is not advocating the use of any private server. It is intended to help older client binaries run on Apple Silicon hardware in an efficient and performant way. The project maintainers are not liable for how the launcher is used.
