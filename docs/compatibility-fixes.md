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
