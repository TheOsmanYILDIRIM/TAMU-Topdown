extends RefCounted
## One region-owned scheduler. Providers retain authoritative gameplay records.
## No parallel HP/save state, no independent per-mob process, no catch-up loops.
const C = preload("res://voxel3d/mob_config.gd")
var sources: Array[Dictionary] = []
var records: Dictionary = {}
var profiles: Dictionary = {}
var slots: Dictionary = {}
var buckets: Dictionary = {}
var object_buckets: Dictionary = {}
var actor_cell_buckets: Dictionary = {}
var object_revision := -1
var registered_count := -1
var static_index_builds := 0
var render_focus := Vector3.ZERO
var edge_cache: Dictionary = {}
var flat_cache: Dictionary = {}
var granted: Dictionary = {}
var render_granted: Dictionary = {}
var cursor := 0
var render_cursor := 0
var now := 0.0
var render_now := 0.0
var focus := Vector3.ZERO
var paths := 0
var decisions := 0
var pose_updates := 0
var visible_count := 0
var hidden_count := 0
var total_decisions := 0
var total_paths := 0
var peak_decisions := 0
var peak_poses := 0
var object_count := -1
var cache_revision := -1
var cache_object_revision := -1
var initialized := false
var sense_due: Dictionary = {}

func register_source(actors: Dictionary,profile: String,category: String,pose_managed: bool=true,tick: Callable=Callable(),draw: Callable=Callable(),threats: Callable=Callable(),hurt: Callable=Callable()) -> void:
	sources.append({"actors":actors,"profile":profile,"category":category,"pose":pose_managed,"tick":tick,"draw":draw,"threats":threats,"hurt":hurt})
	object_revision=-1

# The same provider contract is used by all species. Tick returns player damage,
# drawing never mutates health, and only the shared hunter owns corpse contests.
func simulate(dt: float,at: Vector3,health: float) -> float:
	var remaining := health
	var threats: Dictionary={}
	var defend := Callable()
	for source: Dictionary in sources:
		var tick: Callable=source["tick"]
		if not tick.is_valid(): continue
		remaining=maxf(0.0,remaining-float(tick.call(dt,at,remaining,threats,defend)))
		var sense: Callable=source["threats"]
		if sense.is_valid(): threats.merge(sense.call(),true)
		var hurt: Callable=source["hurt"]
		if hurt.is_valid(): defend=hurt
	return remaining

func render(dt: float,alpha: float,paused: bool) -> void:
	for source: Dictionary in sources:
		var draw: Callable=source["draw"]
		if draw.is_valid(): draw.call(dt,alpha,paused)

func spatial_key(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x/C.SPATIAL_METRES),floori(at.z/C.SPATIAL_METRES))

func object_key(p: Vector2i) -> Vector2i:
	return Vector2i(floori(float(p.x)/C.OBJECT_BUCKET_CELLS),floori(float(p.y)/C.OBJECT_BUCKET_CELLS))

func distance_sq(a: Vector3,b: Vector3) -> float:
	return Vector2(a.x-b.x,a.z-b.z).length_squared()

func interval(id: String) -> float:
	var a: Dictionary=records[id]
	var base := C.HUNT_DECISION if profiles[id]["profile"]=="hunter" else C.HERB_DECISION
	if str(a.get("mode",a.get("state",""))) in C.ACTIVE_STATES: return base
	var body: Node3D=a["body"]
	var d := distance_sq(body.position,focus)
	if d>C.MID_DISTANCE*C.MID_DISTANCE: return maxf(base,C.FAR_DECISION_INTERVAL)
	if d>C.NEAR_DISTANCE*C.NEAR_DISTANCE: return maxf(base,C.MID_DECISION_INTERVAL)
	return base

