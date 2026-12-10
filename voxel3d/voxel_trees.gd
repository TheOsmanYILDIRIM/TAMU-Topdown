extends RefCounted
## Approved sources at their authored 5cm scale. Cache by species, not instance.
const Models = preload("res://voxel3d/models.gd")
const Pine = preload("res://voxel3d/data/a01_pine.gd")
const Oak = preload("res://voxel3d/data/a02_oak.gd")
const Autumn = preload("res://voxel3d/data/a03_autumn.gd")
const Young = preload("res://voxel3d/data/a04_young.gd")
const Old = preload("res://voxel3d/data/a05_old_tree.gd")
const Hybrid = preload("res://voxel3d/hybrid_oak.gd")
const FAMILIES := ["pine","oak","autumn","young","old"]
# Stable gameplay species remain unchanged; each visual variant has an independent bake/cache key.
const BAKE_FAMILIES := ["pine","oak","autumn","young","old", "oak_hybrid_01", "oak_hybrid_02", "oak_hybrid_03", "oak_hybrid_04", "oak_hybrid_05"]
const VIEW_DIR := Vector3(17, 16.9, 17)
# Match the surface game's full daylight instead of a brighter studio bake.
const BAKE_LIGHT := Vector3(-66, -40, 0)
const BAKE_SUN_ENERGY := 0.82
const BAKE_AMBIENT_ENERGY := 0.62
# Environment-specific palette, indexed exactly like the immutable approved sources.
# Muted gray-brown bark; pine cooler and darker than oak's olive canopy.
const PINE_PALETTE := [
	"#43392f","#4c4135","#584b3c","#645543","#71614e","#7d6c56",
	"#473c31","#554737","#63523e",
	"#293d2d","#354a33","#42583a","#506440","#62764b",
	"#3b342e","#463d33","#504438","#5b4d40","#665747","#71614f","#7d6d59","#897962"
]
const OAK_PALETTE := [
	"#42382f","#4d4237","#594b3e","#645543","#70604b","#7a6b54","#85765e","#90816a","#605749","#7b7160",
	"#34412b","#3c4a2e","#445433","#4c5c37","#54643a","#5d6d40","#677747","#72814e","#7e8c56"
]
# A03 V02 is already approved in the world palette; do not recolor it again.
const AUTUMN_PALETTE := ["#463c33","#51473c","#5c5042","#695a48","#776652","#525635","#64633c","#777044","#877c49","#988a50","#a6975a"]
const YOUNG_PALETTE := ["#42382f","#4d4237","#594b3e","#645543","#70604b","#7a6b54","#445433","#4c5c37","#5d6d40","#72814e","#7e8c56"]
# Map the approved Froxel color indices, not the geometry, to the existing muted oak palette.
const OLD_PALETTE := ["#34412b","#3c4a2e","#445433","#54643a","#677747","#72814e","#7e8c56","#645543","#4d4237","#70604b","#85765e"]
const SIZE := 512
static var sources: Dictionary = {}
static var baked: Dictionary = {}
static var bake_origin := "none"
static var bark: ShaderMaterial

static func world_color(family: String, index: int) -> Color:
	var palette: Array = OAK_PALETTE
	match family:
		"pine": palette = PINE_PALETTE
		"autumn": palette = AUTUMN_PALETTE
		"young": palette = YOUNG_PALETTE
		"old": palette = OLD_PALETTE
	return Color(str(palette[index]))

static func source(family: String) -> Dictionary:
	if sources.has(family):
		return sources[family]
	if family in Hybrid.VARIANTS:
		sources[family] = Hybrid.source(family)
		return sources[family]
	assert(family in FAMILIES)
	var data: Dictionary
	match family:
		"pine": data = Pine.read_source()
		"autumn": data = Autumn.read_source()
		"young": data = Young.read_source()
		"old": data = Old.read_source()
		_: data = Oak.read_source()
	var wood := Models.new()
	var leaves := Models.new()
	wood.unit = Models.V2_MODEL_UNIT
	leaves.unit = Models.V2_MODEL_UNIT
	for part: Dictionary in data["parts"]:
		var builder: TamuVoxelModels = leaves if part["kind"] == "foliage" else wood
		for row: Array in part["cells"]:
			var p := Vector3i(int(row[0]), int(row[1]), int(row[2]))
			builder.cells[p] = world_color(family, int(row[3]))
	var wm := wood.bake()
	var lm := leaves.bake()
	if bark == null:
		bark = ShaderMaterial.new()
		bark.shader = preload("res://voxel3d/voxel_tree_bark.gdshader")
		bark.set_shader_parameter("bark_detail", preload("res://voxel3d/bark_detail.png"))
	wm.surface_set_material(0, bark)
	var full := ArrayMesh.new()
	for mesh: ArrayMesh in [wm, lm]:
		full.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(0))
		full.surface_set_material(full.get_surface_count() - 1, mesh.surface_get_material(0))
	sources[family] = {"wood": wm, "foliage": lm, "full": full}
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

## Project all corners of the source bounds to fit a square, padded capture.
static func frame(mesh: Mesh, direction: Vector3) -> Dictionary:
	var bounds := mesh.get_aabb()
	var center := bounds.get_center()
	var basis := Basis.looking_at(-direction.normalized(), Vector3.UP)
	var half := 0.0
	for i: int in range(8):
		var p := basis.inverse() * (bounds.get_endpoint(i) - center)
		half = maxf(half, maxf(absf(p.x), absf(p.y)))
	return {"center": center, "basis": basis, "span": half * 2.24}

static func capture(host: Node, mesh: Mesh, direction: Vector3, light_basis: Basis, is_shadow: bool) -> Dictionary:
	var fit := frame(mesh, direction)
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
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
	if used.size.x < 20 or used.size.y < 20 or used.position.x <= 0 or used.position.y <= 0 or used.end.x >= SIZE or used.end.y >= SIZE:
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
		var mesh: Mesh = source(family)["full"]
		var pair: Dictionary = {}
		for kind: String in ["color","shadow"]:
			var path := "res://voxel3d/baked/"+family+"-"+kind+".res"
			if not ResourceLoader.exists(path):
				return false
			# Load CPU-side baked pixels directly; avoid GPU readback on mobile.
			var img := load(path) as Image
			if img == null or img.is_empty() or img.get_width()!=SIZE or img.get_height()!=SIZE:
				return false
			var tex := ImageTexture.create_from_image(img)
			var used := img.get_used_rect()
			if used.size.x<20 or used.size.y<20 or used.position.x<=0 or used.position.y<=0 or used.end.x>=SIZE or used.end.y>=SIZE:
				return false
			var fit := frame(mesh, VIEW_DIR if kind=="color" else light_basis.z)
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
		var mesh: Mesh = source(family)["full"]
		var color := await capture(host, mesh, VIEW_DIR, light_basis, false)
		var shadow := await capture(host, mesh, light_basis.z, light_basis, true)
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
