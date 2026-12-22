# Wrath compatibility fixes

The binaries below match [wowsilicon-patches at 8d9ba3b](https://github.com/m4chin3/wowsilicon-patches/tree/8d9ba3b6a4a16ecc9efab1566426102c40783946).
The matching stock loader keeps its original signature and entitlements.

## Rosetta x87

The modified companion avoids a Rosetta recovery decoder assertion during
x87 execution. It applies when the profile selects rosettax87. The tested
configuration used the WoWSilicon 3.2.2 runtime on macOS 27.2. Other macOS
or Rosetta builds may behave differently.

[Source, MIT license, patch rationale and build instructions](https://github.com/m4chin3/wowsilicon-patches/tree/8d9ba3b6a4a16ecc9efab1566426102c40783946/rosettax87)

## Whitemane Rebuffed SkinLevels

The optional DLL preserves high triangle-index bits when rendering large
models. Applying the Wrath game patch on a Rebuffed installation makes it
available in Mod Manager. Select it there to use it. Repair preserves the
existing selection in dlls.txt, including no SiliconPatch. When switching
variants the loader is placed first and one SiliconPatch is selected.
Other variants already installed in the game folder remain available.

[Build instructions and exact changes to the preview DLL](https://github.com/m4chin3/wowsilicon-patches/tree/8d9ba3b6a4a16ecc9efab1566426102c40783946/siliconpatch)

MoP uses a separate 64-bit Wine bottle and skips both fixes.

## Options

On a patched Rebuffed Wrath install, open **Options → General → Whitemane
Rebuffed compatibility**. The checkbox reads the actual selection from
`dlls.txt`. Enabling it stages the bundled SkinLevels DLL if missing, puts
winerosetta first and deselects other SiliconPatch variants. Disabling it
leaves winerosetta and unrelated mods enabled. Use Mods to select another
variant. The setting follows the game folder and takes effect on next launch.

PandaSilicon has its own settings on each profile.

- **General** offers WDB cleanup, folder access and native [launch shortcuts](../README.md#launch-shortcuts).
- **Graphics** includes window mode, resolution, frame limits, VSync, filtering, texture resolution,
  shadows and distance settings. Values use the [5.4.8 graphics options](https://github.com/Gethe/wow-ui-source/blob/5.4.8/FrameXML/GraphicsQualityLevels.lua).
- **Audio** offers game volumes, spatial stereo, normalization and Wine device
  selection. Launch MoP once before refreshing the device list.
- **Realmlist** edits the client's root realmlist.wtf. Whitemane updates may
  replace this file.
- **Dependencies** checks the MoP client, helper, Wine, Rosetta and Git.
- **Environment** applies custom variables to the game. The launcher's bottle,
  renderer and helper variables stay reserved.

Graphics and volume overrides apply at launch. **Game** shows a saved value
from Config.wtf when available. **In Game** leaves an unspecified value under
the client’s control. **Restore Defaults** applies the Panda preset to the
current tab. **Clear Overrides** keeps the latest game settings. The launcher backs up
changed configs under `~/Library/Logs/Whitemane-MoP`. The 32-bit backend picker,
x87 controls, game patcher and DLL manager stay limited to compatible clients.
