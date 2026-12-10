extends SceneTree
const Models = preload("res://voxel3d/models.gd")
const Trees = preload("res://voxel3d/tests/legacy_tree_sources.gd")
const Old = preload("res://voxel3d/tests/a05_old_tree.gd")
const Young = preload("res://voxel3d/tests/a04_young.gd")
const Rocks = preload("res://voxel3d/rock_models.gd")
const VoxelRocks = preload("res://voxel3d/voxel_rocks.gd")
const DIRS := [Vector3i.LEFT,Vector3i.RIGHT,Vector3i.UP,Vector3i.DOWN,Vector3i.FORWARD,Vector3i.BACK]
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures += 1
		push_error("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func connected(cells: Dictionary) -> bool:
	if cells.is_empty(): return false
	var start: Vector3i = cells.keys()[0]
	var queue: Array[Vector3i] = [start]
	var seen: Dictionary = {start:true}
	var i := 0
	while i<queue.size():
		var p := queue[i]
		i+=1
		for d: Vector3i in DIRS:
			var q := p+d
			if cells.has(q) and not seen.has(q):
				seen[q]=true
				queue.append(q)
	return seen.size()==cells.size()
func verify_source(data: Dictionary, expected: int) -> bool:
	var cells: Dictionary = {}
	var valid := true
	for part: Dictionary in data["parts"]:
		for row: Array in part["cells"]:
			var p := Vector3i(int(row[0]),int(row[1]),int(row[2]))
			if cells.has(p) or p.y<0 or int(row[3])<0 or int(row[3])>=data["palette"].size(): valid=false
			cells[p]=true
	return valid and cells.size()==expected and connected(cells) and is_equal_approx(float(data["unit_m"]),0.05)
func run() -> void:
	check(verify_source(Old.read_source(),2958),"A05 source cells preserved and face-connected")
	check(verify_source(Young.read_source(),134),"A04 source cells preserved")
	for family: String in ["young","old"]:
		var data := Trees.source(family)
		var full: ArrayMesh = data["full"]
		check(full.get_surface_count()==2 and is_same(data["wood"],Trees.source(family)["wood"]),family+" cached two-material source")
		check(is_equal_approx(full.get_aabb().size.y,1.10 if family=="young" else 2.10),family+" exact authored height")
		for surface: int in range(2):
			var allowed: Dictionary = {}
			var source_data: Dictionary = Young.read_source() if family=="young" else Old.read_source()
			for part: Dictionary in source_data["parts"]:
				if (part["kind"]=="foliage")!=(surface==1): continue
				for row: Array in part["cells"]: allowed[Trees.world_color(family,int(row[3]))]=true
			var colors: PackedColorArray = full.surface_get_arrays(surface)[Mesh.ARRAY_COLOR]
			var valid := not colors.is_empty()
			for c: Color in colors:
				if not allowed.has(c): valid=false
			check(valid,family+" world material palette surface "+str(surface))
	for family: String in VoxelRocks.FAMILIES:
		var data := VoxelRocks.read_source(family)
		var small := family=="rock_v2_small"
		check(verify_source(data,404 if small else 2307),family+" exact cell count and connectivity")
		var mesh := VoxelRocks.get_mesh(family)
		var expected := Vector3(0.60,0.40,0.50) if small else Vector3(1.00,0.65,0.85)
		check(mesh.get_aabb().size.is_equal_approx(expected) and is_zero_approx(mesh.get_aabb().position.y),family+" authored 5cm bounds")
		check(mesh.get_surface_count()==1 and is_same(mesh,VoxelRocks.get_mesh(family)) and mesh.surface_get_material(0)==Rocks.shared_material(),family+" cached shared stone shader")
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var allowed: Dictionary = {}
		for hex: String in data["world_palette"]:
			var c := Color(hex)
			c.a=0.0
			allowed[c]=true
		var valid := not idx.is_empty() and uv.size()==verts.size()
		for c: Color in colors:
			if not allowed.has(c): valid=false
		for i: int in range(0,idx.size(),3):
			var a := idx[i]; var b := idx[i+1]; var c := idx[i+2]
			var n := (verts[c]-verts[a]).cross(verts[b]-verts[a])
			if n.length_squared()<0.0000000001 or n.normalized().dot(normals[a])<0.99: valid=false
		check(valid,family+" UVs, faces and neutral palette without moss")
		print("TAMU_ROCK_TRIANGLES ",family," ",idx.size()/3)
	print("NEW_NATURE_TEST_FAILURES=",failures)
	quit(1 if failures else 0)
