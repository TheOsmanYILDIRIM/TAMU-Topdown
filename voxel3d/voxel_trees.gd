extends RefCounted
## Approved sources at their authored 5cm scale. Cache by species, not instance.
const Hybrid = preload("res://voxel3d/hybrid_oak.gd")
# Former IDs are kept only for stable generation mapping; no historical model is loaded.
const FAMILIES := ["pine","oak","autumn","young","old","willow","birch"]
const ACTIVE_FAMILIES := ["pine","oak","willow","birch"]
const BAKE_FAMILIES := Hybrid.ALL_VARIANTS
const VIEW_DIR := Vector3(17, 16.9, 17)
# Match the surface game's full daylight instead of a brighter studio bake.
const BAKE_LIGHT := Vector3(-66, -40, 0)
const BAKE_SUN_ENERGY := 0.82
const BAKE_AMBIENT_ENERGY := 0.62
const SIZE := 512
const AGE_SIZE := 256

# Preserve the new high-resolution willow/birch foliage in visible impostors.
# Keep shadow maps at the previous budget; other tree species are unchanged.
static func bake_size(family: String, kind: String = "color") -> int:
	if kind=="color" and (family.begins_with("willow_") or family.begins_with("birch_")):
		return 1024 if family.ends_with("_age2") or family.ends_with("_age3") else 512
	return AGE_SIZE if family in Hybrid.AGE_VARIANTS else SIZE
static var sources: Dictionary = {}
static var baked: Dictionary = {}
static var bake_origin := "none"

static func source(family: String) -> Dictionary:
	assert(family in BAKE_FAMILIES)
	if not sources.has(family):
		sources[family] = Hybrid.source(family)
	return sources[family]

static func spawn(root: Node3D, family: String) -> MeshInstance3D:
	var data := source(family)
	root.set_meta("voxel_tree_v2", family)
	var wood := MeshInstance3D.new()
	wood.name = "VoxelWood"
	wood.mesh = data["wood"]
	root.add_child(wood)
	var crown := MeshInstance3D.new()
	crown.name = "VoxelFoliage"
	crown.mesh = data["foliage"]
	root.add_child(crown)
	install(root)
	return crown

# The quarter-turn sends original +X downward. Keep the authored trunk intact
# and break only ground-facing protrusions near its underside. Disconnected
# broken tips are removed. Geometry stays on the original 5cm integer lattice.
static var fallen_cache: Dictionary = {}
static var fallen_projection_cache: Dictionary = {}

static func fallen_basis(turn: int) -> Basis:
	return Basis(Vector3.UP,posmod(turn,4)*PI*0.5)*Basis(Vector3.FORWARD,PI*0.5)

static func fallen_cells(family: String) -> Dictionary:
	if fallen_cache.has(family): return fallen_cache[family]["cells"]
	var data := Hybrid.read_source(family)
	var cells: Dictionary = {}
	var trunk: Dictionary = {}
	var profile: Dictionary = {}
	var low := 2147483647
	var seed := Vector3i.ZERO
	var seed_distance := INF
	for row: Array in data["wood_voxels"]:
		var c := Vector3i(int(row[0]),int(row[1]),int(row[2]))
		cells[c]=true
		var distance := float(c.x*c.x+c.y*c.y)
		if c.z<low or (c.z==low and distance<seed_distance):
			low=c.z
			seed=c
			seed_distance=distance
	for part: Dictionary in data.get("wood_parts",[]):
		if str(part.get("id",""))!="trunk": continue
		for row: Array in part["cells"]:
			var c := Vector3i(int(row[0]),int(row[1]),int(row[2]))
			if cells.has(c): trunk[c]=true
	var support := -2147483647
	if trunk.is_empty():
		# The five oak legacy hybrid sources have no semantic parts. Their
		# straight central stem is inferred from the first 60cm of wood.
		for c: Vector3i in cells:
			if c.z<low+12: support=maxi(support,c.x)
		for c: Vector3i in cells:
			if c.x<=support and c.x>=-maxi(2,support+1) and absi(c.y)<=maxi(2,support+1):
				trunk[c]=true
	else:
		for c: Vector3i in trunk:
			support=maxi(support,c.x)
	for c: Vector3i in trunk:
		profile[c.z]=maxi(int(profile.get(c.z,-2147483647)),c.x)
	var candidates: Dictionary = {}
	for c: Vector3i in cells:
		# One or two cells beyond local trunk underside, irregular along the
		# branch rather than a single perfectly flat cut plane.
		var rough := posmod(c.z*13+floori(float(c.y)/2.0)*7,2)
		var limit := mini(support+2,int(profile.get(c.z,support))+1+rough)
		if trunk.has(c) or c.x<=limit: candidates[c]=true
	# Retain only face-connected wood rooted at the original basal stem.
	var kept: Dictionary = {seed:true}
	var pending: Array[Vector3i] = [seed]
	while not pending.is_empty():
		var c: Vector3i = pending.pop_back()
		for d: Vector3i in Hybrid.FACE_DIRS:
			var n := c+d
			if candidates.has(n) and not kept.has(n):
				kept[n]=true
				pending.append(n)
	fallen_cache[family]={"cells":kept,"mesh":null}
	return kept

