extends SceneTree
const Trees = preload("res://voxel3d/voxel_trees.gd")
const S = preload("res://voxel3d/scale.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures+=1
		push_error("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var available := 0
	for family: String in Trees.BAKE_FAMILIES:
		var raw := Trees.Hybrid.read_source(family)
		var source_cells: Dictionary = {}
		for row: Array in raw["wood_voxels"]:
			source_cells[Vector3i(int(row[0]),int(row[1]),int(row[2]))]=true
		var trimmed := Trees.fallen_cells(family)
		var valid := true
		var produced := false
		for style: int in range(2):
			var data := Trees.branch_data(family,style)
			if data.is_empty(): continue
			produced=true
			var cells: Dictionary = data["cells"]
			var first: Vector3i = cells.keys()[0]
			var seen: Dictionary = {first:true}
			var stack: Array[Vector3i] = [first]
			while not stack.is_empty():
				var c: Vector3i = stack.pop_back()
				for d: Vector3i in Trees.Hybrid.FACE_DIRS:
					var n := c+d
					if cells.has(n) and not seen.has(n):
						seen[n]=true
						stack.append(n)
			for c: Vector3i in cells:
				if not source_cells.has(c) or trimmed.has(c): valid=false
			var mesh: Mesh = data["mesh"]
			var standing: Mesh = Trees.source(family)["wood"]
			if seen.size()!=cells.size() or cells.size()<4 or cells.size()>64 or mesh.surface_get_material(0)!=standing.surface_get_material(0): valid=false
			for turn: int in range(8):
				var pose := Trees.branch_pose(data,turn)
				var bounds := pose*mesh.get_aabb()
				if bounds.size.x>0.76 or bounds.size.z>0.76 or bounds.size.y>0.201 or absf(bounds.position.y-0.005)>0.001 or not pose.basis.get_scale().is_equal_approx(Vector3.ONE): valid=false
		if produced: available+=1
		check(valid,family+" fragments are connected removed source cells with matching bark and flat pose")
		Trees.branch_cache.erase(family+":0")
		Trees.branch_cache.erase(family+":1")
		Trees.fallen_cache.erase(family)
		Trees.sources.erase(family)
		Trees.Hybrid.cache.erase(family)
	check(available>=35,"loose branch geometry available for most age variants")
	var game = load("res://voxel3d/main.tscn").instantiate()
	root.add_child(game)
	game.paused_game=true
	await process_frame
	var ids: Array[String] = []
	var counts: Dictionary = {}
	var fallen_count := 0
	var upright_count := 0
	var valid := true
	for body: Node3D in game.world.objects.values():
		if not body.has_meta("branch_source"): continue
		var id := str(body.get_meta("id"))
		ids.append(id)
		var parent_id := str(body.get_meta("branch_parent"))
		var parent: Node3D = game.world.objects.get(parent_id)
		if parent==null:
			valid=false
			continue
		var is_fallen := parent.has_meta("fallen_source")
		if is_fallen: fallen_count+=1
		else: upright_count+=1
		counts[parent_id]=int(counts.get(parent_id,0))+1
		var family := str(parent.get_meta("fallen_source" if is_fallen else "voxel_tree_v2"))
		var p: Vector2i = body.get_meta("cell")
		var bases: Array = parent.get_meta("fallen_cells") if is_fallen else [parent.get_meta("cell")]
		var near := false
		for q: Vector2i in bases:
			if (q-p).length_squared()<=5: near=true
		if not near or family!=body.get_meta("branch_source") or not game.world.passable(p) or game.world.reserved.get(p)!=id or counts[parent_id]>(3 if is_fallen else 1): valid=false
	check(valid and fallen_count>=4 and upright_count>=1 and ids.size()<=32,"natural distribution, matching parent species and nonblocking reserved patches")
	if ids.is_empty():
		quit(1)
		return
	var id := ids[0]
	var body: Node3D = game.world.objects[id]
	var p: Vector2i = body.get_meta("cell")
	game.player.position=game.world.center(p)
	game.world.player_cell=p
	game.selected=id
	var revision: int = game.world.nav_revision
	check(game.in_range() and game.finish_harvest(id,"branch"),"pick up loose wood")
	check(game.inventory.count_item(game.inventory.bag,&"core:wood_log")==1 and not game.finish_harvest(id,"branch"),"one wood and no duplicate reward")
	check(not game.world.reserved.has(p) and game.world.nav_revision==revision,"release branch patch without rebuilding navigation")
	var before: Dictionary = game.snapshot()
	game.switch_region("cave",Vector2i.ZERO)
	var clear := true
	for node: Node3D in game.world.objects.values():
		if node.has_meta("branch_source"): clear=false
	check(clear,"no surface branches in cave")
	check(game.restore(before)==OK and not game.world.objects.has(id) and game.state()["removed"].has(id),"collected branch persists across restore")
	var stable := true
	for other: String in ids:
		if other!=id and not game.world.objects.has(other): stable=false
	check(stable,"uncollected branch IDs survive reload")
	var invalid: Dictionary = before.duplicate(true)
	invalid.regions.surface.branches[0]["family"]="bad"
	check(game.restore(invalid)!=OK,"invalid branch record rejected before restoring")
	game.free()
	print("TAMU_BRANCH_FAILURES=",failures)
	quit(1 if failures else 0)
