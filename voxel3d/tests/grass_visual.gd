extends SceneTree

func _initialize() -> void:
	call_deferred("capture")

# The capture must wait for the actual visible terrain, not merely the center chunk.
func viewport_ground_ready(game: Node3D) -> bool:
	var size := root.get_visible_rect().size
	for fy: float in [0.04,0.23,0.5,0.77,0.96]:
		for fx: float in [0.04,0.25,0.5,0.75,0.96]:
			var screen := Vector2(size.x*fx,size.y*fy)
			var origin: Vector3 = game.camera.project_ray_origin(screen)
			var direction: Vector3 = game.camera.project_ray_normal(screen)
			var ray := PhysicsRayQueryParameters3D.create(origin,origin+direction*150.0,1)
			if game.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				return false
	return true

func capture() -> void:
	var game = load("res://voxel3d/main.tscn").instantiate()
	root.add_child(game)
	game.paused_game=true
	game.clock.time_of_day=0.42
	game.apply_lighting()
	game.refresh()
	DirAccess.make_dir_recursive_absolute("res://voxel-captures")
	var ready := false
	for i: int in range(480):
		await physics_frame
		if game.world.terrain.is_area_meshed(AABB(Vector3(-50,0,-50),Vector3(100,16,100))) and viewport_ground_ready(game):
			ready=true
			break
	if not ready:
		push_error("CAPTURE_TERRAIN_NOT_READY")
		quit(1)
		return
	for zoom: float in [20.0,14.0]:
		game.camera.size=zoom
		for strength: float in [0.0,0.4,0.8]:
			game.world.grass_material.set_shader_parameter("grass_detail_strength",strength)
			for i: int in range(12):
				await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := "res://voxel-captures/grass_%d_%d.png" % [int(zoom),int(strength*100)]
			if image==null or image.is_empty() or image.save_png(path)!=OK:
				push_error("CAPTURE_FAILED "+path)
				quit(1)
				return
			print("CAPTURE_OK ",path," ",image.get_size())
	game.free()
	quit(0)
