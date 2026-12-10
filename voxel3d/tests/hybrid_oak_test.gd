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
	var counts := [923,1129,1037,1045,1449,1794,1776,1162,1802,2385]
	var clusters := [16,16,16,16,16,65,61,65,65,67]
	var seen: Dictionary = {}
	for x: int in range(-20,21):
		for y: int in range(-20,21):
			if posmod(x*17+y*11,5) in [1,3]:
				seen[Hybrid.variant(Vector2i(x,y),"pine")]=true
	check(seen.size()==5,"all five A01 visual variants reachable by normal pine distribution")
	var oak_seen: Dictionary = {}
	for x: int in range(-20,21):
		for y: int in range(-20,21):
			if posmod(x*17+y*11,5)==0:
				oak_seen[Hybrid.variant(Vector2i(x,y),"oak")]=true
	check(oak_seen.size()==5,"all five A02 adult variants reachable by normal oak distribution")
	check(Hybrid.variant(Vector2i(2,0),"oak")=="oak_hybrid_06" and Hybrid.VARIANTS.size()==10,"ten original impostor models; approved starter oak unchanged")
	check(Trees.BAKE_FAMILIES==Hybrid.ALL_VARIANTS and Trees.BAKE_FAMILIES.size()==50,"runtime and bake families include original ten plus forty age models")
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
		var connected: Dictionary = {}
		var first: Vector3i = cells.keys()[0]
		var queue: Array[Vector3i] = [first]
		connected[first] = true
		var cursor := 0
		while cursor<queue.size():
			var cell := queue[cursor]
			cursor+=1
			for dir: Vector3i in Hybrid.FACE_DIRS:
				var next := cell+dir
				if cells.has(next) and not connected.has(next):
					connected[next]=true
					queue.append(next)
		check(connected.size()==cells.size() and cells.size()==data["wood_voxels"].size(),family+" unique face-connected wood")
		var valid_cards := true
		for cluster: Dictionary in data["leaf_clusters"]:
			if int(cluster["planes"])!=2 or absf(Hybrid.v3(cluster["axis"]).length()-1.0)>0.001: valid_cards=false
		check(valid_cards,family+" exact normalized two-card source")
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
		check(wi.size()==faces*6 and li.size()==clusters[i]*2*6,family+" exposed wood faces and exact two-card clusters")
		check(full.get_surface_count()==2 and is_zero_approx(full.get_aabb().position.y) and is_same(Trees.source(family)["full"],full),family+" correct pivot and cached two surfaces")
		var expected_height: Array[float] = [4.15,4.60076,4.16207,4.24858,4.67806,5.24,6.14,4.29,5.54,5.94]
		check(absf(full.get_aabb().size.y-expected_height[i])<0.03,family+" authored height")
		if family in Hybrid.OAK_VARIANTS:
			var base_count := 0
			for key: Variant in cells:
				var cell: Vector3i = key
				if cell.z==0: base_count+=1
			check(base_count>=16 and base_count<=36,family+" adult 20-30cm trunk base")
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
	print("TAMU_HYBRID_TREE_FAILURES=",failures)
	quit(1 if failures else 0)
