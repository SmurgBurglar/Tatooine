#!/usr/bin/env bash
# Builds the shader and installs (or updates) the wallpaper plugin for this user.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

qsb=$(command -v qsb || echo /usr/lib/qt6/bin/qsb)
frag=package/contents/shaders/swipe.frag
if [[ -x $qsb ]]; then
    "$qsb" --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$frag.qsb" "$frag"
elif [[ ! -f $frag.qsb ]]; then
    echo "qsb not found: install qt6-shadertools" >&2
    exit 1
fi
[[ ${1:-} == --build-only ]] && exit 0

if kpackagetool6 -t Plasma/Wallpaper -s local.swipe &>/dev/null; then
    kpackagetool6 -t Plasma/Wallpaper -u package
    echo "Updated. Load the new version with: systemctl --user restart plasma-plasmashell"
else
    kpackagetool6 -t Plasma/Wallpaper -i package
fi
