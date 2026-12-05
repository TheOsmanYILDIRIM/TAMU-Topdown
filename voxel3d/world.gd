extends Node3D
const Generator = preload("res://voxel3d/terrain.gd")
const LIMIT := 32
var generator: Generator
var terrain: VoxelTerrain
var tool: VoxelTool
var viewer: VoxelViewer
var grid := AStar2D.new()
var occupied: Dictionary = {}
var reserved: Dictionary = {}
var heights: Dictionary = {}
var objects: Dictionary = {}
var roofs: Dictionary = {}
var objects_root: Node3D
var player_cell := Vector2i.ZERO
var cave := false
var seed_value := 20261205
var water: MeshInstance3D

func setup(seed_number: int, is_cave: bool, delta: Dictionary) -> void:
	seed_value = seed_number
	cave = is_cave
	heights = delta.duplicate(true)
	generator = Generator.new()
	generator.configure(seed_number, cave, heights)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	var library := VoxelBlockyLibrary.new()
	library.add_model(VoxelBlockyModelEmpty.new())
	for color: Color in [Color("#78a34f"), Color("#876044"), Color("#737977"), Color("#c6b27d"), Color("#50536a"), Color("#537d47")]:
		var model := VoxelBlockyModelCube.new()
		model.color = color
		model.set_material_override(0, material)
		library.add_model(model)
	library.bake()
	var mesher := VoxelMesherBlocky.new()
	mesher.library = library
	terrain = VoxelTerrain.new()
	terrain.bounds = AABB(Vector3(-32,-16,-32), Vector3(64,32,64))
	terrain.max_view_distance = 96
	terrain.generator = generator
	terrain.mesher = mesher
	terrain.stream = VoxelStreamMemory.new()
	terrain.generate_collisions = true
	terrain.collision_layer = 1
	add_child(terrain)
	tool = terrain.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_TYPE
	viewer = VoxelViewer.new()
	viewer.view_distance = 90
	add_child(viewer)
	viewer.position = Vector3(0, 6, 0)
	objects_root = Node3D.new()
	add_child(objects_root)
	if not cave:
		water = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(62, 62)
		water.mesh = plane
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.16, 0.43, 0.56, 0.62)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.4
		water.material_override = mat
		water.position = Vector3(0, 1.12, 0)
		add_child(water)

func height_at(p: Vector2i) -> int:
	return int(heights.get(Generator.key(p), generator.base_height(p)))

func inside(p: Vector2i) -> bool:
	return generator.inside(p) and (not cave or (absi(p.x) <= 27 and absi(p.y) <= 27))

func center(p: Vector2i) -> Vector3:
	return Vector3(p.x + 0.5, height_at(p), p.y + 0.5)

func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x), floori(p.z))

func id_at(p: Vector2i) -> int:
	return (p.y + LIMIT) * 64 + p.x + LIMIT

func dry(p: Vector2i) -> bool:
	return cave or height_at(p) > 1

func passable(p: Vector2i) -> bool:
	return inside(p) and not occupied.has(p)

func rebuild_navigation() -> void:
	grid.clear()
	for z: int in range(-31, 32):
		for x: int in range(-31, 32):
			var p := Vector2i(x, z)
			if passable(p):
				grid.add_point(id_at(p), Vector2(p))
	for z: int in range(-31, 32):
		for x: int in range(-31, 32):
			var p := Vector2i(x, z)
			if not passable(p):
				continue
			for offset: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				var q := p + offset
				if passable(q) and absi(height_at(q) - height_at(p)) <= 1:
					grid.connect_points(id_at(p), id_at(q))

func path(from: Vector2i, to: Vector2i) -> PackedVector2Array:
	if not passable(from) or not passable(to):
		return PackedVector2Array()
	if not grid.has_point(id_at(from)) or not grid.has_point(id_at(to)):
		return PackedVector2Array()
	return grid.get_point_path(id_at(from), id_at(to))

func adjacent_path(from: Vector2i, to: Vector2i) -> PackedVector2Array:
	var best := PackedVector2Array()
	for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var candidate := path(from, to + offset)
		if not candidate.is_empty() and (best.is_empty() or candidate.size() < best.size()):
			best = candidate
	return best

func edit(p: Vector2i, amount: int) -> bool:
	if not passable(p) or reserved.has(p) or p == player_cell or cave or absi(amount) != 1:
		return false
	var before := height_at(p)
	var after := before + amount
	if after < maxi(1, generator.base_height(p) - 1) or after > mini(5, generator.base_height(p) + 1):
		return false
	var box := AABB(Vector3(p.x, 0, p.y), Vector3(1, 6, 1))
	if not tool.is_area_editable(box):
		return false
	# Update every layer so the newly exposed surface has the right material.
	for layer: int in range(0, 5):
		tool.set_voxel(Vector3i(p.x, layer, p.y), generator.type_at(p, layer, after))
	heights[Generator.key(p)] = after
	rebuild_navigation()
	return true

