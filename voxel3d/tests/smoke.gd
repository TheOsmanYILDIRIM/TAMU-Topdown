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
	check(game.load_game(9876)==OK,"disk load")
	print("TAMU_VOXEL_SMOKE_FAILURES=",failures)
	game.free()
	quit(1 if failures else 0)
