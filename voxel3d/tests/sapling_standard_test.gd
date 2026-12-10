extends SceneTree
const H = preload("res://voxel3d/hybrid_oak.gd")
const T = preload("res://voxel3d/voxel_trees.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: ",label)
	else:
		failures+=1
		push_error("FAIL: "+label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	for species: String in ["oak","pine","willow","birch"]:
		for variant: int in range(1,6):
			var key := "%s_%02d_age0" % [species,variant]
			var d := H.read_source(key)
			var source := H.source(key)
			var mesh: ArrayMesh = source["full"]
			var box := mesh.get_aabb()
			var width := maxf(box.size.x,box.size.z)
			check(box.size.y>=1.0999 and box.size.y<=1.4001 and width>=0.3999 and width<=0.7001 and is_zero_approx(box.position.y),key+" shared physical sapling envelope")
			var by_height: Dictionary = {}
			var owners: Dictionary = {}
			var ids: Dictionary = {}
			var valid := true
			for part: Dictionary in d.wood_parts:
				ids[part.id]=part
				var cells: Dictionary = {}
				var pivot := Vector3i(int(part.pivot[0]),int(part.pivot[1]),int(part.pivot[2]))
				for row: Array in part.cells:
					var c := Vector3i(int(row[0]),int(row[1]),int(row[2]))
					if owners.has(c): valid=false
					owners[c]=part.id
					cells[c]=true
					if part.id=="trunk":
						if not by_height.has(c.z): by_height[c.z]=Rect2i(Vector2i(c.x,c.y),Vector2i.ONE)
						else:
							var rect: Rect2i = by_height[c.z]
							by_height[c.z]=rect.merge(Rect2i(Vector2i(c.x,c.y),Vector2i.ONE))
				if not cells.has(pivot): valid=false
				var pending: Array[Vector3i] = [pivot]
				var seen: Dictionary = {pivot:true}
				while not pending.is_empty():
					var c: Vector3i = pending.pop_back()
					for direction: Vector3i in H.FACE_DIRS:
						var next := c+direction
						if cells.has(next) and not seen.has(next):
							seen[next]=true
							pending.append(next)
				if seen.size()!=cells.size(): valid=false
			for rect: Rect2i in by_height.values():
				if rect.size.x<1 or rect.size.x>2 or rect.size.y<1 or rect.size.y>2: valid=false
			for part: Dictionary in d.wood_parts:
				if part.parent==null: continue
				var contact := false
				for row: Array in part.cells:
					var c := Vector3i(int(row[0]),int(row[1]),int(row[2]))
					for direction: Vector3i in H.FACE_DIRS:
						if owners.get(c+direction)==part.parent: contact=true
				if not contact or not ids.has(part.parent): valid=false
			for row: Array in d.wood_voxels:
				if not owners.has(Vector3i(int(row[0]),int(row[1]),int(row[2]))): valid=false
			for leaf: Dictionary in d.leaf_clusters:
				var anchor := H.v3(leaf.anchor_m)/H.UNIT
				var cell := Vector3i(floori(anchor.x),floori(anchor.y),floori(anchor.z))
				if leaf.planes!=2 or owners.get(cell)!=leaf.parent: valid=false
			check(valid and owners.size()==d.wood_voxels.size() and d.wood_parts.size()<=7 and d.leaf_clusters.size()<=7,key+" 5–10cm stem, connected parts and sparse anchored cards")
			var kept := T.fallen_cells(key)
			var trunk_preserved := true
			for row: Array in ids["trunk"].cells:
				if not kept.has(Vector3i(int(row[0]),int(row[1]),int(row[2]))): trunk_preserved=false
			check(trunk_preserved and not T.branch_data(key,0).is_empty() and not T.branch_data(key,1).is_empty(),key+" fallen trunk and both collectible branch styles remain valid")
			print("TAMU_SAPLING_SIZE ",key," height=",box.size.y," width=",width)
			H.cache.erase(key)
	print("TAMU_SAPLING_STANDARD_FAILURES=",failures)
	quit(1 if failures else 0)