static func fallen_mesh(family: String) -> ArrayMesh:
	var cells := fallen_cells(family)
	if fallen_cache[family]["mesh"]==null:
		fallen_cache[family]["mesh"]=Hybrid.build_wood(family,cells)
	return fallen_cache[family]["mesh"]

static func fallen_projection(family: String, turn: int) -> Dictionary:
	var key := family+":"+str(posmod(turn,4))
	if fallen_projection_cache.has(key): return fallen_projection_cache[key]
	var rotation := fallen_basis(turn)
	var columns: Dictionary = {}
	for cell: Vector3i in fallen_cells(family):
		var point := rotation*Hybrid.godot_axis((Vector3(cell)+Vector3.ONE*0.5)*Hybrid.UNIT)
		var col := Vector2i(floori(point.x/0.2),floori(point.z/0.2))
		var span := Vector2(point.y-Hybrid.UNIT*0.5,point.y+Hybrid.UNIT*0.5)
		if columns.has(col):
			var prev: Vector2 = columns[col]
			span=Vector2(minf(prev.x,span.x),maxf(prev.y,span.y))
		columns[col]=span
	fallen_projection_cache[key]=columns
	return columns

static func spawn_fallen(root: Node3D, family: String, turn: int, lift: float) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name="FallenWood"
	visual.mesh=fallen_mesh(family)
	visual.basis=fallen_basis(turn)
	visual.position.y=lift
	root.add_child(visual)
	root.set_meta("fallen_source",family)
	root.set_meta("fallen_turn",posmod(turn,4))
	return visual

# Loose branches are connected fragments of the ground-facing wood removed
# from the same tree. Keep original cell coordinates, bark UVs and 5cm cubes.
static var branch_cache: Dictionary = {}

static func branch_data(family: String, style: int) -> Dictionary:
	var key := family+":"+str(posmod(style,2))
	if branch_cache.has(key): return branch_cache[key]
	var kept := fallen_cells(family)
	var original := Hybrid.read_source(family)
	var candidates: Dictionary = {}
	for row: Array in original["wood_voxels"]:
		var c := Vector3i(int(row[0]),int(row[1]),int(row[2]))
		if not kept.has(c): candidates[c]=true
	if candidates.is_empty():
		branch_cache[key]={}
		return {}
	var ordered: Array = candidates.keys()
	ordered.sort_custom(func(a: Vector3i,b: Vector3i): return a.x>b.x if a.x!=b.x else (a.z>b.z if a.z!=b.z else a.y>b.y))
	var best: Dictionary = {}
	var best_score := -INF
	var best_low := Vector3i.ZERO
	var best_high := Vector3i.ZERO
	# Sample distal tips at deterministic positions; choose a short slender
	# connected fragment, never a scaled trunk or disconnected voxel scatter.
	var trials := mini(12,ordered.size())
	for i: int in range(trials):
		var seed: Vector3i = ordered[posmod(floori(float(i)*ordered.size()/trials)+posmod(style,2)*maxi(1,floori(float(ordered.size())/7.0)),ordered.size())]
		var cells: Dictionary = {seed:true}
		var queue: Array[Vector3i] = [seed]
		var lo := seed
		var hi := seed
		var cursor := 0
		while cursor<queue.size() and cells.size()<64:
			var c := queue[cursor]
			cursor+=1
			for d: Vector3i in Hybrid.FACE_DIRS:
				var n := c+d
				if not candidates.has(n) or cells.has(n): continue
				var next_lo := Vector3i(mini(lo.x,n.x),mini(lo.y,n.y),mini(lo.z,n.z))
				var next_hi := Vector3i(maxi(hi.x,n.x),maxi(hi.y,n.y),maxi(hi.z,n.z))
				var span := next_hi-next_lo+Vector3i.ONE
				if maxi(span.x,maxi(span.y,span.z))>10 or mini(span.x,mini(span.y,span.z))>4: continue
				lo=next_lo
				hi=next_hi
				cells[n]=true
				queue.append(n)
				if cells.size()>=64: break
		var extent := hi-lo+Vector3i.ONE
		var length := maxi(extent.x,maxi(extent.y,extent.z))
		var thickness := mini(extent.x,mini(extent.y,extent.z))
		var score := float(length)*4.0-float(thickness)*2.5-float(cells.size())*0.035
		if score>best_score:
			best_score=score
			best=cells
			best_low=lo
			best_high=hi
	if best.size()<4:
		branch_cache[key]={}
		return {}
	var extent := best_high-best_low+Vector3i.ONE
	# The smallest dimension faces up, making the twig lie on its side.
	var pose := Basis.IDENTITY
	if extent.x<=extent.y and extent.x<=extent.z:
		pose=Basis(Vector3.FORWARD,PI*0.5)
	elif extent.y<=extent.z:
		pose=Basis(Vector3.RIGHT,PI*0.5)
	var mesh := Hybrid.build_wood(family,best)
	var result := {"cells":best,"mesh":mesh,"basis":pose}
	branch_cache[key]=result
	return result

