extends SceneTree
const Hybrid = preload("res://voxel3d/hybrid_oak.gd")
const Trees = preload("res://voxel3d/voxel_trees.gd")
var failures := 0
func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures += 1
		push_error("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var counts := [396,368,341,388,411]
	var clusters := [49,47,46,46,49]
	var seen: Dictionary = {}
	for x: int in range(-20,21):
		for y: int in range(-20,21):
			if posmod(x*17+y*11,5)==0:
				seen[Hybrid.variant(Vector2i(x,y))]=true
	check(seen.size()==5,"all five A02 visual variants reachable by normal oak distribution")
	for i: int in range(Hybrid.VARIANTS.size()):
		var family: String = Hybrid.VARIANTS[i]
		var data := Hybrid.read_source(family)
		var source := Trees.source(family)
		var wood: ArrayMesh = source["wood"]
		var leaves: ArrayMesh = source["foliage"]
		var full: ArrayMesh = source["full"]
		var cells: Dictionary = {}
		for row: Array in data["wood_voxels"]:
			cells[Vector3i(int(row[0]),int(row[1]),int(row[2]))]=true
		var faces := 0
		for key: Variant in cells:
			var p: Vector3i = key
			for dir: Vector3i in Hybrid.FACE_DIRS:
				if not cells.has(p+dir): faces+=1
		var wood_arrays := wood.surface_get_arrays(0)
		var leaf_arrays := leaves.surface_get_arrays(0)
		var wi: PackedInt32Array = wood_arrays[Mesh.ARRAY_INDEX]
		var li: PackedInt32Array = leaf_arrays[Mesh.ARRAY_INDEX]
		check(cells.size()==counts[i] and data["leaf_clusters"].size()==clusters[i],family+" exact authored source")
		check(wi.size()==faces*6 and li.size()==clusters[i]*3*6,family+" exposed wood faces and exact three-card clusters")
		check(full.get_surface_count()==2 and is_zero_approx(full.get_aabb().position.y) and is_same(Trees.source(family)["full"],full),family+" correct pivot and cached two surfaces")
		var material := leaves.surface_get_material(0) as StandardMaterial3D
		check(material != null and material.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and material.cull_mode==BaseMaterial3D.CULL_DISABLED,family+" double-sided alpha cutout")
		for mesh: ArrayMesh in [wood,leaves]:
			var arrays := mesh.surface_get_arrays(0)
			var p: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var valid := true
			for j: int in range(0,idx.size(),3):
				if (p[idx[j+2]]-p[idx[j]]).cross(p[idx[j+1]]-p[idx[j]]).normalized().dot(n[idx[j]]) < 0.99: valid=false
			check(valid,family+" clockwise winding and normals")
	print("TAMU_HYBRID_OAK_FAILURES=",failures)
	quit(1 if failures else 0)
