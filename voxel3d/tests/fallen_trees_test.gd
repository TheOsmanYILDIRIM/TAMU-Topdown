extends SceneTree
const Trees = preload("res://voxel3d/voxel_trees.gd")
const S = preload("res://voxel3d/scale.gd")
var failures := 0
func check(ok: bool, label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures+=1
		push_error("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var removed_total := 0
	var reduced := 0
	for family: String in Trees.BAKE_FAMILIES:
		var data := Trees.Hybrid.read_source(family)
		var original: Dictionary = {}
		for row: Array in data["wood_voxels"]:
			original[Vector3i(int(row[0]),int(row[1]),int(row[2]))]=true
		var kept := Trees.fallen_cells(family)
		var exact := not kept.is_empty() and kept.size()<=original.size()
		var trunk_ok := true
		for part: Dictionary in data.get("wood_parts",[]):
			if part.get("id")!="trunk": continue
			for row: Array in part["cells"]:
				if not kept.has(Vector3i(int(row[0]),int(row[1]),int(row[2]))): trunk_ok=false
		var connected: Dictionary = {}
		var seed: Vector3i = kept.keys()[0]
		var pending: Array[Vector3i] = [seed]
		connected[seed]=true
		while not pending.is_empty():
			var c: Vector3i = pending.pop_back()
			for d: Vector3i in Trees.Hybrid.FACE_DIRS:
				var n := c+d
				if kept.has(n) and not connected.has(n):
					connected[n]=true
					pending.append(n)
		var removed := original.size()-kept.size()
		removed_total+=removed
		if removed>0: reduced+=1
		var low := 2147483647
		var old_down := -2147483647
		for c: Vector3i in original:
			low=mini(low,c.z)
			old_down=maxi(old_down,c.x)
		var base_kept := false
		var new_down := -2147483647
		for c: Vector3i in kept:
			if not original.has(c): exact=false
			if c.z==low: base_kept=true
			new_down=maxi(new_down,c.x)
		for turn: int in range(4):
			var projection := Trees.fallen_projection(family,turn)
			var expected: Dictionary = {}
			for c: Vector3i in kept:
				var point := Trees.fallen_basis(turn)*Trees.Hybrid.godot_axis((Vector3(c)+Vector3.ONE*0.5)*Trees.Hybrid.UNIT)
				var col := Vector2i(floori(point.x/S.VOXEL_M),floori(point.z/S.VOXEL_M))
				var span := Vector2(point.y-0.025,point.y+0.025)
				if expected.has(col):
					var prev: Vector2=expected[col]
					span=Vector2(minf(prev.x,span.x),maxf(prev.y,span.y))
				expected[col]=span
			if projection.size()!=expected.size(): exact=false
			for col: Vector2i in expected:
				if not projection.has(col) or not Vector2(projection[col]).is_equal_approx(expected[col]): exact=false
		var holder := Node3D.new()
		var wood := Trees.spawn_fallen(holder,family,3,0.2)
		var source_mesh: Mesh = Trees.source(family)["wood"]
		check(exact and trunk_ok and connected.size()==kept.size() and base_kept and new_down<=old_down and is_same(wood.mesh,Trees.fallen_mesh(family)) and not is_same(wood.mesh,source_mesh) and wood.mesh.surface_get_material(0)==source_mesh.surface_get_material(0) and wood.basis.is_equal_approx(Trees.fallen_basis(3)) and wood.scale.is_equal_approx(Vector3.ONE),family+" grounded broken branches, connected original cells and retained trunk")
		print("TAMU_FALLEN_TRIM ",family," ",original.size()," -> ",kept.size()," underside ",old_down," -> ",new_down)
		holder.free()
		Trees.fallen_cache.erase(family)
		Trees.sources.erase(family)
		Trees.Hybrid.cache.erase(family)
	check(reduced>=40 and removed_total>0,"most families shorten lower branches without adding cells")
	print("TAMU_FALLEN_TRIM_TOTAL ",reduced," ",removed_total)
	var game = load("res://voxel3d/main.tscn").instantiate()
	root.add_child(game)
	game.paused_game=true
	await process_frame
	var ids: Array[String] = []
	for body: Node3D in game.world.objects.values():
		if body.has_meta("fallen_source"): ids.append(str(body.get_meta("id")))
	check(ids.size()>=1 and ids.size()<=4,"sparse real surface fallen population")
	if ids.is_empty():
		quit(1)
		return
	var id := ids[0]
	var body: Node3D = game.world.objects[id]
	var cells: Array = body.get_meta("fallen_cells")
	var visual := body.get_node("FallenWood") as MeshInstance3D
	var valid := true
	for q: Vector2i in cells:
		if game.world.occupied.get(q)!=id or game.world.passable(q): valid=false
	var projected := Trees.fallen_projection(str(body.get_meta("fallen_source")),int(body.get_meta("fallen_turn")))
	var origin: Vector2i = body.get_meta("cell")
	var offset := origin*S.NAV_VOXELS+Vector2i(2,2)
	var contact := false
	for key: Vector2i in projected:
		var span: Vector2 = projected[key]
		var gap: float = body.position.y+visual.position.y+span.x-game.world.voxel_height(offset+key)*S.VOXEL_M
		if gap < -0.001: valid=false
		if absf(gap)<0.001: contact=true
	check(valid and contact and body.get_child_count()==cells.size()+1,"ground contact, pick shapes and navigation footprint")
	var targets: Array[Vector2i] = game.world.interaction_targets(body)
	check(not targets.is_empty(),"fallen tree reachable from footprint perimeter")
	if not targets.is_empty():
		game.player.position=game.world.center(targets[0])
		game.world.player_cell=targets[0]
		game.selected=id
		check(game.in_range(),"interaction from trunk perimeter")
		check(game.finish_harvest(id,"fallen_tree"),"fallen tree grants normal wood harvest")
		check(game.inventory.count_item(game.inventory.bag,&"core:wood_log")==3 and not game.finish_harvest(id,"fallen_tree"),"single reward, no duplication")
		var freed := true
		for q: Vector2i in cells:
			if game.world.occupied.get(q)==id: freed=false
		check(freed,"all fallen navigation cells released")
		var saved: Dictionary=game.snapshot()
		game.switch_region("cave",Vector2i.ZERO)
		var cave_clear := true
		for node: Node3D in game.world.objects.values():
			if node.has_meta("fallen_source"): cave_clear=false
		check(cave_clear,"no fallen trees in cave")
		check(game.restore(saved)==OK and not game.world.objects.has(id) and game.state()["removed"].has(id),"removed fallen slot persists across save restore")
	game.free()
	print("TAMU_FALLEN_TREE_FAILURES=",failures)
	quit(1 if failures else 0)
