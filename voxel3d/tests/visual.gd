extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var game = load("res://voxel3d/main.tscn").instantiate()
	root.add_child(game)
	game.paused_game=true
	game.clock.time_of_day=0.42
	game.apply_lighting()
	DirAccess.make_dir_recursive_absolute("res://voxel-captures")
	for area: String in ["surface","cave"]:
		if area=="cave": game.switch_region(area,Vector2i.ZERO)
		game.refresh()
		var ready := false
		for i: int in range(480):
			await physics_frame
			if game.world.terrain.is_area_meshed(AABB(Vector3(-50,0,-50),Vector3(100,16,100))):
				ready=true
				break
		if not ready:
			push_error("CAPTURE_TERRAIN_NOT_READY "+area)
			quit(1)
			return
		for i: int in range(5):
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image==null or image.is_empty() or image.get_width()>=image.get_height() or image.save_png("res://voxel-captures/"+area+".png")!=OK:
			push_error("CAPTURE_FAILED "+area)
			quit(1)
			return
		print("CAPTURE_OK ",area," ",image.get_size())
	game.free()
	quit(0)
