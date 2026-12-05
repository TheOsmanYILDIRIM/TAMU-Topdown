# TAMU Topdown

Use typed GDScript and the Compatibility renderer. Keep Android as the target.
Do not import old TAMU scenes, scripts or art. Reuse game data and rules only after verifying the source and preserving stable IDs.
Ste’s Project is a reference, not an upstream to merge. Keep integrations narrow; never allow two inventories or two sources of save state.
Read SESSION_HANDOFF.md before changing the project. Report static checks, headless tests and Android verification separately.

## 3D voxel asset production (mandatory)
Before changing or generating any 3D nature assets, read [the tree and texture production standard](voxel3d/README.md#ağaç-ve-doğa-varlıkları-üretim-standardı). Preserve approved silhouettes; code actual camera-independent 3D meshes, never substitute a cropped full-tree billboard or a generated concept image. Trees must have fewer than 100 triangles in total, use shared optimized grayscale bark and independent species-specific foliage textures, and retain the voxel-style compact ground contact. Deliver real Godot 360-degree orbit GIFs and compare the normal game view; do not change approved models or claim unrun device tests. The detailed texture prompts and rejected methods are in the linked standard.
