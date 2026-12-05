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
	DirAccess.make_dir_recursive_absolute("res://voxel-captures/pine")
	for area: String in ["surface"]:
		if area=="cave": game.switch_region(area,Vector2i.ZERO)
		# Fixed preview-only tree in the dry starter clearing, using the real spawn path.
		var cell:=Vector2i(-2,-2)
		if not game.world.passable(cell) or not game.world.dry(cell):
			push_error("PREVIEW_CELL_NOT_AVAILABLE")
			quit(1)
			return
		var tree: StaticBody3D=game.world.spawn_object("preview:pine","tree",cell)
		if tree.get_meta("tree_family","")!="pine":
			push_error("PREVIEW_NOT_PINE")
			quit(1)
			return
		game.player.position=game.world.center(Vector2i.ZERO)
		game.world.player_cell=Vector2i.ZERO
		game.camera.size=14.0
		game.camera_follow()
		game.refresh()
		var ready := false
		for i: int in range(720):
			await physics_frame
			if game.world.terrain.is_area_meshed(AABB(Vector3(-50,0,-50),Vector3(100,16,100))) and viewport_ground_ready(game):
				ready=true
				break
		if not ready:
			push_error("CAPTURE_TERRAIN_NOT_READY "+area)
			quit(1)
			return
		const Cards=preload("res://voxel3d/foliage_cards.gd")
		for factor: float in [1.0,0.5,0.333333]:
			for value: Variant in game.world.objects.values():
				var node:=value as StaticBody3D
				if node.get_meta("tree_family","")=="pine":
					var trunk:=node.get_node("PineTrunk") as MeshInstance3D
					trunk.mesh=Cards.pine_trunk_mesh(factor)
			for i: int in range(12):
				await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image==null or image.is_empty() or image.get_width()>=image.get_height() or image.save_png("res://voxel-captures/pine/game_%d.png"%int(factor*100))!=OK:
				push_error("CAPTURE_FAILED "+area)
				quit(1)
				return
			print("CAPTURE_OK ",area," ",factor," ",image.get_size())
	game.free()
	quit(0)