func solid_box(parent: Node3D, size: Vector3, offset: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	node.material_override = mat
	node.position = offset
	parent.add_child(node)
	return node

func spawn_object(id: String, kind: String, p: Vector2i, block: bool = true) -> StaticBody3D:
	var root := StaticBody3D.new()
	root.collision_layer = 2
	root.collision_mask = 0
	root.set_meta("id", id)
	root.set_meta("kind", kind)
	root.set_meta("cell", p)
	objects_root.add_child(root)
	root.position = center(p)
	var pick := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 2.0 if kind == "tree" else 1.0, 0.9)
	pick.shape = shape
	pick.position.y = shape.size.y * 0.5
	root.add_child(pick)
	match kind:
		"tree":
			solid_box(root, Vector3(0.27, 1.8, 0.27), Vector3(0, 0.9, 0), Color("#795035"))
			solid_box(root, Vector3(1.6, 1.55, 1.6), Vector3(0, 2.1, 0), Color("#3e703c"))
		"stone":
			solid_box(root, Vector3(0.8, 0.65, 0.8), Vector3(0, 0.325, 0), Color("#929995"))
		"berry":
			solid_box(root, Vector3(0.7, 0.55, 0.7), Vector3(0, 0.275, 0), Color("#9b4359"))
		"chest":
			solid_box(root, Vector3(0.9, 0.65, 0.7), Vector3(0, 0.325, 0), Color("#a46c35"))
		"portal":
			solid_box(root, Vector3(0.9, 1.2, 0.9), Vector3(0, 0.6, 0), Color("#544183"))
		"bench":
			solid_box(root, Vector3(0.9, 0.14, 0.7), Vector3(0, 0.8, 0), Color("#bc8950"))
			for x: float in [-0.3, 0.3]:
				for z: float in [-0.22, 0.22]:
					solid_box(root, Vector3(0.12, 0.75, 0.12), Vector3(x, 0.375, z), Color("#765234"))
		_:
			solid_box(root, Vector3(0.7, 1.1, 0.7), Vector3(0, 0.55, 0), Color("#b04b48"))
	objects[id] = root
	if block:
		occupied[p] = id
	return root

func remove_object(id: String) -> void:
	var body: Node3D = objects.get(id)
	if body == null:
		return
	var p: Vector2i = body.get_meta("cell")
	if occupied.get(p) == id:
		occupied.erase(p)
	objects.erase(id)
	body.queue_free()
	rebuild_navigation()

func placement_ok(p: Vector2i, kind: String) -> bool:
	var extent := 1 if kind == "cabin" else 0
	for z: int in range(-extent, extent + 1):
		for x: int in range(-extent, extent + 1):
			var q := p + Vector2i(x, z)
			if not passable(q) or reserved.has(q) or q == player_cell or not dry(q) or height_at(q) != height_at(p):
				return false
			for value: Variant in objects.values():
				if value.get_meta("cell") == q:
					return false
	return true

func add_structure(id: String, kind: String, p: Vector2i, rotation_steps: int) -> void:
	if kind == "bench":
		reserved[p] = id
		var bench := spawn_object(id, "bench", p)
		bench.rotation.y = rotation_steps * PI * 0.5
	else:
		var root := Node3D.new()
		for a: int in range(-1,2):
			for b: int in range(-1,2):
				reserved[p+Vector2i(a,b)] = id
		objects_root.add_child(root)
		root.position = center(p)
		root.rotation.y = rotation_steps * PI * 0.5
		var roof := solid_box(root, Vector3(3.2, 0.25, 3.2), Vector3(0, 2.2, 0), Color("#594636"))
		roofs[id] = {"node":roof, "center":p}
		solid_box(root, Vector3(3, 0.08, 3), Vector3(0, 0.04, 0), Color("#b18a5d"))
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				if (x == 0 and z == 0) or (x == 0 and z == 1):
					continue
				var local := Vector2i(x, z)
				for i: int in range(rotation_steps):
					local = Vector2i(local.y, -local.x)
				occupied[p + local] = id
				solid_box(root, Vector3(0.9, 2.0, 0.9), Vector3(x, 1.0, z), Color("#a57a4e"))
	rebuild_navigation()

func update_roofs(p: Vector2i) -> void:
	for value: Variant in roofs.values():
		var q: Vector2i = value["center"]
		value["node"].visible = absi(p.x-q.x) > 1 or absi(p.y-q.y) > 1
