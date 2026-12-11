# Kabuk Sırtı (C02) — authoring sources

Approved rotated-voxel V02 geometry and UV reference V02. Authoring only; not connected to the game. All local cells are 0.05 m cubes, armor has independent rigid bases and origins. 4,114 body cells + 1,180 armor cells, 14 armor parts, 1,836 geometry triangles / 1,844 UV triangles. World-aligned body unchanged. Intentional armor shingle overlap; animated collision is not validated. Source meshes are editable JSON, not GLB.

- `geometry/`: original V01 input, V02 generator and exact generated geometry; optional WebGL viewer generator.
- `uv/`: exact rotated geometry input, UV generator, material guide and two unlabeled authoring reference PNGs (3 body nets / 1 shared armor net). The PNGs are painting guides, not final game skins. `prepare_split.py` merges painted images to the existing 256px atlas with fallback patches. Shared UVs intentionally share leg and armor appearance.

## Reproduce
Python 3.13 with numpy, Pillow, numba (verified with numpy 2.3.5, Pillow 12.3.0, numba 0.65.1). Linux preview fonts: DejaVu Sans. From this folder:

```sh
cd geometry
python build.py
python make_viewer.py
cmp kabuk_sirti_rotated.json ../uv/kabuk_sirti_rotated.json
cd ../uv
python paint_reference.py
python prepare_split.py body_reference_1024.png armor_reference_512.png /tmp/kabuk_reference_runtime.png
cmp reference_runtime_256.png /tmp/kabuk_reference_runtime.png
```

Geometry/UV and guide PNG hashes were unchanged after regeneration, 389 sensitive-face checks with zero guide class mismatches. Original model and geometry-specific README are retained as historical snapshots. Godot, animation rig, final skin, damage behavior and device tests are pending. This authoring directory is excluded from Godot import via `.gdignore`.