static func branch_pose(data: Dictionary, turn: int) -> Transform3D:
	var base: Basis = data["basis"]
	var basis := Basis(Vector3.UP,posmod(turn,8)*PI/4.0)*base
	var mesh: Mesh = data["mesh"]
	var bounds: AABB = Transform3D(basis,Vector3.ZERO)*mesh.get_aabb()
	var middle := bounds.get_center()
	return Transform3D(basis,Vector3(-middle.x,-bounds.position.y+0.005,-middle.z))

## Project all corners of the source bounds to fit a square, padded capture.
static func frame(mesh: Mesh, direction: Vector3) -> Dictionary:
	return frame_bounds(mesh.get_aabb(),direction)

static func frame_bounds(bounds: AABB, direction: Vector3) -> Dictionary:
	var center := bounds.get_center()
	var basis := Basis.looking_at(-direction.normalized(), Vector3.UP)
	var half := 0.0
	for i: int in range(8):
		var p := basis.inverse() * (bounds.get_endpoint(i) - center)
		half = maxf(half, maxf(absf(p.x), absf(p.y)))
	return {"center": center, "basis": basis, "span": half * 2.24}

static func capture(host: Node, mesh: Mesh, direction: Vector3, light_basis: Basis, is_shadow: bool, resolution: int = SIZE, pose: Transform3D = Transform3D.IDENTITY, fixed_frame: Dictionary = {}) -> Dictionary:
	var fit := frame_bounds(pose*mesh.get_aabb(), direction)
	if not fixed_frame.is_empty():
		fit["span"]=float(fixed_frame["span"])
		fit["center"]=fixed_frame["center"]
	var vp := SubViewport.new()
	vp.size = Vector2i(resolution, resolution)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#e0dfca")
	env.environment.ambient_light_energy = BAKE_AMBIENT_ENERGY
	vp.add_child(env)
	var light := DirectionalLight3D.new()
	light.basis = light_basis
	light.light_color = Color("#fff0d5")
	light.light_energy = BAKE_SUN_ENERGY
	light.shadow_enabled = not is_shadow
	light.directional_shadow_max_distance = 24.0
	vp.add_child(light)
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.transform=pose
	vp.add_child(model)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(fit["span"])
	cam.far = 24.0
	vp.add_child(cam)
	var center: Vector3 = fit["center"]
	cam.position = center + direction.normalized() * 10.0
	cam.look_at(center, Vector3.UP)
	cam.current = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		return {}
	img.convert(Image.FORMAT_RGBA8)
	var used := img.get_used_rect()
	var minimum := 6 if resolution==AGE_SIZE else 20
	if used.size.x < minimum or used.size.y < minimum or used.position.x <= 0 or used.position.y <= 0 or used.end.x >= resolution or used.end.y >= resolution:
		return {}
	img.fix_alpha_edges()
	img.generate_mipmaps()
	var material := ShaderMaterial.new()
	material.shader = preload("res://voxel3d/voxel_tree_impostor.gdshader")
	material.set_shader_parameter("tree_image", ImageTexture.create_from_image(img))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * float(fit["span"])
	quad.material = material
	fit["mesh"] = quad
	fit["image"] = img
	return fit

