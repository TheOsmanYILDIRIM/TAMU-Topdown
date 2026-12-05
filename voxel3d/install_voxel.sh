#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fL --retry 3 https://github.com/Zylann/godot_voxel/releases/download/v1.7x/GodotVoxelExtension.zip -o "$tmp/voxel.zip"
echo "600737572a5e25541ba6f503e842a3717ba19afafa5474510a6ceff995a1d2d8  $tmp/voxel.zip" | sha256sum -c
unzip -q "$tmp/voxel.zip" -d "$tmp/extracted"
plugin="$(find "$tmp/extracted" -type d -path '*/addons/zylann.voxel' -print -quit)"
test -n "$plugin"
mkdir -p addons
cp -a "$plugin" addons/
test -f addons/zylann.voxel/voxel.gdextension
