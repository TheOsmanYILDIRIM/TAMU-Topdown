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

Geometry/UV and guide PNG hashes were unchanged after regeneration, 389 sensitive-face checks with zero guide class mismatches. Original model and geometry-specific README are retained as historical snapshots. Godot, animation rig, damage behavior and device tests are pending. Approved skin V01 is archived below. This authoring directory is excluded from Godot import via `.gdignore`.

## Approved skin V01 — 2026-12-11

The user approved the actual rendered model with the leather body and moss-free armor. Use `uv/approved_body_skin_1024.webp` and `uv/approved_armor_skin_512.webp` as the canonical aligned authoring textures, and `uv/approved_runtime_skin_256.webp` for the 256px atlas. All three are lossless WebP and decode to exactly the approved PNG RGBA pixels. The old guides remain unchanged and are not the final textures. The runtime file is 30,594 bytes (49,717 bytes as PNG). `uv/uv_mesh_no_moss.json` preserves every original mesh field except 18 moss vertex tint overrides; the semantic moss tags remain available for a future independent layer. No moss layer is implemented yet. Alignment coordinates are documented in `uv/approved_skin_alignment.json`; raw AI images are not archived.

```sh
cd uv
python build_approved_skin.py --check
# To regenerate the atlas and neutral mesh:
python build_approved_skin.py
```

The local check passed for the approved mask, exact runtime RGBA and neutral mesh. These are authoring assets only; no live game integration or native Godot/Android validation is claimed.

## Approved animation V02 — 2026-12-11

`animation_v02.zip` contains the exact approved Python authoring code, self-contained geometry/UV/skin inputs, verification and 360p review renderer. Extract into a temporary directory, then run `OPENBLAS_NUM_THREADS=1 python verify.py` and `python render_review.py`. Six clips passed the local flat-ground checks again; native Godot, full mesh intersection, terrain, transitions and device validation remain open. The death animation is not included in this approved archive. SHA256: `3fa566d5d239a2d389eeeb5a75f9df3a93bc9e1ac986f135fccd3ad597667084`.

## Native runtime candidate — eight approved clips

`death_v01.zip` (side fall) and `death_v02.zip` (belly collapse) retain the exact authoring source. From repository root run `python tools/bake_kabuk_sirti.py` (numpy, Pillow, numba); CI and Android build this deterministic ZIP. `voxel3d/kabuk_sirti.gd` loads a shared ArrayMesh and a half-float vertex/normal pose atlas; all eight clips use the actual approved source. No external model format. 30 Hz sampled frames interpolate on GPU; approx 11.77 MB decoded pose texture, 1.74 MB compressed ZIP. Independent plate visibility mask, not physical detached loot. Flat-ground movement, prototype armor/health and defensive retreat behavior only. Native tests and physical-device validation are separate; no claim of final balance, exact transition collision or procedural moss.

## Gameplay locomotion revision V03

Eight approved clip samples and the approved texture remain byte-identical. The bake adds two procedural step-turn loops (525 total samples). Runtime translation and rotation are measured from the interpolated render transform; a forward-biased safe route covers up to three flat cells with controlled acceleration/braking. Tests run the real main scene, not a dummy actor. `kabuk_sirti_gameplay_test.gd` samples the actual half-float sole vertices and measures continuous planted contact; renderer capture uses the real surface scene. Transition blending remains a limited geometric crossfade, not terrain IK. Full collision and Android measurements remain separate.