# The existing visual CI job produces these textures from the approved source
# meshes. Export uses the exact same resources, so mobile need not read back a
# framebuffer or render tens of thousands of source triangles to create cards.
static func load_packaged() -> bool:
	var loaded: Dictionary = {}
	var light_basis := Basis.from_euler(BAKE_LIGHT * PI / 180.0)
	for family: String in BAKE_FAMILIES:
		var bounds: AABB = source(family)["full"].get_aabb() if family in Hybrid.VARIANTS else Hybrid.bounds(family)
		var pair: Dictionary = {}
		for kind: String in ["color","shadow"]:
			var resolution := bake_size(family,kind)
			var path := "res://voxel3d/baked/"+family+"-"+kind+".res"
			if not ResourceLoader.exists(path):
				return false
			# Load CPU-side baked pixels directly; avoid GPU readback on mobile.
			var img := ResourceLoader.load(path,"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
			if img == null or img.is_empty() or img.get_width()!=resolution or img.get_height()!=resolution:
				return false
			var tex := ImageTexture.create_from_image(img)
			var used := img.get_used_rect()
			var minimum := 6 if resolution==AGE_SIZE else 20
			if used.size.x<minimum or used.size.y<minimum or used.position.x<=0 or used.position.y<=0 or used.end.x>=resolution or used.end.y>=resolution:
				return false
			var fit := frame_bounds(bounds, VIEW_DIR if kind=="color" else light_basis.z)
			var material := ShaderMaterial.new()
			material.shader = preload("res://voxel3d/voxel_tree_impostor.gdshader")
			material.set_shader_parameter("tree_image",tex)
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE*float(fit["span"])
			quad.material = material
			fit["mesh"] = quad
			# The Android renderer only needs the uploaded texture, not a second
			# full CPU pixel copy of all 160 baked images.
			if not OS.has_feature("android"): fit["image"] = img
			pair[kind] = fit
		loaded[family] = pair
	baked = loaded
	bake_origin = "packaged"
	print("TAMU_TREE_PACKAGED_OK")
	return true

## Called once from the persistent game node; headless tests use source meshes.
static func prepare(host: Node) -> bool:
	if baked.size() == BAKE_FAMILIES.size():
		return true
	if load_packaged():
		return true
	var light_basis := Basis.from_euler(BAKE_LIGHT * PI / 180.0)
	for family: String in BAKE_FAMILIES:
		var resolution := bake_size(family)
		var mesh: Mesh = source(family)["full"] if sources.has(family) or family in Hybrid.VARIANTS else Hybrid.source(family)["full"]
		var color := await capture(host, mesh, VIEW_DIR, light_basis, false,resolution)
		var shadow := await capture(host, mesh, light_basis.z, light_basis, true,bake_size(family,"shadow"))
		if not sources.has(family): Hybrid.cache.erase(family)
		if color.is_empty() or shadow.is_empty():
			baked.clear()
			push_warning("TAMU_TREE_BAKE_FAILED " + family + "; using actual voxel mesh")
			return false
		if OS.has_feature("android"):
			color.erase("image")
			shadow.erase("image")
		baked[family] = {"color": color, "shadow": shadow}
		print("TAMU_TREE_BAKE_OK ", family)
	bake_origin = "runtime"
	return true

static func install(root: Node3D) -> void:
	var family := str(root.get_meta("voxel_tree_v2", ""))
	if not baked.has(family) or root.has_node("VoxelImpostor"):
		return
	for kind: String in ["color", "shadow"]:
		var data: Dictionary = baked[family][kind]
		var node := MeshInstance3D.new()
		node.name = "VoxelImpostor" if kind == "color" else "VoxelShadow"
		node.mesh = data["mesh"]
		node.position = data["center"]
		node.basis = data["basis"]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == "color" else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		root.add_child(node)
	set_occluded(root, bool(root.get_meta("voxel_canopy_hidden", false)))

static func set_occluded(root: Node3D, hidden: bool) -> void:
	root.set_meta("voxel_canopy_hidden", hidden)
	var card := root.get_node_or_null("VoxelImpostor") as MeshInstance3D
	var shadow := root.get_node_or_null("VoxelShadow") as MeshInstance3D
	var wood := root.get_node("VoxelWood") as MeshInstance3D
	var crown := root.get_node("VoxelFoliage") as MeshInstance3D
	if card == null:
		wood.visible = true
		crown.visible = not hidden
		return
	var individual := not bool(root.get_meta("voxel_batched",false))
	card.visible = individual and not hidden
	shadow.visible = individual and not hidden
	wood.visible = hidden
	crown.visible = false

## Fixed-view baked lighting is approximated with a shared day/night tint.
## The light-facing shadow silhouette rotates with the sun; its baked shape is fixed.
static func set_lighting(daylight: float) -> void:
	for data: Dictionary in baked.values():
		var quad: QuadMesh = data["color"]["mesh"]
		var material := quad.material as ShaderMaterial
		material.set_shader_parameter("light_factor", clampf(0.40 + daylight * 0.60, 0.40, 1.0))
