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

Install the client separately. Click **Create Profile…** on first launch or
**+** to add another profile. Choose **PandaSilicon (5.4.8)** and enter a
profile name. Choose the folder containing
`Wow-64-rebuffed.exe`, `rebuffed.dll` and `Data/rebuffed.mpq` and press Play.
The launcher can detect a single compatible client in Whitemane’s default games folder.
MoP uses its own
64-bit bottle at `~/WoWSilicon-MoP`, borderless display and Direct3D 9.
Keep using Whitemane for client updates. Select the folder again if it moves.

The launcher uses one shared game icon. It reads `Game.ico` from the fork’s
Application Support folder or extracts a 48 × 48 icon in memory from a local
WoW client. A controller symbol appears if neither is available. The launcher
does not include the game artwork in the app bundle.

The profile menu shows each saved profile’s expansion and version. Choose
**Manage Profiles…** to rename, reorder, duplicate or remove profiles. Copies
have independent launcher settings and share the underlying game files.
Confirm removals and click **Save** to apply your changes. **Cancel** discards
all edits. The launcher remembers the last selected profile.
Existing built-in profiles with a game path, launcher, custom name or changed
settings are kept as ordinary profiles. Unused templates remain available
under **+**. Removing the last profile returns to the creation screen.

### Wrath graphics

Each Wrath profile reads its own saved graphics from `WTF/Config.wtf` at
startup, when selected, when Options opens and after game exit. An edit in
Graphics updates only the corresponding game settings. Renderer and driver
selection stay in the launcher. Profiles pointing to the same game folder
share the settings saved by that client.

### PandaSilicon options

New profiles start borderless on the current display with High textures,
16× filtering, VSync off, a 100 FPS foreground cap and view distance 600.
In **Graphics**, select **Windowed** for a movable 1920 × 1080, 1600 × 900
or 1280 × 720 window. The helper applies sizes that fit the available space.

**Graphics** and **Audio** read saved values from the selected installation’s
`WTF/Config.wtf`. The client can omit settings. **In Game** leaves a value
under game control, and **Partial** means the file does not identify a unique
texture preset. **Restore Defaults** applies the Panda defaults for that tab.
**Clear Overrides** stops applying the selected tab’s game settings on future
launches. It leaves the window mode and existing game file unchanged.

### MoP shortcuts

Choose **Options → General → Create Shortcut…** to export a macOS shortcut.
Signing sends the shortcut name, launcher path and a random identifier to Apple.
The game path and launcher settings, including custom environment variables,
stay in a local snapshot under `~/Library/Application Support/WoWSilicon-MoP/Shortcuts`.
A shortcut uses that snapshot even after its profile changes or is removed.
Recreate it if you move the launcher or game folder, or want new settings.
The shortcut runs the regular Panda launch checks in a separate windowless
instance, using the dedicated MoP bottle.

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
