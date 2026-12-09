#!/usr/bin/env bash
# Снимает EXT_meshopt_compression + KHR_mesh_quantization с tevy lod*.glb,
# чтобы Godot runtime (GLTFDocument) мог грузить MLC без editor-плагинов.
# Требует: npx @gltf-transform/cli
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEYS=("$@")
if [[ ${#KEYS[@]} -eq 0 ]]; then
  echo "usage: $0 <prop-key> [prop-key...]" >&2
  exit 2
fi
for key in "${KEYS[@]}"; do
  for lod in lod0 lod1 lod2; do
    src="$ROOT/assets/models/shared/$key/$lod.glb"
    [[ -f "$src" ]] || continue
    tmp1="$(mktemp /tmp/${key}_${lod}_XXXX.glb)"
    tmp2="$(mktemp /tmp/${key}_${lod}_XXXX.glb)"
    echo "==> $key/$lod"
    npx --yes @gltf-transform/cli@4.1.1 copy "$src" "$tmp1"
    npx --yes @gltf-transform/cli@4.1.1 dequantize "$tmp1" "$tmp2"
    cp "$tmp2" "$src"
    rm -f "$tmp1" "$tmp2"
  done
done
