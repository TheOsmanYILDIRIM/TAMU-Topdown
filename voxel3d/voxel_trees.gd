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

static func bake_size(family: String) -> int:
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

static func capture(host: Node, mesh: Mesh, direction: Vector3, light_basis: Basis, is_shadow: bool, resolution: int = SIZE, pose: Transform3D = Transform3D.IDENTITY) -> Dictionary:
	var fit := frame_bounds(pose*mesh.get_aabb(), direction)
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
		var resolution := bake_size(family)
		var bounds: AABB = source(family)["full"].get_aabb() if family in Hybrid.VARIANTS else Hybrid.bounds(family)
		var pair: Dictionary = {}
		for kind: String in ["color","shadow"]:
			var path := "res://voxel3d/baked/"+family+"-"+kind+".res"
			if not ResourceLoader.exists(path):
				return false
			# Load CPU-side baked pixels directly; avoid GPU readback on mobile.
			var img := load(path) as Image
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
			fit["image"] = img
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
		var shadow := await capture(host, mesh, light_basis.z, light_basis, true,resolution)
		if not sources.has(family): Hybrid.cache.erase(family)
		if color.is_empty() or shadow.is_empty():
			baked.clear()
			push_warning("TAMU_TREE_BAKE_FAILED " + family + "; using actual voxel mesh")
			return false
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
