extends RefCounted
## User-approved A02 compact full V01 voxel source adapter. Not wired into existing runtime.
const Models = preload("res://voxel3d/models.gd")
const SOURCE := "res://voxel3d/tests/A02_oak.json"

static func read_source() -> Dictionary:
	var file := FileAccess.open(SOURCE, FileAccess.READ)
	assert(file != null, "Missing A02 source")
	var data: Dictionary = JSON.parse_string(file.get_as_text())
	assert(is_equal_approx(float(data["unit_m"]), Models.V2_MODEL_UNIT))
	return data

static func cell(row: Array) -> Vector3i:
	return Vector3i(int(row[0]), int(row[1]), int(row[2]))

## Single greedy mesh for static rendering / impostor baking.
static func make_mesh(with_foliage: bool = true, excluded: Array[String] = []) -> ArrayMesh:
	var data := read_source()
	var builder := Models.new()
	builder.unit = Models.V2_MODEL_UNIT
	var palette: Array = data["palette"]
	for part: Dictionary in data["parts"]:
		if str(part["id"]) in excluded or (not with_foliage and part["kind"] == "foliage"):
			continue
		for row: Array in part["cells"]:
			var p := cell(row)
			assert(p.y >= 0 and not builder.cells.has(p))
			builder.cells[p] = Color(str(palette[int(row[3])]))
	return builder.bake()

## Each node has an independent pivot. Removing a branch removes its attached crown.
## A single branch or any leaf cluster can also be reused in a different scene.
static func make_parts() -> Node3D:
	var data := read_source()
	var root := Node3D.new()
	root.name = "A02_Oak"
	var palette: Array = data["palette"]
	var nodes: Dictionary = {}
	var pivots: Dictionary = {}
	for part: Dictionary in data["parts"]:
		var id := str(part["id"])
		var p := cell(part["pivot_cell"])
		var parent_id := str(part["parent"]) if part["parent"] != null else ""
		var parent_node: Node3D = nodes.get(parent_id, root)
		var parent_pivot: Vector3i = pivots.get(parent_id, Vector3i.ZERO)
		var node := MeshInstance3D.new()
		node.name = id
		node.position = Vector3(p - parent_pivot) * Models.V2_MODEL_UNIT
		var builder := Models.new()
		builder.unit = Models.V2_MODEL_UNIT
		for row: Array in part["cells"]:
			builder.cells[cell(row) - p] = Color(str(palette[int(row[3])]))
		node.mesh = builder.bake()
		parent_node.add_child(node)
		nodes[id] = node
		pivots[id] = p
	return root
