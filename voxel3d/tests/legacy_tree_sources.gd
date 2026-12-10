extends RefCounted
## Retired voxel tree source fixtures. Tests only; never packaged or used by the world.
const Models = preload("res://voxel3d/models.gd")
const Pine = preload("res://voxel3d/tests/a01_pine.gd")
const Oak = preload("res://voxel3d/tests/a02_oak.gd")
const Autumn = preload("res://voxel3d/tests/a03_autumn.gd")
const Young = preload("res://voxel3d/tests/a04_young.gd")
const Old = preload("res://voxel3d/tests/a05_old_tree.gd")
const FAMILIES := ["pine","oak","autumn","young","old"]
const VIEW_DIR := Vector3(17, 16.9, 17)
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
static var sources: Dictionary = {}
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

