#!/bin/bash
# Build and package the app from this checkout. Installed apps are never used.
set -euo pipefail
cd "$(dirname "$0")/.."
runtime="${WINE_RUNTIME_DIR:-$PWD/.wine-runtime}"
dest="${1:-$PWD/.build/WoWSilicon.app}"
[[ ! -e "$dest" && ! -L "$dest" ]] || { echo "Choose a new .app output path." >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || { echo "$1 not found. $2" >&2; exit 1; }; }
need swift "Install Xcode."
need jq "It comes with macOS 15 and later."
need rustc "Install Rust from https://rustup.rs."
need "${AUDIO_HELPER_CC:-i686-w64-mingw32-gcc}" "Install it with: brew install mingw-w64"
if [[ -d "$runtime" ]]; then
    tools/wine-runtime/validate.sh --runtime "$runtime"
else
    tools/wine-runtime/restore.sh --runtime "$runtime"
fi
make app_icon audio_helper
swift build -c release
bin="$(swift build -c release --show-bin-path)"
work="$(mktemp -d "$PWD/.build/personal.XXXXXXXX")"
app="$work/WoWSilicon.app"
res="$app/Contents/Resources"
bundle="$res/WoWSilicon-swift_WoWSiliconSwift.bundle"
patch="$bundle/Patching"
mkdir -p "$app/Contents/MacOS" "$bundle" "$res/Audio"
cp Packaging/Info.plist "$app/Contents/"
cp "$bin/WoWSilicon" "$app/Contents/MacOS/"
# Debug entries hold absolute build paths. Keep them out of shared builds.
strip -S "$app/Contents/MacOS/WoWSilicon"
ditto "$runtime" "$res/Wine"
cp .build/audio-helper/wowsilicon-audio.exe "$res/Audio/"
cp .build/turtle.icns "$res/"
ditto Sources/WoWSiliconSwift/Resources/Icons "$bundle/Icons"
ditto Sources/WoWSiliconSwift/Resources/Patching "$patch"
tools/build_mop_window.sh "$res"
ditto Packaging/WineNotices "$res/WineNotices"
verify_fixes() {
    (cd "$patch" && shasum -a 256 -c - <<'HASHES'
28a6570de6ac2e56011ae06b1a6383367f8c97cd79a44fb2c997032dbcc9f9f2  rosettax87/libRuntimeRosettax87
67cbdd70e2edb0866f9e8356c257eb3cad826205cbb729e59f8964b1858cd790  rosettax87/rosettax87
58de8c9edcd54d752c43cd641f0e868007c3bb036fe0c5cb77b0b032c21535da  libSiliconPatch/wotlk/libSiliconPatch_Whitemane_SkinLevels.dll
HASHES
    )
}
verify_fixes
if grep -rlaF "$HOME/" "$app"; then
    echo "The app contains paths from this Mac." >&2
    exit 1
fi
# Only sign the outer app. The bundled rosettax87 loader must keep its own entitlements.
codesign --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
verify_fixes
mv "$app" "$dest"
rmdir "$work"
printf 'Built %s\n' "$dest"
