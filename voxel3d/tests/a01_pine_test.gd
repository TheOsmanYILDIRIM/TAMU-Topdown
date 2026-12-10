extends SceneTree
const Pine = preload("res://voxel3d/tests/a01_pine.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("PASS: ", label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	check(FileAccess.get_sha256(Pine.SOURCE) == "5fab5fb8317af0863d9d9da09e3611274c38e10a54120a43d416c6a8f3ea6ff9", "approved source bytes")
	var d := Pine.read_source()
	check(is_equal_approx(float(d["unit_m"]), 0.05), "5 cm grid")
	var occupied: Dictionary = {}
	var ids: Dictionary = {}
	var wood := 0
	var foliage := 0
	var valid := true
	for part: Dictionary in d["parts"]:
		var id := str(part["id"])
		if ids.has(id) or (part["parent"] != null and not ids.has(str(part["parent"]))):
			valid = false
		ids[id] = true
		for row: Array in part["cells"]:
			var p := Pine.cell(row)
			if occupied.has(p) or p.y < 0 or int(row[3]) < 0 or int(row[3]) >= d["palette"].size():
				valid = false
			occupied[p] = id
			if part["kind"] == "wood":
				wood += 1
			else:
				foliage += 1
	check(valid and ids.size() == 25 and occupied.size() == 6432 and wood == 1370 and foliage == 5062, "unique cells and ordered part ownership")
	var mesh := Pine.make_mesh()
	var bare := Pine.make_mesh(false)
	var bounds := mesh.get_aabb()
	check(mesh.get_surface_count() == 1 and mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() > 0, "merged greedy mesh")
	check(bounds.position.is_equal_approx(Vector3(-1.075, 0, -1.075)) and bounds.end.is_equal_approx(Vector3(1.175, 3.95, 0.925)), "approved metre bounds")
	check(bare.get_surface_count() == 1 and bare.get_aabb().size.y < bounds.size.y, "independent leafless mesh")
	var parts := Pine.make_parts()
	var trunk := parts.get_node_or_null("trunk")
	check(trunk != null and parts.find_children("*", "MeshInstance3D", true, false).size() == 25, "25 independent mesh nodes")
	if trunk != null:
		check(trunk.get_node_or_null("branch_01/foliage_01") != null, "branch foliage hierarchy")
	parts.free()
	print("A01_PINE_TEST_FAILURES=", failures)
	quit(1 if failures else 0)
