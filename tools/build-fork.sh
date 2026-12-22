#!/bin/bash
# Package the local SwiftPM fork. Never write to the source app or a Wine bottle.
set -euo pipefail
cd "$(dirname "$0")/.."
base="${WOWSILICON_APP:-/Applications/WoWSilicon.app}/Contents"
dest="${1:-$PWD/.build/WoWSilicon.app}"
[[ ! -e "$dest" && ! -L "$dest" ]] || { echo "Choose a new .app output path." >&2; exit 1; }
[[ "$(plutil -extract CFBundleShortVersionString raw "$base/Info.plist")" == 3.2.2 ]]
[[ "$(plutil -extract runtimeRevision raw "$base/Resources/Wine/share/wowsilicon/runtime-lock.json")" == 17 ]]
swift build -c release
bin="$(swift build -c release --show-bin-path)"
work="$(mktemp -d "$PWD/.build/personal.XXXXXXXX")"
app="$work/WoWSilicon.app"
res="$app/Contents/Resources"
bundle="$res/WoWSilicon-swift_WoWSiliconSwift.bundle"
patch="$bundle/Patching"
mkdir -p "$app/Contents/MacOS" "$bundle"
cp Packaging/Info.plist "$app/Contents/"
cp "$bin/WoWSilicon" "$app/Contents/MacOS/"
# Debug entries hold absolute build paths. Keep them out of shared builds.
strip -S "$app/Contents/MacOS/WoWSilicon"
for name in Wine Audio turtle.icns; do
    ditto "$base/Resources/$name" "$res/$name"
done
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
# Only sign the outer app. The original loader must keep its own entitlements.
codesign --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
verify_fixes
mv "$app" "$dest"
rmdir "$work"
printf 'Built %s\n' "$dest"
