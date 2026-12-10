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
	for family: String in Trees.BAKE_FAMILIES:
		var data := Trees.Hybrid.read_source(family)
		var projection := Trees.fallen_projection(family,0)
		var exact := true
		for row: Array in data["wood_voxels"]:
			var point := Trees.fallen_basis(0)*Trees.Hybrid.godot_axis((Trees.Hybrid.v3(row)+Vector3.ONE*0.5)*Trees.Hybrid.UNIT)
			var col := Vector2i(floori(point.x/S.VOXEL_M),floori(point.z/S.VOXEL_M))
			var span: Vector2 = projection[col]
			if span.x>point.y-0.025+0.00001 or span.y<point.y+0.025-0.00001: exact=false
		var holder := Node3D.new()
		var wood := Trees.spawn_fallen(holder,family,3,0.2)
		check(exact and not projection.is_empty() and is_same(wood.mesh,Trees.source(family)["wood"]) and wood.basis.is_equal_approx(Trees.fallen_basis(3)) and wood.scale.is_equal_approx(Vector3.ONE),family+" exact shared rigid 5cm deadwood")
		holder.free()
		Trees.sources.erase(family)
		Trees.Hybrid.cache.erase(family)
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
