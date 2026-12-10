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
	check(Hybrid.AGE_VARIANTS.size()==40 and Trees.BAKE_FAMILIES.size()==50,"forty new age geometries and fifty bakes")
	for species: String in ["willow","birch"]:
		var seen: Dictionary = {}
		for x: int in range(-20,21):
			for y: int in range(-20,21):
				if posmod(x*17+y*11,5)==(4 if species=="willow" else 2):
					seen[Hybrid.variant(Vector2i(x,y),species)]=true
		check(seen.size()==20,species+" all age/variant keys reachable")
		for variant: int in range(1,6):
			var last_height := 0.0
			for stage: int in range(4):
				var key := "%s_%02d_age%d" % [species,variant,stage]
				var data := Hybrid.read_source(key)
				var source := Hybrid.source(key)
				var mesh: ArrayMesh = source["full"]
				var box := mesh.get_aabb()
				var exact := Hybrid.bounds(key)
				check(box.position.is_equal_approx(exact.position) and box.size.is_equal_approx(exact.size),key+" analytical frame matches actual mesh")
				check(box.size.y>last_height and mesh.get_surface_count()==2,key+" increasing age height and two surfaces")
				last_height=box.size.y
				var count: int = [4,11,18,23][stage] if species=="willow" else [5,13,18,24][stage]
				var clusters: int = [5,15,72,82][stage] if species=="willow" else [6,20,42,54][stage]
				check(data["wood_parts"].size()==count and data["leaf_clusters"].size()==clusters,key+" semantic age anatomy and leaf count")
				var cells: Dictionary = {}
				for row: Array in data["wood_voxels"]:
					cells[Vector3i(int(row[0]),int(row[1]),int(row[2]))]=true
				var connected: Dictionary = {}
				var first: Vector3i = cells.keys()[0]
				var queue: Array[Vector3i] = [first]
				connected[first]=true
				var cursor := 0
				while cursor<queue.size():
					var cell := queue[cursor]
					cursor+=1
					for dir: Vector3i in Hybrid.FACE_DIRS:
						var next := cell+dir
						if cells.has(next) and not connected.has(next):
							connected[next]=true
							queue.append(next)
				check(cells.size()==data["wood_voxels"].size() and connected.size()==cells.size(),key+" unique connected integer cells")
				var leaf: ArrayMesh = source["foliage"]
				var material := leaf.surface_get_material(0) as StandardMaterial3D
				var indices: PackedInt32Array = leaf.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
				check(material!=null and material.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and indices.size()==clusters*12,key+" true crossed alpha cutout cards")
				Hybrid.cache.erase(key)
	print("TAMU_AGE_TREE_FAILURES=",failures)
	quit(1 if failures else 0)