func begin_step(dt: float,at: Vector3) -> void:
	now+=maxf(dt,0.0); focus=at; initialized=true
	paths=0; decisions=0; granted.clear(); records.clear(); profiles.clear(); buckets.clear()
	actor_cell_buckets.clear()
	for source: Dictionary in sources:
		var actors: Dictionary=source["actors"]
		for key: Variant in actors:
			var id := str(key); var a: Dictionary=actors[key]
			var value: Variant=a.get("body")
			if not is_instance_valid(value): continue
			var body: Node3D=value
			if records.has(id):
				push_error("Duplicate mob ID: "+id); continue
			records[id]=a; profiles[id]=source
			if not slots.has(id):
				slots[id]={"due":now,"pose_due":render_now,"pose_last":render_now,"drawn":true,"wake":false}
			if float(a.get("health",0.0))<=0.0: continue
			var cell: Vector2i=body.get_meta("cell",Vector2i(999,999))
			var ck := object_key(cell)
			if not actor_cell_buckets.has(ck): actor_cell_buckets[ck]=[]
			actor_cell_buckets[ck].append(id)
			var k := spatial_key(body.position)
			if not buckets.has(k): buckets[k]=[]
			buckets[k].append(id)
	for id: Variant in slots.keys():
		if not records.has(id): slots.erase(id)
	var keys := records.keys(); var n := keys.size()
	if n==0: cursor=0; return
	cursor=posmod(cursor,n)
	var scanned := 0
	while scanned<n and granted.size()<C.DECISIONS_PER_TICK:
		var id: String=keys[cursor]
		cursor=(cursor+1)%n; scanned+=1
		var a: Dictionary=records[id]
		if float(a.get("health",0.0))<=0.0 or profiles[id]["profile"]=="enemy": continue
		if now+0.000001<float(slots[id]["due"]): continue
		if profiles[id]["profile"]!="hunter" and (a.get("target")!=a.get("cell") or not a.get("route",[]).is_empty()): continue
		granted[id]=true

func take_decision(id: String) -> bool:
	if not granted.has(id): return false
	granted.erase(id)
	if not records.has(id) or float(records[id].get("health",0.0))<=0.0: return false
	slots[id]["due"]=now+interval(id)
	decisions+=1; total_decisions+=1; peak_decisions=maxi(peak_decisions,decisions)
	return true

func take_sense(key: String,period: float=C.HERD_SENSE) -> bool:
	if now+0.000001<float(sense_due.get(key,0.0)): return false
	sense_due[key]=now+period
	return true

func take_path() -> bool:
	if paths>=C.PATH_REQUESTS_PER_TICK: return false
	paths+=1; total_paths+=1
	return true

# Index built once per physics step. Exact current positions are checked after
# bucket lookup; padding covers one bounded movement edge during this step.
func nearby_ids(at: Vector3,radius: float,category: String) -> Array[String]:
	var result: Array[String]=[]
	var lo := spatial_key(at-Vector3.ONE*(radius+0.8)); var hi := spatial_key(at+Vector3.ONE*(radius+0.8))
	for z: int in range(lo.y,hi.y+1):
		for x: int in range(lo.x,hi.x+1):
			for id: String in buckets.get(Vector2i(x,z),[]):
				var a: Dictionary=records[id]
				if profiles[id]["category"]!=category or float(a.get("health",0.0))<=0.0: continue
				var body: Node3D=a["body"]
				if is_instance_valid(body) and distance_sq(at,body.position)<=radius*radius: result.append(id)
	return result

# Static resources are indexed only on world mutation, dynamic actors once
# per physics step. Exact current cell and reserved hunt edge are read on query.
func object_near(world: Node,p: Vector2i,radius: int,except: String) -> bool:
	var objects: Dictionary=world.objects
	if object_revision!=int(world.object_revision) or object_count!=objects.size() or registered_count!=records.size():
		object_buckets.clear(); object_count=objects.size(); object_revision=int(world.object_revision); registered_count=records.size(); static_index_builds+=1
		for key: Variant in objects:
			var id := str(key)
			if records.has(id): continue
			var value: Variant=objects[key]
			if not is_instance_valid(value): continue
			var body: Node3D=value
			var cell: Vector2i=body.get_meta("cell",Vector2i(999,999))
			var k := object_key(cell)
			if not object_buckets.has(k): object_buckets[k]=[]
			object_buckets[k].append(id)
	var padding := radius+2
	var lo := object_key(p-Vector2i.ONE*padding); var hi := object_key(p+Vector2i.ONE*padding)
	for z: int in range(lo.y,hi.y+1):
		for x: int in range(lo.x,hi.x+1):
			var k := Vector2i(x,z)
			if bucket_hit(object_buckets.get(k,[]),objects,p,radius,except): return true
			if bucket_hit(actor_cell_buckets.get(k,[]),objects,p,radius,except): return true
	return false

func bucket_hit(ids: Array,objects: Dictionary,p: Vector2i,radius: int,except: String) -> bool:
	for id: String in ids:
		if id==except: continue
		var value: Variant=objects.get(id)
		if not is_instance_valid(value): continue
		var body: Node3D=value
		var q: Vector2i=body.get_meta("cell",Vector2i(999,999))
		if maxi(absi(p.x-q.x),absi(p.y-q.y))<=radius: return true
		q=body.get_meta("hunt_edge",Vector2i(999,999))
		if maxi(absi(p.x-q.x),absi(p.y-q.y))<=radius: return true
	return false

