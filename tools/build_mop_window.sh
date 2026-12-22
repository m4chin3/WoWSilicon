#!/bin/bash
# Build the Win64 helper with Apple clang and the LLVM linker shipped by Rust.
set -euo pipefail
prefix="${1:?Pass the destination Resources folder}"
[[ -d "$prefix" ]]
source_file="$(cd "$(dirname "$0")" && pwd)/mop_window.c"
linker="$(rustc --print sysroot)/lib/rustlib/aarch64-apple-darwin/bin/rust-lld"
build="$(mktemp -d "$prefix/.window-build.XXXXXX")"
trap 'rm -f "$build"/{user32,kernel32}.{def,lib} "$build"/window.{obj,exe}; rmdir "$build"' EXIT
cd "$build"
printf '%s\n' 'LIBRARY user32.dll' EXPORTS FindWindowA GetClientRect GetWindowRect \
    GetWindowLongA SetWindowLongA GetMonitorInfoA MonitorFromWindow IsWindowVisible IsIconic SetWindowPos > user32.def
printf '%s\n' 'LIBRARY kernel32.dll' EXPORTS Sleep GetEnvironmentVariableA > kernel32.def
for lib in user32 kernel32; do
    "$linker" -flavor link /lib "/def:$lib.def" /machine:x64 "/out:$lib.lib"
done
/usr/bin/clang -Wall -Werror -O2 -target x86_64-pc-windows-msvc -fno-stack-protector \
    -c "$source_file" -o window.obj
"$linker" -flavor link /entry:mainCRTStartup /subsystem:windows /nodefaultlib /timestamp:0 \
    /out:window.exe window.obj user32.lib kernel32.lib
mv window.exe "$prefix/mop-window.exe"
