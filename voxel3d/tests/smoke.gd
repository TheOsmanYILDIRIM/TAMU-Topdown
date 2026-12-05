extends SceneTree
var failures := 0
func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: "+description)
	else:
		print("PASS: "+description)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene := load("res://voxel3d/main.tscn") as PackedScene
	var game = scene.instantiate()
	root.add_child(game)
	await process_frame
	await physics_frame
	check(game.ready_world,"world startup")
	if not game.ready_world:
		quit(1)
		return
	var gen = game.world.generator
	var same = load("res://voxel3d/terrain.gd").new()
	same.configure(20261205,false,{})
	check(gen.base_height(Vector2i(17,9))==same.base_height(Vector2i(17,9)),"seed deterministic")
	var buffer := VoxelBuffer.new()
	buffer.create(16,16,16)
	gen.generate_block(buffer,Vector3i(0,0,0),0)
	check(buffer.get_voxel(0,0,0,VoxelBuffer.CHANNEL_TYPE)==3 and buffer.get_voxel(0,7,0,VoxelBuffer.CHANNEL_TYPE)==0,"shallow native voxel generation")
	check(not game.world.path(Vector2i.ZERO,Vector2i(1,0)).is_empty(),"3D surface path")
	check(game.finish_harvest("surface:tree:2:0","tree"),"harvest")
	check(game.inventory.count(game.inventory.bag)==3,"wood credit")
	check(not game.finish_harvest("surface:tree:2:0","tree"),"duplicate harvest rejected")
	game.begin_craft(&"core:planks_from_log")
	for i: int in range(6):
		game.crafting.tick(0.1)
	check(game.inventory.count_item(game.inventory.bag,&"core:wood_plank")==4,"timed crafting")
	game.begin_craft(&"core:bench_from_planks")
	for i: int in range(12):
		game.crafting.tick(0.1)
	check(game.inventory.count_item(game.inventory.bag,&"core:workbench")==1,"workbench crafting")
	game.placement="bench"
	check(game.place(Vector2i(1,1)),"valid placement")
	check(game.inventory.count_item(game.inventory.bag,&"core:workbench")==0,"one item consumed")
	game.placement="bench"
	check(not game.place(Vector2i(1,1)),"overlap rejected")
	game.placement=""
	game.switch_region("cave",Vector2i.ZERO)
	check(game.region=="cave" and game.world.cave,"independent cave")
	game.switch_region("surface",Vector2i.ZERO)
	check(game.world.occupied.has(Vector2i(1,1)),"surface placement survives travel")
	var saved: Dictionary = game.snapshot()
	check(game.restore(saved)==OK,"snapshot roundtrip")
	check(game.restore({"format":"old"})!=OK,"old save rejected")
	check(game.save_game(9876)==OK,"disk save")
	var loaded = game.load_game(9876)
	print("SAVE_RESTORE_RESULT=",error_string(loaded))
	check(loaded==OK,"disk load")
	game.show_bag()
	game.show_craft()
	game.show_build()
	game.show_quest()
	game.show_map()
	game.show_settings()
	check(game.overlay.get_child_count()==1,"simple screens")
	game.clear_panel()
	game.paused_game=true
	var meshed := false
	for attempt: int in range(360):
		await physics_frame
		if game.world.terrain.is_area_meshed(AABB(Vector3(-2,0,-2),Vector3(5,6,5))):
			meshed=true
			break
	check(meshed,"native terrain mesh loaded")
	if meshed:
		await physics_frame
		var ray := PhysicsRayQueryParameters3D.create(Vector3(0.5,12,0.5),Vector3(0.5,-1,0.5),1)
		var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(ray)
		check(not hit.is_empty(),"native terrain collision")
		check(game.world.edit(Vector2i(-1,1),-1),"shallow terrain edit")
		check(not game.world.edit(Vector2i(-1,1),-1),"dig limit")
		game.state()["edits"]=game.world.heights.duplicate(true)
		game.switch_region("cave",Vector2i.ZERO)
		game.switch_region("surface",Vector2i.ZERO)
		check(game.world.height_at(Vector2i(-1,1))==2,"edit persisted across regions")
	print("TAMU_VOXEL_SMOKE_FAILURES=",failures)
	game.free()
	quit(1 if failures else 0)
