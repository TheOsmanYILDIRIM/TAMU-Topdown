extends SceneTree
const Oak = preload("res://voxel3d/tests/a02_oak.gd")
const Trees = preload("res://voxel3d/tests/legacy_tree_sources.gd")
var failures := 0
func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures += 1
		push_error("FAIL: " + label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	check(FileAccess.get_sha256(Oak.SOURCE) == "00604a21433be294643c79371036744dc3a5c9a4754f5ea1780125988f968da0","approved oak source bytes")
	var d := Oak.read_source()
	var occupied: Dictionary = {}
	var ids: Dictionary = {}
	var wood := 0
	var leaves := 0
	var valid := true
	for part: Dictionary in d["parts"]:
		var id := str(part["id"])
		if ids.has(id) or (part["parent"] != null and not ids.has(str(part["parent"]))): valid = false
		ids[id] = true
		for row: Array in part["cells"]:
			var p := Oak.cell(row)
			if occupied.has(p) or p.y < 0 or int(row[3]) < 0 or int(row[3]) >= d["palette"].size(): valid = false
			occupied[p] = id
			if part["kind"] == "wood": wood += 1
			else: leaves += 1
	check(valid and ids.size() == 23 and wood == 1466 and leaves == 6701 and occupied.size() == 8167,"exact approved cells and part ownership")
	var mesh := Oak.make_mesh()
	check(mesh.get_surface_count() == 1 and mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() > 0,"greedy mesh")
	check(is_equal_approx(mesh.get_aabb().size.y,3.35) and is_equal_approx(mesh.get_aabb().position.y,0.0),"authored height and ground pivot")
	var nodes := Oak.make_parts()
	check(nodes.find_children("*","MeshInstance3D",true,false).size() == 23,"independent parts")
	nodes.free()
	for family: String in ["pine","oak"]:
		var cached := Trees.source(family)
		check(is_same(cached["wood"],Trees.source(family)["wood"]),"cached wood "+family)
		var full: ArrayMesh = cached["full"]
		check(full.get_surface_count() == 2,"shared wood and foliage surfaces "+family)
		var pine := family == "pine"
		var palette: Array = Trees.PINE_PALETTE if pine else Trees.OAK_PALETTE
		var expected := 22 if pine else 19
		check(palette.size() == expected,"one world color per source palette index "+family)
		var unique: Dictionary = {}
		for i: int in range(palette.size()):
			unique[Trees.world_color(family,i)] = true
		check(unique.size() == expected,"distinct coherent material tones "+family)
		var colors: PackedColorArray = full.surface_get_arrays(1)[Mesh.ARRAY_COLOR]
		var restrained := true
		for c: Color in colors:
			if c.g > 0.56 or c.s > 0.51 or c.g < c.r:
				restrained = false
		check(restrained,"muted green runtime vertices "+family)
		var triangles := int(cached["wood"].surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3.0)+int(cached["foliage"].surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3.0)
		check(triangles == (9066 if pine else 11550),"unchanged greedy geometry "+family)
		var fit := Trees.frame(full,Trees.VIEW_DIR)
		check(float(fit["span"]) > 0.0,"positive padded impostor frame "+family)
		print("TAMU_TREE_TRIANGLES ",family," ",int(cached["wood"].surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3.0)+int(cached["foliage"].surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()/3.0))
	print("A02_OAK_TEST_FAILURES=",failures)
	quit(1 if failures else 0)
