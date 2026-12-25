# WoWSilicon reference

Everything beyond the [setup guide](../README.md).

This unofficial fork of
[WoWSilicon](https://github.com/WoWSilicon/WoWSilicon) adds Whitemane Rebuffed MoP 5.4.8, the Rosetta x87 recovery
fix and the optional Whitemane Wrath SkinLevels fix. See the
[compatibility notes](compatibility-fixes.md) for sources and limitations.
It can also make [launcher apps](#launcher-apps) that start a game directly.

**No telemetry.** The original app’s usage reporting is removed, and the launcher
does not report anything about you, your Mac or your games. See
[what uses the network](#privacy-and-network-use).

## Download

Get the DMG from [Releases](https://github.com/m4chin3/WoWSilicon/releases).
It needs an Apple Silicon Mac, macOS 26.2 or later and Rosetta. No game client
is included.

The app has the same name as the original WoWSilicon. Dragging it to
Applications replaces the original. Your profiles and settings carry over, and
the old ones are copied to `~/Library/Application Support/WoWSilicon/Backups`
on first launch. Do not use both apps side by side, since they share settings.
This build is based on 3.2.2. The original 3.3.0 preview uses a different Wine
bottle, so do not install this over it without moving `~/WoWSilicon` aside.

The app is not notarized, so macOS blocks it at first. After copying it to
Applications, run:

```sh
xattr -cr /Applications/WoWSilicon.app
```

## Build on Apple Silicon

Everything comes from this repository and its pinned downloads. An installed
WoWSilicon is not used. You need macOS 26.2 or later and:

- Xcode
- Rosetta: `softwareupdate --install-rosetta`
- [Rust](https://rustup.rs) for Apple Silicon, whose linker builds the MoP window helper
- mingw-w64, which builds the audio helper: `brew install mingw-w64`

Then run:

```sh
GIT_CONFIG_GLOBAL=/dev/null swift test
make bundle
open .build/WoWSilicon.app
```

The first build downloads the Wine runtime (64 MB) into `.wine-runtime` and
checks it against `Packaging/WineRuntime/artifact-lock.json`. Later builds reuse
it. Set `WINE_RUNTIME_DIR` to use a runtime from another folder. For subsequent builds,
move the previous app aside or run `tools/build-fork.sh /path/to/new.app`.
The result is ad-hoc signed for local use. It never updates itself.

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
share the settings saved by that client. The foreground and background FPS
limits stay at the game’s defaults until you change them.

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

### Launcher apps

Choose **Options → General → Create Launcher App…** to make a small app that
starts the selected profile’s game directly, for example from the Dock or
Spotlight. It is created on your Mac and nothing is sent anywhere. The game path
and launcher settings, including custom environment variables, stay in a local
file under `~/Library/Application Support/WoWSilicon/Shortcuts`.
A launcher always uses the current settings of its profile. If you remove the
profile, it uses the settings from when you created the launcher.
Create it again if you move WoWSilicon.
It launches the game from a separate windowless instance. MoP uses its
dedicated bottle and other games use the bottle currently set in Options.
Shortcuts made by earlier builds still work if **Allow Running Scripts** is on
in the Shortcuts app’s advanced settings.

### Menu bar

The controller icon in the menu bar starts any profile, shows what is running
and can Force Quit it. While it is on, closing the window keeps WoWSilicon
open. Turn it off with **Options → General → Show in menu bar**, and closing
the window quits the app.

### Crash notice

While WoWSilicon is open, it tells you when a game crashes and can open the
error log the game saved. If there is none, it looks for a crash in the Wine
log of games started from the main window or the menu bar.

Wine logs of the last 10 launches are kept in `~/Library/Logs/WoWSilicon`, and
for MoP in `~/Library/Logs/Whitemane-MoP`. **Options → General → Open Logs**
shows them. With **Show Terminal** on, the output goes to Terminal instead.
Nothing is sent anywhere.

### Settings and bottles

The fork stores its settings in `~/Library/Application Support/WoWSilicon`, the
same folder as the original app. On first launch it backs up existing settings
there and moves in any from earlier fork builds (`WoWSilicon-MoP`).
Existing Wrath profiles use the original game files and Wrath bottle.
Changes made to the game folders apply to both launchers. Force Quit stops
the selected bottle, including any other games using that same bottle.

## Privacy and network use

This fork has no telemetry, crash reporting or automatic update checks, and it
never uploads logs. The launcher connects to the internet only when you:

- click **Check for New Build**, which asks GitHub for this fork’s latest release
- install, update or check addons, which contacts each addon’s Git host
- install the Visual C++ runtime (Microsoft) or Wine Mono (downloaded by Wine)
- start a game for the first time, when Wine may offer to download Wine Mono
- install Rosetta or Git, which opens Apple’s installers

Games, their own launchers and other programs you run in Wine make their own connections.

The debug log in **Troubleshooting** is only copied to the clipboard. It hides
account names in `Config.wtf` and environment variable values, but still lists
folder paths, file names and realm settings. Check it before you share it.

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
