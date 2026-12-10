extends SceneTree
const H = preload("res://voxel3d/hybrid_oak.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures+=1
		push_error("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	for species: String in ["oak","pine"]:
		for v: int in range(1,6):
			var last_height := 0.0
			var last_parts := 0
			for stage: int in range(4):
				var key := "%s_%02d_age%d" % [species,v,stage]
				if stage==2: key=H.OAK_VARIANTS[v-1] if species=="oak" else H.PINE_VARIANTS[v-1]
				var d := H.read_source(key)
				var source := H.source(key)
				var mesh: ArrayMesh = source["full"]
				var box := mesh.get_aabb()
				var exact := H.bounds(key)
				check(box.position.is_equal_approx(exact.position) and box.size.is_equal_approx(exact.size),key+" analytic frame")
				check(box.size.y>last_height and mesh.get_surface_count()==2 and d["wood_parts"].size()!=last_parts,key+" age-specific anatomy and increasing height")
				last_height=box.size.y
				last_parts=d["wood_parts"].size()
				var owners: Dictionary = {}
				var ids: Dictionary = {}
				var valid := true
				for part: Dictionary in d["wood_parts"]:
					ids[part.id]=part
					var pivot := Vector3i(int(part.pivot[0]),int(part.pivot[1]),int(part.pivot[2]))
					var cells: Dictionary = {}
					for row: Array in part.cells:
						var c := Vector3i(int(row[0]),int(row[1]),int(row[2]))
						if owners.has(c): valid=false
						owners[c]=part.id
						cells[c]=true
					if not cells.has(pivot): valid=false
					var queue: Array[Vector3i] = [pivot]
					var seen: Dictionary = {pivot:true}
					var i := 0
					while i<queue.size():
						var c := queue[i]
						i+=1
						for dir: Vector3i in H.FACE_DIRS:
							var n := c+dir
							if cells.has(n) and not seen.has(n):
								seen[n]=true
								queue.append(n)
					if seen.size()!=cells.size(): valid=false
				for part: Dictionary in d.wood_parts:
					if part.parent==null: continue
					var contact := false
					for row: Array in part.cells:
						var c := Vector3i(int(row[0]),int(row[1]),int(row[2]))
						for dir: Vector3i in H.FACE_DIRS:
							if owners.get(c+dir)==part.parent: contact=true
					if not contact or not ids.has(part.parent): valid=false
				for row: Array in d.wood_voxels:
					if not owners.has(Vector3i(int(row[0]),int(row[1]),int(row[2]))): valid=false
				for leaf: Dictionary in d.leaf_clusters:
					if not ids.has(leaf.parent) or leaf.planes!=2: valid=false
				check(valid and owners.size()==d.wood_voxels.size(),key+" exclusive connected semantic parts, pivots, parent and leaf links")
				var foliage: ArrayMesh = source["foliage"]
				var expected: Texture2D = H.pine_leaf_material.albedo_texture if species=="pine" else H.leaf_material.albedo_texture
				check(foliage.surface_get_material(0).albedo_texture==expected,key+" original species texture")
				H.cache.erase(key)
	print("TAMU_OAK_PINE_AGE_FAILURES=",failures)
	quit(1 if failures else 0)