func sync_revision(world: Node) -> void:
	if cache_revision!=int(world.nav_revision) or cache_object_revision!=int(world.object_revision):
		cache_revision=int(world.nav_revision); cache_object_revision=int(world.object_revision)
		edge_cache.clear(); flat_cache.clear()

func travel(world: Node,a: Vector2i,b: Vector2i) -> bool:
	sync_revision(world)
	var k := Vector4i(a.x,a.y,b.x,b.y)
	if not edge_cache.has(k):
		if edge_cache.size()>=C.EDGE_CACHE_LIMIT: edge_cache.clear()
		edge_cache[k]=world.can_travel(a,b)
	return bool(edge_cache[k])

func flat(world: Node,p: Vector2i) -> bool:
	sync_revision(world)
	if not flat_cache.has(p):
		if flat_cache.size()>=C.FLAT_CACHE_LIMIT: flat_cache.clear()
		flat_cache[p]=world.flat_patch(p)
	return bool(flat_cache[p])

# Rendering has its own clock and fair global budget. Physics and combat
# never depend on visibility or the number of pose updates.
func begin_render(dt: float,at: Vector3) -> void:
	render_now+=maxf(dt,0.0); render_focus=at; render_granted.clear(); pose_updates=0; visible_count=0; hidden_count=0
	var keys := records.keys(); var n := keys.size()
	if n==0: render_cursor=0; return
	for id: String in keys:
		var a: Dictionary=records[id]; var value: Variant=a["body"]
		if not is_instance_valid(value): continue
		var body: Node3D=value
		var slot: Dictionary=slots[id]; var d := distance_sq(at,body.position)
		var cutoff := C.HIDE_DISTANCE if bool(slot["drawn"]) else C.SHOW_DISTANCE
		var drawn := d<=cutoff*cutoff
		if drawn and not bool(slot["drawn"]):
			slot["wake"]=true; slot["pose_due"]=render_now; slot["pose_last"]=render_now-dt
		slot["drawn"]=drawn
		if drawn: visible_count+=1
		else: hidden_count+=1
		if not drawn and float(a.get("health",0.0))>0.0:
			slot["pose_last"]=render_now
	render_cursor=posmod(render_cursor,n)
	var scanned := 0
	while scanned<n and render_granted.size()<C.POSES_PER_FRAME:
		var id: String=keys[render_cursor]; render_cursor=(render_cursor+1)%n; scanned+=1
		var a: Dictionary=records[id]; var slot: Dictionary=slots[id]
		if not bool(profiles[id]["pose"]) or bool(a.get("visual_done",false)): continue
		if not bool(slot["drawn"]) and float(a.get("health",0.0))>0.0: continue
		if render_now+0.000001<float(slot["pose_due"]): continue
		render_granted[id]=true

func drawn(id: String) -> bool:
	return bool(slots[id]["drawn"]) if slots.has(id) else true

func consume_wake(id: String) -> bool:
	if not slots.has(id) or not bool(slots[id]["wake"]): return false
	slots[id]["wake"]=false
	return true

func pose_delta(id: String,dt: float,at: Vector3) -> float:
	if not slots.has(id): return dt
	if not render_granted.has(id): return 0.0
	render_granted.erase(id)
	var slot: Dictionary=slots[id]
	var elapsed := clampf(render_now-float(slot["pose_last"]),0.0,C.MAX_POSE_DT)
	slot["pose_last"]=render_now
	var d := distance_sq(at,render_focus)
	var period := 0.0 if d<=C.NEAR_DISTANCE*C.NEAR_DISTANCE else (C.MID_POSE_INTERVAL if d<=C.MID_DISTANCE*C.MID_DISTANCE else C.FAR_POSE_INTERVAL)
	slot["pose_due"]=render_now+period
	pose_updates+=1; peak_poses=maxi(peak_poses,pose_updates)
	return elapsed

func metrics() -> Dictionary:
	return {"actors":records.size(),"visible":visible_count,"hidden":hidden_count,"decisions":decisions,"paths":paths,"poses":pose_updates,"total_decisions":total_decisions,"total_paths":total_paths,"peak_decisions":peak_decisions,"peak_poses":peak_poses,"static_index_builds":static_index_builds}

# One contact list for vegetation and future local environmental reactions.
func contact_positions() -> Dictionary:
	var result: Dictionary={}
	for id: String in records:
		var a: Dictionary=records[id]
		if float(a.get("health",0.0))<=0.0 or not drawn(id): continue
		var body: Variant=a.get("body")
		if not is_instance_valid(body): continue
		var visual: Variant=a.get("visual")
		result[id]=visual.global_position if is_instance_valid(visual) else body.global_position
	return result
