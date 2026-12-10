extends SceneTree
const Trees = preload("res://voxel3d/voxel_trees.gd")
const TreeWorld = preload("res://voxel3d/world.gd")
const VoxelRocks = preload("res://voxel3d/voxel_rocks.gd")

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
	DirAccess.make_dir_recursive_absolute("res://voxel-captures")
	for area: String in ["surface","cave"]:
		if area=="cave": game.switch_region(area,Vector2i.ZERO)
		game.refresh()
		var ready := false
		var ready_deadline := Time.get_ticks_msec() + 220000
		while Time.get_ticks_msec() < ready_deadline:
			await physics_frame
			if game.tree_bake_finished and game.world.terrain.is_area_meshed(AABB(Vector3(-50,maxf(0.0,game.player.position.y/0.2-8.0),-50),Vector3(100,16,100))) and viewport_ground_ready(game):
				ready=true
				break
		if not ready:
			push_error("CAPTURE_TERRAIN_NOT_READY "+area+" bake_finished="+str(game.tree_bake_finished)+" baked="+str(Trees.baked.size()))
			quit(1)
			return
		if area == "surface":
			if not game.tree_bake_ok or Trees.baked.size() != Trees.BAKE_FAMILIES.size() or (OS.get_environment("TAMU_REQUIRE_PACKAGED")=="1" and Trees.bake_origin!="packaged"):
				push_error("CAPTURE_FAILED approved tree bake")
				quit(1)
				return
			var families: Dictionary = {}
			var hybrid_count := 0
			var pine_count := 0
			var oak_variants: Dictionary = {}
			var pine_variants: Dictionary = {}
			var age_variants: Dictionary = {}
			var expected_batches: Dictionary = {}
			var installed := 0
			var active := 0
			for value: Variant in game.world.objects.values():
				var body := value as Node3D
				if not body.has_meta("voxel_tree_v2"): continue
				var card := body.get_node_or_null("VoxelImpostor") as MeshInstance3D
				var shadow := body.get_node_or_null("VoxelShadow") as MeshInstance3D
				if card == null or shadow == null or not card.mesh is QuadMesh or not shadow.mesh is QuadMesh:
					push_error("CAPTURE_FAILED missing world impostor")
					quit(1)
					return
				var species := str(body.get_meta("tree_family",""))
				var visual_id := str(body.get_meta("voxel_tree_v2"))
				families[species] = true
				if species not in Trees.ACTIVE_FAMILIES or visual_id not in Trees.BAKE_FAMILIES or visual_id != Trees.Hybrid.variant(body.get_meta("cell"),species):
					push_error("CAPTURE_FAILED obsolete or incorrect tree visual variant")
					quit(1)
					return
				if species=="oak":
					hybrid_count += 1
					oak_variants[visual_id]=true
				elif species=="pine":
					pine_count += 1
					pine_variants[visual_id]=true
				else:
					age_variants[visual_id]=true
				var sector := Vector2i(floori(body.position.x/TreeWorld.TREE_BATCH_METRES),floori(body.position.z/TreeWorld.TREE_BATCH_METRES))
				expected_batches[visual_id+":"+str(sector)]=true
				installed += 1
				if not bool(body.get_meta("voxel_canopy_hidden",false)):
					active += 1
				if card.visible or shadow.visible or not body.has_meta("voxel_batched"):
					push_error("CAPTURE_FAILED duplicate individual impostor")
					quit(1)
					return
			var actual := 0
			for group: Dictionary in game.world.tree_batches.values():
				var color_node := group["color"] as MultiMeshInstance3D
				var shadow_node := group["shadow"] as MultiMeshInstance3D
				if color_node.multimesh.visible_instance_count!=shadow_node.multimesh.visible_instance_count:
					push_error("CAPTURE_FAILED shadow batch mismatch")
					quit(1)
					return
				actual += color_node.multimesh.visible_instance_count
			if families.size() != Trees.ACTIVE_FAMILIES.size() or installed!=game.world.tree_impostor_total or active!=actual or active!=game.world.tree_impostor_count or game.world.tree_batches.size()!=expected_batches.size():

				push_error("CAPTURE_FAILED missing species")
				quit(1)
				return
			for family: String in Trees.BAKE_FAMILIES:
				var baked_image: Image = Trees.baked[family]["color"]["image"]
				for kind: String in ["color","shadow"]:
					var pixels: Image = Trees.baked[family][kind]["image"]
					var expected := Trees.bake_size(family,kind)
					if pixels.get_size()!=Vector2i(expected,expected) or not pixels.has_mipmaps():
						push_error("CAPTURE_FAILED impostor size/mips "+family+" "+kind)
						quit(1)
						return
				if baked_image.save_png("res://voxel-captures/"+family+"-approved.png") != OK:
					push_error("CAPTURE_FAILED tree image")
					quit(1)
					return
			print("TAMU_TREE_TEXTURE_QUALITY_OK 80 color/shadow pairs")
			# Shared physical camera/scale: no per-sapling zoom or recentering.
			if OS.get_environment("TAMU_REQUIRE_PACKAGED")!="1":
				var sheet := Image.create(1280,1024,false,Image.FORMAT_RGBA8)
				sheet.fill(Color("#d8dcd3"))
				var species_order: Array[String] = ["oak","pine","willow","birch"]
				for row: int in range(species_order.size()):
					for column: int in range(5):
						var family := "%s_%02d_age0" % [species_order[row],column+1]
						var mesh: Mesh = Trees.source(family)["full"]
						var fixed := {"center":Vector3(0,0.65,0),"span":2.0}
						var view := await Trees.capture(game,mesh,Trees.VIEW_DIR,Basis.from_euler(Trees.BAKE_LIGHT*PI/180.0),false,256,Transform3D.IDENTITY,fixed)
						if view.is_empty():
							push_error("CAPTURE_FAILED fixed-scale sapling "+family)
							quit(1)
							return
						var image: Image = view["image"]
						sheet.blend_rect(image,Rect2i(0,0,256,256),Vector2i(column*256,row*256))
						if image.save_png("res://voxel-captures/"+family+"-fixed.png")!=OK:
							push_error("CAPTURE_FAILED fixed-scale image "+family)
							quit(1)
							return
						Trees.sources.erase(family)
						Trees.Hybrid.cache.erase(family)
				if sheet.save_png("res://voxel-captures/saplings-fixed-scale.png")!=OK:
					push_error("CAPTURE_FAILED common sapling sheet")
					quit(1)
					return
				print("TAMU_SAPLINGS_FIXED_SCALE_OK 20 span=2.0")
			DirAccess.make_dir_recursive_absolute("res://voxel-captures/baked")
			for family: String in Trees.BAKE_FAMILIES:
				for kind: String in ["color","shadow"]:
					var pixels: Image = Trees.baked[family][kind]["image"]
					if ResourceSaver.save(pixels,"res://voxel-captures/baked/"+family+"-"+kind+".res")!=OK:
						push_error("CAPTURE_FAILED packaged texture")
						quit(1)
						return
			print("TAMU_WORLD_IMPOSTORS ",active,"/",installed," batches=",game.world.tree_batches.size()," origin=",Trees.bake_origin)
			if hybrid_count==0 or pine_count==0:
				push_error("CAPTURE_FAILED missing hybrid family")
				quit(1)
				return
			print("TAMU_HYBRID_OAK_WORLD_OK ",hybrid_count)
			print("TAMU_HYBRID_PINE_WORLD_OK ",pine_count)
			print("TAMU_WORLD_VARIANTS oak=",oak_variants.size()," pine=",pine_variants.size()," birch/willow=",age_variants.size())
			print("TAMU_AGE_WORLD_OK ",age_variants.size())
			if oak_variants.size()<2 or pine_variants.size()<2 or age_variants.size()<2:
				push_error("CAPTURE_FAILED tree variant diversity")
				quit(1)
				return
			print("TAMU_APPROVED_WORLD_TREES_OK")
			var fallen_count := 0
			for body: Node3D in game.world.objects.values():
				if not body.has_meta("fallen_source"): continue
				var fallen := body.get_node("FallenWood") as MeshInstance3D
				var id := str(body.get_meta("fallen_source"))
				var pose := fallen.transform
				var image_data := await Trees.capture(game,fallen.mesh,Trees.VIEW_DIR,Basis.from_euler(Trees.BAKE_LIGHT*PI/180.0),false,512,pose)
				if image_data.is_empty() or image_data["image"].save_png("res://voxel-captures/fallen-"+id+".png")!=OK:
					push_error("CAPTURE_FAILED fallen tree")
					quit(1)
					return
				fallen_count+=1
			if fallen_count<1 or fallen_count>4:
				push_error("CAPTURE_FAILED fallen tree population")
				quit(1)
				return
			print("TAMU_FALLEN_WORLD_OK ",fallen_count)
			var branch_species: Dictionary = {}
			var loose_count := 0
			for body: Node3D in game.world.objects.values():
				if not body.has_meta("branch_source"): continue
				loose_count+=1
				var family := str(body.get_meta("branch_source"))
				var species := family.split("_")[0]
				if branch_species.has(species): continue
				var twig := body.get_node("LooseBranch") as MeshInstance3D
				var twig_image := await Trees.capture(game,twig.mesh,Trees.VIEW_DIR,Basis.from_euler(Trees.BAKE_LIGHT*PI/180.0),false,256,twig.transform)
				if twig_image.is_empty() or twig_image["image"].save_png("res://voxel-captures/branch-"+species+".png")!=OK:
					push_error("CAPTURE_FAILED loose branch")
					quit(1)
					return
				branch_species[species]=true
			if loose_count<4 or branch_species.size()<2:
				push_error("CAPTURE_FAILED loose branch population")
				quit(1)
				return
			print("TAMU_BRANCH_WORLD_OK ",loose_count," species=",branch_species.size())
			var rock_families: Dictionary = {}
			for value: Variant in game.world.objects.values():
				var body := value as Node3D
				var family := str(body.get_meta("rock_family",""))
				if family in VoxelRocks.FAMILIES and body.has_node("VoxelRock"):
					rock_families[family]=true
			if (game.legacy_generation and rock_families.size()!=VoxelRocks.FAMILIES.size()) or (not game.legacy_generation and (rock_families.size()!=1 or not rock_families.has("rock_v2_small"))):
				push_error("CAPTURE_FAILED missing new rocks")
				quit(1)
				return
			for family: String in VoxelRocks.FAMILIES:
				var image_data := await Trees.capture(game,VoxelRocks.get_mesh(family),Trees.VIEW_DIR,Basis.from_euler(Trees.BAKE_LIGHT*PI/180.0),false)
				if image_data.is_empty() or image_data["image"].save_png("res://voxel-captures/"+family+"-approved.png")!=OK:
					push_error("CAPTURE_FAILED rock image")
					quit(1)
					return
			print("TAMU_APPROVED_WORLD_ROCKS_OK")
		for i: int in range(12):
			await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image==null or image.is_empty() or image.get_width()>=image.get_height() or image.save_png("res://voxel-captures/"+area+".png")!=OK:
			push_error("CAPTURE_FAILED "+area)
			quit(1)
			return
		print("CAPTURE_OK ",area," ",image.get_size())
		if area=="surface":
			# Art-review capture only. The ordinary gameplay screenshot above retains real occlusion.
			game.set_process(false)
			var plants: Variant=game.world.vegetation
			if is_instance_valid(plants):
				var contacted: int=0
				for family: int in range(3):
					var found := false
					var best := Vector3.ZERO
					var best_distance := INF
					for item: Dictionary in plants.records.values():
						if int(item.family)!=family or not plants.visible_plant(item,game.camera): continue
						var tr: Transform3D=item.transform
						var distance := tr.origin.distance_squared_to(game.player.position)
						if distance<best_distance:
							best_distance=distance
							best=tr.origin
							found=true
					if found:
						plants.contact_segment(best-Vector3(0.65,0,0),best+Vector3(0.65,0,0),game.camera)
						contacted+=1
				plants.tick(0.1,{},game.camera)
				if contacted!=3 or plants.active_keys.is_empty():
					push_error("CAPTURE_FAILED vegetation contact")
					quit(1)
					return
				for frame: int in range(4): await RenderingServer.frame_post_draw
				var bent_image := root.get_texture().get_image()
				if bent_image==null or bent_image.is_empty() or bent_image.save_png("res://voxel-captures/surface-plant-contact.png")!=OK:
					push_error("CAPTURE_FAILED vegetation contact image")
					quit(1)
					return
				print("TAMU_VEGETATION_CONTACT_CAPTURE_OK ",plants.active_keys.size()," families=",contacted)
				for key: Vector2i in plants.active_keys.duplicate(): plants.release(key)
			for body: Node3D in game.world.objects.values():
				if body.has_meta("voxel_tree_v2"): Trees.set_occluded(body,false)
			game.world.sync_tree_batches()
			for frame: int in range(4):
				await RenderingServer.frame_post_draw
			var full_image := root.get_texture().get_image()
			if full_image==null or full_image.is_empty() or full_image.save_png("res://voxel-captures/surface-all-canopies.png")!=OK:
				push_error("CAPTURE_FAILED all canopies")
				quit(1)
				return
			game.world.update_tree_visibility(game.camera.position,game.player.position)
			game.set_process(true)
			print("CAPTURE_OK all canopies")
	game.free()
	quit(0)
