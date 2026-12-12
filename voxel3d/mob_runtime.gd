extends RefCounted
## One region-owned scheduler. Providers retain authoritative gameplay records.
## No parallel HP/save state, no independent per-mob process, no catch-up loops.
const C = preload("res://voxel3d/mob_config.gd")
const Step = preload("res://voxel3d/mob_step.gd")
var sources: Array[Dictionary] = []
var records: Dictionary = {}
var profiles: Dictionary = {}
# Dense scheduler components; records still own HP, position and save state.
var slots: Dictionary = {}
var ids: Array[String] = []
var due := PackedFloat64Array()
var pose_due := PackedFloat64Array()
var pose_last := PackedFloat64Array()
var drawn_flags := PackedByteArray()
var wake_flags := PackedByteArray()
var coarse_flags := PackedByteArray()
var coarse_accum := PackedFloat64Array()
var urgent_flags := PackedByteArray()
var group_cache: Dictionary = {}
var threat_cells: Dictionary = {}
var active_threat_ids: Dictionary = {}
var ai_usec := 0
var pose_usec := 0
var ai_start := 0
var pose_start := 0
var ai_quota := C.DECISIONS_PER_TICK
var pose_quota := C.POSES_PER_FRAME
var frame_ema := 1.0/60.0
var adapt_elapsed := 0.0
var coarse_count := 0
var coarse_steps := 0
var full_steps := 0
var frustum_planes: Array[Plane] = []
var frustum_inside := Vector3.ZERO
var frustum_rejected := 0
var buckets: Dictionary = {}
var object_buckets: Dictionary = {}
var actor_cell_buckets: Dictionary = {}
var object_revision := -1
var registered_count := -1
var static_index_builds := 0
var render_focus := Vector3.ZERO
var edge_cache: Dictionary = {}
var flat_cache: Dictionary = {}
var terrain_site_cache: Dictionary = {}
var ledge_cache: Dictionary = {}
var stride_cache: Dictionary = {}
var traversal_cache: Dictionary = {}
var granted: Dictionary = {}
var render_granted: Dictionary = {}
var cursor := 0
var render_cursor := 0
var now := 0.0
var render_now := 0.0
var focus := Vector3.ZERO
# Native world enables the player-centered policy. Standalone coordinators
# can still exercise the original unbounded simulation in unit fixtures.
var windowed := false
var shared_budget: Dictionary={}
var render_offset := Vector3.ZERO

func simulation_band(at: Vector3) -> int:
	if not windowed: return 0
	var distance := distance_sq(at,focus)
	if distance<=C.SIM_NEAR*C.SIM_NEAR: return 0
	if distance<=C.SIM_FAR*C.SIM_FAR: return 1
	return 2

func simulation_allowed(id: String) -> bool:
	if not windowed or not records.has(id): return true
	var body: Variant=records[id].get("body")
	return is_instance_valid(body) and simulation_band(body.position)<2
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
var lifecycle_locked := false
var life_day := -1
var life_queue: Array[String]=[]
var life_cursor := 0
var life_updates := 0
var water_revision := -1
var water_scan := 0
var water_cursor := 0
var water_cells := PackedInt32Array()
var water_queue: Array[Vector2i]=[]
var water_work := 0
var water_peak_usec := 0

func water_index(p: Vector2i) -> int:
	return (p.y+C.S.NAV_HALF)*C.S.NAV_HALF*2+p.x+C.S.NAV_HALF

func water_distance(p: Vector2i) -> int:
	if water_cells.is_empty() or not C.S.valid_nav(p): return -1
	return water_cells[water_index(p)]

func water_ready() -> bool:
	return water_scan>=C.S.NAV_HALF*C.S.NAV_HALF*4 and water_cursor>=water_queue.size()

func advance_water_field(world: Node) -> void:
	if water_revision!=int(world.nav_revision):
		water_revision=world.nav_revision; water_scan=0; water_cursor=0
		water_cells.resize(C.S.NAV_HALF*C.S.NAV_HALF*4); water_cells.fill(-1)
		water_queue.clear()
	if water_ready(): return
	var started := Time.get_ticks_usec()
	var width := C.S.NAV_HALF*2
	for work: int in range(24):
		if Time.get_ticks_usec()-started>=180: break
		if water_scan<water_cells.size():
			var p := Vector2i(water_scan%width-C.S.NAV_HALF,water_scan/width-C.S.NAV_HALF)
			if not world.dry(p) and not world.lava_voxel(C.S.nav_sample(p)):
				water_cells[water_scan]=0; water_queue.append(p)
			water_scan+=1
		elif water_cursor<water_queue.size():
			var p: Vector2i=water_queue[water_cursor]; water_cursor+=1
			var distance := water_distance(p)+1
			for d: Vector2i in C.DIRECTIONS:
				var q := p+d
				if not C.S.valid_nav(q) or water_distance(q)>=0: continue
				water_cells[water_index(q)]=distance; water_queue.append(q)
		else: break
		water_work+=1
	water_peak_usec=maxi(water_peak_usec,Time.get_ticks_usec()-started)


func register_source(actors: Dictionary,profile: String,category: String,pose_managed: bool=true,tick: Callable=Callable(),draw: Callable=Callable(),threats: Callable=Callable(),hurt: Callable=Callable(),species: String="",owner: Node=null,group: String="") -> void:
	sources.append({"actors":actors,"profile":profile,"category":category,"pose":pose_managed,"tick":tick,"draw":draw,"threats":threats,"hurt":hurt,"species":species,"owner":owner,"group":group})
	object_revision=-1

# The same provider contract is used by all species. Tick returns player damage,
# drawing never mutates health, and only the shared hunter owns corpse contests.
func simulate(dt: float,at: Vector3,health: float) -> float:
	lifecycle_locked=true
	var remaining := health
	var threats: Dictionary={}
	var defend := Callable()
	for source: Dictionary in sources:
		var tick: Callable=source["tick"]
		if not tick.is_valid(): continue
		remaining=maxf(0.0,remaining-float(tick.call(dt,at,remaining,threats,defend)))
		var sense: Callable=source["threats"]
		if sense.is_valid():
			var fresh: Dictionary=sense.call()
			threats.merge(fresh,true)
			for id: String in fresh:
				var pos: Vector3=fresh[id]
				var key := spatial_key(pos)
				if threat_cells.get(id,Vector2i(999,999))!=key:
					signal_threat(pos)
					threat_cells[id]=key
		var hurt: Callable=source["hurt"]
		if hurt.is_valid(): defend=hurt
	for id: Variant in threat_cells.keys():
		if not threats.has(id): threat_cells.erase(id)
	lifecycle_locked=false
	# A single region-owned index, not a per-creature search. Only native
	# surface providers expose a World with these methods.
	for source: Dictionary in sources:
		if source["category"]!="prey": continue
		var owner: Variant=source.get("owner")
		if is_instance_valid(owner) and is_instance_valid(owner.get("world")):
			advance_water_field(owner.world)
			break
	return remaining

func render(dt: float,alpha: float,paused: bool) -> void:
	lifecycle_locked=true
	for source: Dictionary in sources:
		var draw: Callable=source["draw"]
		if draw.is_valid(): draw.call(dt,alpha,paused)
	lifecycle_locked=false

func spatial_key(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x/C.SPATIAL_METRES),floori(at.z/C.SPATIAL_METRES))

func object_key(p: Vector2i) -> Vector2i:
	return Vector2i(floori(float(p.x)/C.OBJECT_BUCKET_CELLS),floori(float(p.y)/C.OBJECT_BUCKET_CELLS))

func distance_sq(a: Vector3,b: Vector3) -> float:
	return Vector2(a.x-b.x,a.z-b.z).length_squared()

func interval(id: String) -> float:
	var a: Dictionary=records[id]
	var base := C.HUNT_DECISION if profiles[id]["profile"]=="hunter" else C.HERB_DECISION
	if str(a.get("mode",a.get("state",""))) in C.ACTIVE_STATES and (not windowed or simulation_band(a["body"].position)==0): return base
	var body: Node3D=a["body"]
	var d := distance_sq(body.position,focus)
	if windowed and d>C.SIM_NEAR*C.SIM_NEAR: return maxf(base,C.MID_DECISION_INTERVAL)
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
			if float(a.get("health",0.0))<=0.0: continue
			var cell: Vector2i=body.get_meta("cell",Vector2i(999,999))
			var ck := object_key(cell)
			if not actor_cell_buckets.has(ck): actor_cell_buckets[ck]=[]
			actor_cell_buckets[ck].append(id)
			if simulation_band(body.position)>=2: continue
			var k := spatial_key(body.position)
			if not buckets.has(k): buckets[k]=[]
			buckets[k].append(id)
	sync_components()
	ai_usec=0; ai_start=0; coarse_count=0; group_cache.clear()
	for id: Variant in active_threat_ids.keys():
		if float(active_threat_ids[id])<=now or not records.has(id): active_threat_ids.erase(id)
	var n := ids.size()
	if n==0: cursor=0; return
	# Top-K selection, no sorting/allocation per actor. Age eventually outranks
	# distance/state; cursor breaks equal scores fairly.
	var best_ids: Array[int]=[]
	var best_scores: Array[float]=[]
	for k: int in range(n):
		var i := (cursor+k)%n; var id := ids[i]
		var a: Dictionary=records[id]; var body: Node3D=a["body"]
		urgent_flags[i]=int(is_urgent(id,body.position))
		if float(a.get("health",0.0))<=0.0 or profiles[id]["profile"]=="enemy" or a.has("terrain_motion") or simulation_band(body.position)>=2: continue
		if now+0.000001<due[i]: continue
		if profiles[id]["profile"]!="hunter" and (a.get("target")!=a.get("cell") or not a.get("route",[]).is_empty()):
			# Only deer with an active local danger notification can spend a
			# decision while walking; same global Top-K limit applies.
			if str(body.get_meta("species_id",""))!="core:woodland_deer" or not active_threat_ids.has(id): continue
		var score := (now-due[i])*8.0+(0.65 if urgent_flags[i]!=0 else 0.0)
		var quota := mini(ai_quota,int(shared_budget.get("ai",ai_quota)))
		if quota>0: insert_candidate(best_ids,best_scores,i,score,quota)
	for i: int in best_ids: granted[ids[i]]=true
	cursor=(cursor+maxi(1,best_ids.size()))%n

func take_decision(id: String) -> bool:
	if not granted.has(id) or not simulation_allowed(id) or int(shared_budget.get("ai",1))<=0: return false
	granted.erase(id)
	if not records.has(id) or float(records[id].get("health",0.0))<=0.0: return false
	var i: int=slots[id]
	if decisions>0 and ai_usec>=C.AI_BUDGET_USEC and urgent_flags[i]==0: return false
	due[i]=now+interval(id)
	if shared_budget.has("ai"): shared_budget["ai"]-=1
	decisions+=1; total_decisions+=1; peak_decisions=maxi(peak_decisions,decisions)
	ai_start=Time.get_ticks_usec()
	return true

func finish_decision() -> void:
	if ai_start>0:
		ai_usec+=Time.get_ticks_usec()-ai_start; ai_start=0

func take_sense(key: String,period: float=C.HERD_SENSE) -> bool:
	if now+0.000001<float(sense_due.get(key,0.0)): return false
	sense_due[key]=now+period
	return true

func take_path() -> bool:
	if paths>=C.PATH_REQUESTS_PER_TICK or int(shared_budget.get("paths",1))<=0: return false
	if shared_budget.has("paths"): shared_budget["paths"]-=1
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
		terrain_site_cache.clear(); ledge_cache.clear(); stride_cache.clear(); traversal_cache.clear()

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
func begin_render(dt: float,at: Vector3,camera: Camera3D=null,offset: Vector3=Vector3.ZERO) -> void:
	render_offset=offset
	adapt(dt)
	render_now+=maxf(dt,0.0); render_focus=at; render_granted.clear(); pose_updates=0; visible_count=0; hidden_count=0
	pose_usec=0; pose_start=0; frustum_rejected=0; frustum_planes.clear()
	if is_instance_valid(camera) and camera.is_inside_tree():
		frustum_planes=camera.get_frustum()
		frustum_inside=camera.global_position-camera.global_basis.z*((camera.near+camera.far)*0.5)
	var n := ids.size()
	if n==0: render_cursor=0; return
	var best_ids: Array[int]=[]
	var best_scores: Array[float]=[]
	for k: int in range(n):
		var i := (render_cursor+k)%n; var id := ids[i]
		var a: Dictionary=records[id]; var value: Variant=a["body"]
		if not is_instance_valid(value): continue
		var body: Node3D=value
		var d := distance_sq(at,body.position)
		var cutoff := C.HIDE_DISTANCE if drawn_flags[i]!=0 else C.SHOW_DISTANCE
		if windowed: cutoff=C.SIM_FAR
		var draw := d<=cutoff*cutoff
		if draw and not in_view(body.position+render_offset):
			draw=false; frustum_rejected+=1
		if draw and drawn_flags[i]==0:
			wake_flags[i]=1; pose_due[i]=render_now; pose_last[i]=render_now-dt
		drawn_flags[i]=int(draw)
		if draw: visible_count+=1
		else: hidden_count+=1
		if not draw and float(a.get("health",0.0))>0.0: pose_last[i]=render_now
		if not bool(profiles[id]["pose"]) or bool(a.get("visual_done",false)): continue
		if not draw and (windowed or float(a.get("health",0.0))>0.0): continue
		if render_now+0.000001<pose_due[i]: continue
		# Overdue poses eventually outrank near poses; urgent animation wins
		# the initial tie. Time is not tied to the render frame count.
		var score := (render_now-pose_due[i])*20.0+(0.25 if d<C.PRIORITY_RADIUS*C.PRIORITY_RADIUS else 0.0)+(0.20 if urgent_flags[i]!=0 else 0.0)
		var quota := mini(pose_quota,int(shared_budget.get("poses",pose_quota)))
		if quota>0: insert_candidate(best_ids,best_scores,i,score,quota)
	for i: int in best_ids: render_granted[ids[i]]=true
	render_cursor=(render_cursor+maxi(1,best_ids.size()))%n

func drawn(id: String) -> bool:
	return drawn_flags[int(slots[id])]!=0 if slots.has(id) else true

func consume_wake(id: String) -> bool:
	if not slots.has(id): return false
	var i: int=slots[id]
	if wake_flags[i]==0: return false
	wake_flags[i]=0
	return true

func pose_delta(id: String,dt: float,at: Vector3) -> float:
	if not slots.has(id): return dt
	if not render_granted.has(id) or int(shared_budget.get("poses",1))<=0: return 0.0
	render_granted.erase(id)
	var i: int=slots[id]
	if pose_updates>0 and pose_usec>=C.POSE_BUDGET_USEC and urgent_flags[i]==0: return 0.0
	var elapsed := clampf(render_now-pose_last[i],0.0,C.MAX_POSE_DT)
	pose_last[i]=render_now
	var d := distance_sq(at,render_focus)
	var near_limit := C.SIM_NEAR if windowed else C.NEAR_DISTANCE
	var period := 0.0 if d<=near_limit*near_limit else (C.MID_POSE_INTERVAL if d<=C.MID_DISTANCE*C.MID_DISTANCE else C.FAR_POSE_INTERVAL)
	pose_due[i]=render_now+period
	if shared_budget.has("poses"): shared_budget["poses"]-=1
	pose_updates+=1; peak_poses=maxi(peak_poses,pose_updates)
	pose_start=Time.get_ticks_usec()
	return elapsed

func finish_pose() -> void:
	if pose_start>0:
		pose_usec+=Time.get_ticks_usec()-pose_start; pose_start=0

func metrics() -> Dictionary:
	return {"actors":records.size(),"visible":visible_count,"hidden":hidden_count,"decisions":decisions,"paths":paths,"poses":pose_updates,"total_decisions":total_decisions,"total_paths":total_paths,"peak_decisions":peak_decisions,"peak_poses":peak_poses,"static_index_builds":static_index_builds,"ai_usec":ai_usec,"pose_usec":pose_usec,"ai_quota":ai_quota,"pose_quota":pose_quota,"coarse":coarse_count,"coarse_steps":coarse_steps,"full_steps":full_steps,"frustum_rejected":frustum_rejected}

# One contact list for vegetation and future local environmental reactions.
func contact_positions() -> Dictionary:
	var result: Dictionary={}
	for id: String in records:
		var a: Dictionary=records[id]
		if float(a.get("health",0.0))<=0.0 or not drawn(id): continue
		var body: Variant=a.get("body")
		if not is_instance_valid(body) or not simulation_allowed(id): continue
		var visual: Variant=a.get("visual")
		result[id]=visual.global_position if is_instance_valid(visual) else body.global_position
	return result

# Resize/repack only when membership changes; preserve all surviving timers.
func sync_components() -> void:
	var unchanged := records.size()==ids.size()
	if unchanged:
		for id: String in ids:
			if not records.has(id): unchanged=false; break
	if unchanged: return
	var old_slots := slots
	var old_due := due; var old_pose_due := pose_due; var old_pose_last := pose_last
	var old_drawn := drawn_flags; var old_wake := wake_flags
	var old_coarse := coarse_flags; var old_accum := coarse_accum
	slots={}; ids.clear()
	due=PackedFloat64Array(); pose_due=PackedFloat64Array(); pose_last=PackedFloat64Array()
	drawn_flags=PackedByteArray(); wake_flags=PackedByteArray(); coarse_flags=PackedByteArray(); coarse_accum=PackedFloat64Array(); urgent_flags=PackedByteArray()
	for id: String in records:
		slots[id]=ids.size(); ids.append(id)
		var i := int(old_slots.get(id,-1))
		due.append(old_due[i] if i>=0 else now)
		pose_due.append(old_pose_due[i] if i>=0 else render_now)
		pose_last.append(old_pose_last[i] if i>=0 else render_now)
		drawn_flags.append(old_drawn[i] if i>=0 else 1)
		wake_flags.append(old_wake[i] if i>=0 else 0)
		coarse_flags.append(old_coarse[i] if i>=0 else 0)
		coarse_accum.append(old_accum[i] if i>=0 else 0.0)
		urgent_flags.append(0)
	cursor=0; render_cursor=0

func insert_candidate(indices: Array[int],scores: Array[float],i: int,score: float,limit: int) -> void:
	var pos := scores.size()
	while pos>0 and score>scores[pos-1]+0.000001: pos-=1
	if pos>=limit: return
	indices.insert(pos,i); scores.insert(pos,score)
	if indices.size()>limit: indices.pop_back(); scores.pop_back()

func is_urgent(id: String,at: Vector3) -> bool:
	var a: Dictionary=records[id]
	return a.has("terrain_motion") or active_threat_ids.has(id) or distance_sq(at,focus)<=C.PRIORITY_RADIUS*C.PRIORITY_RADIUS or str(a.get("mode",a.get("state",""))) in C.PRIORITY_STATES

func adapt(dt: float) -> void:
	if dt<=0.0: return
	frame_ema=lerpf(frame_ema,clampf(dt,0.001,0.10),0.06)
	adapt_elapsed+=dt
	if adapt_elapsed<C.ADAPT_INTERVAL: return
	adapt_elapsed=0.0
	if frame_ema>C.FRAME_PRESSURE:
		ai_quota=maxi(C.MIN_AI_QUOTA,ai_quota-1); pose_quota=maxi(C.MIN_POSE_QUOTA,pose_quota-2)
	elif frame_ema<C.FRAME_RECOVERY:
		ai_quota=mini(C.DECISIONS_PER_TICK,ai_quota+1); pose_quota=mini(C.POSES_PER_FRAME,pose_quota+2)

func in_view(at: Vector3) -> bool:
	for plane: Plane in frustum_planes:
		var sign_inside := 1.0 if plane.distance_to(frustum_inside)>=0.0 else -1.0
		if sign_inside*plane.distance_to(at)<-C.FRUSTUM_MARGIN: return false
	return true

# Shared group snapshot. One centroid per provider per decision tick, not a
# repeated all-herd scan for every member/candidate. Close-range protection
# still uses exact local positions.
func group_snapshot(key: String,members: Dictionary) -> Dictionary:
	if group_cache.has(key): return group_cache[key]
	var center := Vector3.ZERO; var count := 0
	for a: Dictionary in members.values():
		if float(a.get("health",0.0))<=0.0: continue
		var body: Variant=a.get("body")
		if not is_instance_valid(body): continue
		center+=body.position; count+=1
	var result := {"center":center/float(maxi(count,1)),"count":count}
	group_cache[key]=result
	return result

# Coarse off-screen movement for calm herbivores only. Preserve accumulated
# real seconds, never teleport or invent a kill. Nearby predator/alert/actor
# wakes immediately; actual provider still validates each traversed edge.
func motion_delta(id: String,dt: float,critical: bool=false) -> float:
	if not slots.has(id): return dt
	var i: int=slots[id]; var a: Dictionary=records[id]; var body: Node3D=a["body"]
	var d := distance_sq(body.position,focus)
	if windowed and simulation_band(body.position)>=2:
		coarse_accum[i]=0.0; coarse_flags[i]=0
		return 0.0
	var limit := C.SIM_NEAR if windowed else (C.COARSE_EXIT if coarse_flags[i]!=0 else C.COARSE_ENTER)
	var coarse: bool = not critical and not is_urgent(id,body.position) and d>limit*limit and (windowed or profiles[id]["category"]=="prey")
	if coarse:
		coarse=nearby_ids(body.position,C.INTERACTION_RADIUS,"hunter").is_empty() and nearby_ids(body.position,C.INTERACTION_RADIUS,"enemy").is_empty()
	coarse_flags[i]=int(coarse)
	coarse_accum[i]+=dt
	if coarse:
		coarse_count+=1
		if coarse_accum[i]+0.000001<C.COARSE_STEP and not granted.has(id): return 0.0
		coarse_steps+=1
	else: full_steps+=1
	var elapsed := minf(coarse_accum[i],C.COARSE_STEP+dt)
	coarse_accum[i]=0.0
	return elapsed

func simplified_pose(id: String) -> bool:
	if not slots.has(id): return false
	var i: int=slots[id]
	return urgent_flags[i]==0 and distance_sq(records[id]["body"].position,render_focus)>C.MID_DISTANCE*C.MID_DISTANCE

# A newly active threat or audible combat event wakes only nearby prey.
# Repeated reports in the same spatial bucket do not reschedule the herd.
func signal_threat(at: Vector3,radius: float=C.INTERACTION_RADIUS) -> void:
	for id: String in nearby_ids(at,radius,"prey"):
		active_threat_ids[id]=now+0.7
		var i: int=slots[id]
		urgent_flags[i]=1; due[i]=minf(due[i],now)
	sense_due.clear()

# On-demand population counts; no additional per-frame loop or copied HP.
func population_count(species: String,alive_only: bool=true) -> int:
	var count := 0
	for id: String in records:
		var registered: String=profiles[id].get("species","")
		if registered.is_empty():
			var body: Variant=records[id].get("body")
			if is_instance_valid(body): registered=str(body.get_meta("species_id",""))
		if registered!=species: continue
		if alive_only and float(records[id].get("health",0.0))<=0.0: continue
		count+=1
	return count

# Explicit lifecycle operations run only outside simulation/render callbacks.
# A source owns the record; no duplicated live health or parallel scheduler.
func contains_id(id: String) -> bool:
	for source: Dictionary in sources:
		if source["actors"].has(id): return true
	return false

func source_for(id: String,region: String) -> Dictionary:
	var species := C.instance_species(id,region)
	if species.is_empty(): return {}
	var group := C.instance_group(id,region)
	for source: Dictionary in sources:
		if source["species"]==species and source["group"]==group: return source
		if source["species"]=="" and source["group"]==group and source["category"]==C.SPECIES[species]["category"] and is_instance_valid(source.get("owner")): return source
	return {}

func activate_record(id: String,record: Dictionary,region: String,counts: Dictionary,removed: Dictionary) -> bool:
	if lifecycle_locked or removed.has(id) or contains_id(id) or not C.valid_live_record(id,record,region,counts): return false
	var source := source_for(id,region)
	var owner: Variant=source.get("owner")
	if not is_instance_valid(owner) or not owner.has_method("restore_live"): return false
	var species := C.instance_species(id,region)
	var key := C.population_key(id,region)
	var used := 0
	for member: String in source["actors"]:
		if float(source["actors"][member].get("health",0.0))>0.0 and C.population_key(member,region)==key: used+=1
	if used>=C.population_limit(species,counts): return false
	if not owner.restore_live(id,record): return false
	return source["actors"].has(id)

func deactivate_record(id: String,region: String,counts: Dictionary) -> Dictionary:
	if lifecycle_locked: return {}
	var source := source_for(id,region)
	var owner: Variant=source.get("owner")
	if not is_instance_valid(owner) or not owner.has_method("capture_live_record") or not owner.has_method("suspend_live"): return {}
	var record: Dictionary=owner.capture_live_record(id)
	if not C.valid_live_record(id,record,region,counts): return {}
	if not owner.suspend_live(id): return {}
	return record

# Stable safe-cell suspension only; no active fight, pending edge or death.
static func safe_to_suspend(world: Node,a: Dictionary) -> bool:
	if a.has("terrain_motion"): return false
	if float(a.get("health",0.0))<=0.0 or not is_instance_valid(a.get("body")) or not a.get("cell") is Vector2i: return false
	if str(a.get("state",a.get("mode",""))) not in ["idle","rest","graze","drink","sated","wander"]: return false
	if not a.get("route",[]).is_empty(): return false
	var cell: Vector2i=a["cell"]
	if a.get("target") is Vector2i and a["target"]!=cell: return false
	if a.get("edge") is Vector2i and a["edge"]!=cell: return false
	var body: Node3D=a["body"]
	return body.position.distance_to(world.center(a["cell"]))<0.001

static func detach_live(world: Node,actors: Dictionary,id: String) -> bool:
	if not actors.has(id): return false
	var a: Dictionary=actors[id]
	if not safe_to_suspend(world,a): return false
	var body: Node3D=a["body"]
	if world.objects.get(id)!=body or world.occupied.get(a["cell"])==id: return false
	world.objects.erase(id); world.object_revision+=1
	actors.erase(id)
	body.visible=false
	if body is CollisionObject3D: body.collision_layer=0
	body.queue_free()
	return true

# Geometry is cached per species and world revision. Player/actor reservations
# are always checked live, never cached with the terrain.
static func terrain_site(world: Node,p: Vector2i,species: String,runtime: RefCounted=null) -> bool:
	var profile := C.movement_profile(species)
	if runtime!=null:
		runtime.sync_revision(world)
		var key := Vector3i(p.x,p.y,int(profile["radius"])*16+int(profile["max_relief"])*2+int(profile["dry_only"]))
		if runtime.terrain_site_cache.has(key): return bool(runtime.terrain_site_cache[key])
		var ok := probe_terrain_site(world,p,profile,runtime)
		if runtime.terrain_site_cache.size()>=C.FLAT_CACHE_LIMIT: runtime.terrain_site_cache.clear()
		runtime.terrain_site_cache[key]=ok
		return ok
	return probe_terrain_site(world,p,profile,null)

static func probe_terrain_site(world: Node,p: Vector2i,profile: Dictionary,runtime: RefCounted=null) -> bool:
	if not world.inside(p): return false
	var radius := int(profile["radius"])
	var relief := int(profile["max_relief"])
	var h: int=world.height_at(p)
	for z: int in range(-radius,radius+1):
		for x: int in range(-radius,radius+1):
			var q := p+Vector2i(x,z)
			if not world.passable(q) or (bool(profile["dry_only"]) and not world.dry(q)) or world.reserved.has(q): return false
			if absi(int(world.height_at(q))-h)>relief: return false
			# Fine voxel support, not merely the coarse navigation centre.
			if relief==0:
				if not (runtime.flat(world,q) if runtime!=null else world.flat_patch(q)): return false
			else:
				var base := q*C.S.NAV_VOXELS
				for vz: int in range(C.S.NAV_VOXELS):
					for vx: int in range(C.S.NAV_VOXELS):
						if absi(int(world.voxel_height(base+Vector2i(vx,vz)))-h)>relief: return false
	return true

static func terrain_edge(world: Node,a: Vector2i,b: Vector2i,species: String,runtime: RefCounted=null) -> bool:
	var profile := C.movement_profile(species)
	var delta := b-a
	if a==b or maxi(absi(delta.x),absi(delta.y))!=1: return false
	if not terrain_site(world,b,species,runtime): return false
	var step := int(profile["max_step"])
	var start_height: int=world.height_at(a)
	var end_height: int=world.height_at(b)
	if absi(start_height-end_height)>step: return false
	# HPA can return diagonals. Both side corridors must also satisfy the
	# species footprint, dryness and step profile, not just player nav.
	if delta.x!=0 and delta.y!=0:
		for side: Vector2i in [a+Vector2i(delta.x,0),a+Vector2i(0,delta.y)]:
			if not terrain_site(world,side,species,runtime): return false
			var h: int=world.height_at(side)
			if absi(h-start_height)>step or absi(h-end_height)>step: return false
	# Existing navigation validates the fine columns along the edge. The
	# approved flat-ground profiles additionally require the destination
	# footprint to be level. Keep player HPA and its cache independent.
	return runtime.travel(world,a,b) if runtime!=null else world.can_travel(a,b)

# A controlled ledge pose is only valid for a single straight 20 cm
# riser, with a level approach and exit for the complete quadruped.
# Return the bounded macro-edge geometry; do not enable new live profiles
# merely because the player navigation can cross the step.
func ledge_span(world: Node,a: Vector2i,b: Vector2i,species: String) -> Dictionary:
	var direction := b-a
	if absi(direction.x)+absi(direction.y)!=1: return {}
	sync_revision(world)
	var radius := int(C.movement_profile(species)["radius"])
	var key := Vector4i(a.x,a.y,b.x,b.y)
	if not ledge_cache.has(radius): ledge_cache[radius]={}
	var cache: Dictionary=ledge_cache[radius]
	if cache.has(key): return cache[key]
	var span := probe_ledge_span(world,a,b,radius)
	if cache.size()>=256: cache.clear()
	cache[key]=span
	return span

func probe_ledge_span(world: Node,a: Vector2i,b: Vector2i,radius: int) -> Dictionary:
	if not world.inside(a) or not world.inside(b): return {}
	var h0: int=world.height_at(a); var h1: int=world.height_at(b)
	if absi(h0-h1)!=1: return {}
	var direction := b-a
	var side := Vector2i(-direction.y,direction.x)
	for lateral: int in range(-radius,radius+1):
		var previous := a-direction+side*lateral
		for i: int in range(-1,3):
			var p := a+direction*i+side*lateral
			if not world.passable(p) or not world.dry(p) or world.reserved.has(p) or not flat(world,p): return {}
			if int(world.height_at(p))!=(h0 if i<=0 else h1): return {}
			if i>-1 and not travel(world,previous,p): return {}
			# Fine liquid coverage matters even when the centre is dry.
			if world.has_method("wet_voxel"):
				var v := p*C.S.NAV_VOXELS
				for z: int in range(C.S.NAV_VOXELS):
					for x: int in range(C.S.NAV_VOXELS):
						if world.wet_voxel(v+Vector2i(x,z)): return {}
			previous=p
	var start: Vector3=world.center(a-direction); var finish: Vector3=world.center(b+direction)
	var origin: Vector3=(world.center(a)+world.center(b))*0.5
	origin.y=minf(start.y,finish.y)
	var route: Array[Vector2i]=[a,b,b+direction]
	return {"start":a-direction,"end":b+direction,"origin":origin,"yaw":atan2(float(direction.x),float(direction.y)),"route":route,"rise":h1-h0,"revision":world.nav_revision}

# Optional normal-gait corridor. Bounded to 2 ascending OR descending
# risers, never mixed, and a level approach/landing. Cache geometry only.
# No changes to live species profiles until the rendered gait is accepted.
func adaptive_span(world: Node,a: Vector2i,direction: Vector2i,species: String) -> Dictionary:
	if absi(direction.x)+absi(direction.y)!=1: return {}
	sync_revision(world)
	var radius := int(C.movement_profile(species)["radius"])
	var cap := 1 if radius>0 else 2
	var key := Vector4i(a.x,a.y,direction.x,direction.y)
	if not stride_cache.has(radius): stride_cache[radius]={}
	var cache: Dictionary=stride_cache[radius]
	if cache.has(key): return cache[key]
	var span := probe_adaptive_span(world,a,direction,radius,cap)
	if cache.size()>=256: cache.clear()
	cache[key]=span
	return span

func probe_adaptive_span(world: Node,a: Vector2i,direction: Vector2i,radius: int,cap: int) -> Dictionary:
	if not world.inside(a-direction) or not world.inside(a+direction): return {}
	var base: int=world.height_at(a)
	if int(world.height_at(a-direction))!=base: return {}
	var side := Vector2i(-direction.y,direction.x)
	var changes := PackedVector2Array()
	var route: Array[Vector2i]=[]
	var previous_height := base
	var sign_of_rise := 0
	var last := 0
	for i: int in range(-1,cap+2):
		var p := a+direction*i
		if not world.inside(p): return {}
		var h: int=world.height_at(p)
		var delta := h-previous_height
		if i>=1 and delta!=0:
			if absi(delta)!=1 or changes.size()>=cap or (sign_of_rise!=0 and delta!=sign_of_rise): return {}
			sign_of_rise=delta
			changes.append(Vector2((float(i)-0.5)*C.S.NAV_M,float(delta)*C.S.VOXEL_M))
		elif i==1: return {}
		for lateral: int in range(-radius,radius+1):
			var q := p+side*lateral
			if not world.passable(q) or not world.dry(q) or world.reserved.has(q) or not flat(world,q) or int(world.height_at(q))!=h: return {}
			if i>-1 and not travel(world,q-direction,q): return {}
			if world.has_method("wet_voxel"):
				var v := q*C.S.NAV_VOXELS
				for z: int in range(C.S.NAV_VOXELS):
					for x: int in range(C.S.NAV_VOXELS):
						if world.wet_voxel(v+Vector2i(x,z)): return {}
		if i>=0: route.append(p)
		last=i
		previous_height=h
		if i>=2 and delta==0: break
	if changes.is_empty() or last<=changes.size(): return {}
	return {"start":a-direction,"end":a+direction*last,"origin":world.center(a),"forward":Vector3(direction.x,0,direction.y),"base_height":float(base)*C.S.VOXEL_M,"risers":changes,"route":route,"revision":world.nav_revision}

# Check the live reservations separately from cached geometry. All cells
# of a macro edge must be free before an actor can begin a traversal.
func ledge_span_clear(world: Node,span: Dictionary,species: String,id: String) -> bool:
	if span.is_empty() or int(span["revision"])!=int(world.nav_revision): return false
	for p: Vector2i in span["route"]:
		if mob_occupied(world,p,species,id): return false
	return true

static func within_cells(a: Vector2i,b: Vector2i,radius: int) -> bool:
	return maxi(absi(a.x-b.x),absi(a.y-b.y))<=radius

# Shared dynamic reservation: current centre, next target, pending edge and
# short planned segment. No new per-mob process or per-frame route search.
func mob_occupied(world: Node,p: Vector2i,species: String,except: String) -> bool:
	var radius := int(C.movement_profile(species)["radius"])
	# Only active traversal footprints are indexed here. Existing ordinary
	# actor/grid occupancy remains authoritative.
	if not world.mob_step_reservations.is_empty():
		for z: int in range(-radius,radius+1):
			for x: int in range(-radius,radius+1):
				var owner: String=world.mob_step_reservations.get(p+Vector2i(x,z),"")
				if not owner.is_empty() and owner!=except: return true
	if within_cells(p,world.player_cell,radius): return true
	if object_near(world,p,radius,except): return true
	# Existing buckets include all categories. Padding covers the longest
	# bounded three-cell herbivore segment plus one cell of movement.
	var padding := radius+C.KABUK_SEGMENT+2
	var lo := object_key(p-Vector2i.ONE*padding); var hi := object_key(p+Vector2i.ONE*padding)
	for z: int in range(lo.y,hi.y+1):
		for x: int in range(lo.x,hi.x+1):
			for id: String in actor_cell_buckets.get(Vector2i(x,z),[]):
				if id==except or not records.has(id): continue
				var actor: Dictionary=records[id]
				if float(actor.get("health",0.0))<=0.0: continue
				var body: Variant=actor.get("body")
				if not is_instance_valid(body): continue
				var other_species := str(body.get_meta("species_id",""))
				var clearance := radius+int(C.movement_profile(other_species)["radius"])
				if within_cells(p,body.get_meta("cell",Vector2i(999,999)),clearance): return true
				var target: Variant=actor.get("target")
				if target is Vector2i and within_cells(p,target,clearance): return true
				var edge: Variant=actor.get("edge")
				if edge is Vector2i and within_cells(p,edge,clearance): return true
				# Do not scan arbitrary HPA routes; only the native short segment.
				if actor.get("route") is Array:
					for q: Vector2i in actor["route"]:
						if within_cells(p,q,clearance): return true
	return false

# Dynamic corners must remain clear even when a path worker returned a
# valid static diagonal earlier. Check immediately before entering an edge.
func mob_edge_clear(world: Node,a: Vector2i,b: Vector2i,species: String,id: String) -> bool:
	if not terrain_edge(world,a,b,species,self) or mob_occupied(world,b,species,id): return false
	var delta := b-a
	if delta.x!=0 and delta.y!=0:
		return not mob_occupied(world,a+Vector2i(delta.x,0),species,id) and not mob_occupied(world,a+Vector2i(0,delta.y),species,id)
	return true

# A rare detour uses the existing async HPA worker pool and global request
# budget. It supplies only a short, species-validated prefix; never a second
# movement authority. Caller must be at its reached cell.
func cancel_detour(world: Node,id: String,a: Dictionary) -> void:
	if a.has("detour"):
		world.cancel_path("hunt:"+id)
		a.erase("detour")

func detour_next(world: Node,id: String,a: Dictionary,species: String,goal: Vector2i) -> Vector2i:
	var cell: Vector2i=a["cell"]
	if a.has("detour"):
		var d: Dictionary=a["detour"]
		if int(d["revision"])!=int(world.nav_revision) or not within_cells(d["goal"],goal,2) or now>float(d["expires"]):
			cancel_detour(world,id,a)
			return cell
		if int(d["token"])>=0:
			var response: Dictionary=world.take_path("hunt:"+id,int(d["token"]))
			if response.is_empty(): return cell
			d["token"]=-1
			var path: PackedVector2Array=response["path"]
			var prefix: Array[Vector2i]=[]
			if response["from"]==cell and not path.is_empty() and Vector2i(path[0])==cell:
				for i: int in range(1,mini(path.size(),5)): prefix.append(Vector2i(path[i]))
			d["route"]=prefix
		var route: Array=d["route"]
		if route.is_empty():
			cancel_detour(world,id,a)
			return cell
		var next: Vector2i=route[0]
		if not mob_edge_clear(world,cell,next,species,id):
			cancel_detour(world,id,a)
			return cell
		route.pop_front()
		if route.is_empty(): cancel_detour(world,id,a)
		return next
	if now<float(a.get("detour_after",0.0)): return cell
	# Never target an occupied prey cell. Prefer legal adjacent approaches.
	var targets: Array[Vector2i]=[]
	for q: Vector2i in [goal,goal+Vector2i.RIGHT,goal+Vector2i.LEFT,goal+Vector2i.UP,goal+Vector2i.DOWN]:
		if q!=cell and terrain_site(world,q,species,self) and not mob_occupied(world,q,species,id): targets.append(q)
	if targets.is_empty():
		a["detour_after"]=now+3.0
		return cell
	if not take_path(): return cell
	var token: int=world.request_path("hunt:"+id,cell,targets)
	a["detour"]={"token":token,"revision":world.nav_revision,"goal":goal,"expires":now+2.0,"route":[]}
	a["detour_after"]=now+3.0
	return cell

# Live V5 terrain clips: one cardinal 20 cm riser, full level approach
# and landing, with bounded species footprint. The normal flat edge stays
# unchanged. A failed candidate simply falls back to ordinary movement.
func traversal_span(world: Node,start: Vector2i,direction: Vector2i,species: String) -> Dictionary:
	if absi(direction.x)+absi(direction.y)!=1: return {}
	var profile := C.movement_profile(species)
	var lead := int(profile.get("step_lead",0))
	if lead<=0: return {}
	var radius := int(profile["radius"])
	var first_high := start+direction*lead
	if not world.inside(first_high) or not world.inside(start): return {}
	var h0: int=world.height_at(start); var h1: int=world.height_at(first_high)
	if absi(h1-h0)!=1: return {}
	sync_revision(world)
	var key := Vector4i(start.x,start.y,direction.x,direction.y)
	if not traversal_cache.has(species): traversal_cache[species]={}
	var cache: Dictionary=traversal_cache[species]
	if cache.has(key): return cache[key]
	var result := probe_traversal(world,start,direction,lead,radius,h0,h1)
	if cache.size()>=256: cache.clear()
	cache[key]=result
	return result

func probe_traversal(world: Node,start: Vector2i,direction: Vector2i,lead: int,radius: int,h0: int,h1: int) -> Dictionary:
	var last := lead*2-1
	var side := Vector2i(-direction.y,direction.x)
	var footprint: Array[Vector2i]=[]
	var route: Array[Vector2i]=[]
	for i: int in range(-radius,last+radius+1):
		var p := start+direction*i
		if i>=0 and i<=last: route.append(p)
		for j: int in range(-radius,radius+1):
			var q := p+side*j
			if not world.passable(q) or not world.dry(q) or world.reserved.has(q) or int(world.height_at(q))!=(h0 if i<lead else h1) or not flat(world,q): return {}
			if i> -radius and not travel(world,q-direction,q): return {}
			if world.has_method("wet_voxel"):
				var v := q*C.S.NAV_VOXELS
				for z: int in range(C.S.NAV_VOXELS):
					for x: int in range(C.S.NAV_VOXELS):
						if world.wet_voxel(v+Vector2i(x,z)): return {}
			footprint.append(q)
	var finish := start+direction*last
	var origin: Vector3=(world.center(start+direction*(lead-1))+world.center(start+direction*lead))*0.5
	origin.y=float(mini(h0,h1))*C.S.VOXEL_M
	return {"start":start,"end":finish,"direction":direction,"origin":origin,"forward":Vector3(direction.x,0,direction.y),"rise":h1-h0,"height":float(h0)*C.S.VOXEL_M,"route":route,"footprint":footprint,"revision":world.nav_revision,"object_revision":world.object_revision}

func traversal_clear(world: Node,span: Dictionary,species: String,id: String) -> bool:
	if span.is_empty(): return false
	for p: Vector2i in span["route"]:
		if mob_occupied(world,p,species,id): return false
	for p: Vector2i in span["footprint"]:
		var owner: String=world.mob_step_reservations.get(p,"")
		if not owner.is_empty() and owner!=id: return false
	return true

func traversal_option(world: Node,start: Vector2i,direction: Vector2i,species: String,id: String) -> Vector2i:
	var span := traversal_span(world,start,direction,species)
	return span["end"] if traversal_clear(world,span,species,id) else start

func begin_traversal(world: Node,a: Dictionary,id: String,species: String,end: Vector2i,gait: String) -> bool:
	if a.has("terrain_motion"): return false
	var start: Vector2i=a["cell"]; var delta := end-start
	var direction := Vector2i(signi(delta.x),signi(delta.y))
	var body: Node3D=a["body"]
	if body.position.distance_to(world.center(start))>0.001: return false
	var span := traversal_span(world,start,direction,species)
	if span.is_empty() or span["end"]!=end or not traversal_clear(world,span,species,id): return false
	var ground := Step.AdaptiveGait.new()
	if not ground.prepare(span["origin"],span["forward"],span["height"],PackedVector2Array([Vector2(0,float(span["rise"])*C.S.VOXEL_M)]),1.0,0.1,0.1,false): return false
	for p: Vector2i in span["footprint"]: world.mob_step_reservations[p]=id
	var yaw := atan2(float(direction.x),float(direction.y))
	var visual: Variant=a.get("visual")
	var initial_yaw := float(a.get("yaw",visual.heading if is_instance_valid(visual) else yaw))
	a["terrain_motion"]={"span":span,"ground":ground,"gait":gait,"yaw":yaw,"heading":initial_yaw,"moving":false,"speed":maxf(0.0,float(a.get("velocity",a.get("speed",0.0)))),"revision":world.nav_revision,"object_revision":world.object_revision,"end":world.center(end)}
	return true

func release_traversal(world: Node,a: Dictionary,id: String) -> void:
	if not a.has("terrain_motion"): return
	var motion: Dictionary=a["terrain_motion"]
	for p: Vector2i in motion["span"]["footprint"]:
		if world.mob_step_reservations.get(p)==id: world.mob_step_reservations.erase(p)
	a.erase("terrain_motion")
	a["terrain_exit"]=true

# Only active actors execute this constant-time motion branch. Geometry is
# checked again on topology revision, never with a raycast or per-frame A*.
# Save authority remains the reached flat endpoint until traversal completes.
func advance_traversal(world: Node,a: Dictionary,id: String,species: String,dt: float,cruise: float,turn_rate: float,accel: float) -> bool:
	if not a.has("terrain_motion"): return false
	var m: Dictionary=a["terrain_motion"]; var span: Dictionary=m["span"]
	var body: Node3D=a["body"]
	if float(a["health"])<=0.0:
		release_traversal(world,a,id)
		return false
	if int(m["revision"])!=int(world.nav_revision) or int(m["object_revision"])!=int(world.object_revision):
		var fresh := traversal_span(world,span["start"],span["direction"],species)
		if fresh.is_empty() or fresh["origin"]!=span["origin"] or fresh["rise"]!=span["rise"]:
			# Edits/builds inside the footprint are refused by World. If an
			# external topology replacement still invalidates it, stop safely.
			m["speed"]=0.0
			if a.has("speed"): a["speed"]=0.0
			if a.has("velocity"): a["velocity"]=0.0
			if not bool(m["moving"]):
				release_traversal(world,a,id)
				if a.get("target") is Vector2i: a["target"]=a["cell"]
				if a.has("edge"): a["edge"]=a["cell"]; body.set_meta("hunt_edge",a["cell"])
			return true
		m["revision"]=world.nav_revision; m["object_revision"]=world.object_revision
	var yaw: float=m["yaw"]
	m["heading"]=rotate_toward(float(m["heading"]),yaw,dt*turn_rate)
	if a.has("yaw"): a["yaw"]=m["heading"]
	if absf(angle_difference(float(m["heading"]),yaw))>0.001:
		m["speed"]=0.0
		if a.has("speed"): a["speed"]=0.0
		if a.has("velocity"): a["velocity"]=0.0
		return true
	var end: Vector3=m["end"]
	var before := Vector2(body.position.x,body.position.z)
	var target := Vector2(end.x,end.z)
	m["speed"]=move_toward(float(m["speed"]),cruise,accel*dt)
	var next := before.move_toward(target,float(m["speed"])*dt)
	var point := Vector3(next.x,body.position.y,next.y)
	# The player may enter a reserved corridor; player pathfinding is not
	# blocked by mob reservations. Stop before a newly occupied next cell.
	var old_cell := C.S.nav_at(body.position); var next_cell := C.S.nav_at(point)
	var radius := int(C.movement_profile(species)["radius"])
	if next_cell!=old_cell and within_cells(next_cell,world.player_cell,radius) and not within_cells(old_cell,world.player_cell,radius):
		m["speed"]=0.0
		if a.has("speed"): a["speed"]=0.0
		if a.has("velocity"): a["velocity"]=0.0
		return true
	point.y=m["ground"].floor_at(point)
	body.position=point
	m["moving"]=true
	if a.has("speed"): a["speed"]=before.distance_to(next)/maxf(dt,0.00001)
	if a.has("velocity"): a["velocity"]=m["speed"]
	if next.distance_squared_to(target)<0.0000001:
		var cell: Vector2i=span["end"]
		body.position=end; a["cell"]=cell; body.set_meta("cell",cell)
		if a.get("target") is Vector2i: a["target"]=cell
		if a.has("edge"):
			a["last_cell"]=span["start"]; a["edge"]=cell; body.set_meta("hunt_edge",cell); a["edge_revision"]=world.nav_revision
		if a.has("route"): a["route"].clear()
		if a.has("decision"): a["decision"]=C.HERB_DECISION
		release_traversal(world,a,id)
	return true

func draw_traversal(a: Dictionary,at: Vector3) -> bool:
	if not a.has("terrain_motion") or float(a["health"])<=0.0: return false
	var m: Dictionary=a["terrain_motion"]; var span: Dictionary=m["span"]
	var visual: Variant=a["visual"]; var body: Node3D=a["body"]
	if not bool(m["moving"]):
		visual.heading=float(m["heading"]); visual.rotation.y=visual.heading
		return false
	var origin: Vector3=span["origin"]
	var phase := (at-origin).dot(span["forward"])
	var half := float(C.movement_profile(str(body.get_meta("species_id",""))).get("step_span",1.0))
	if absf(phase)>half: return false
	var base := Vector3(at.x,origin.y,at.z)
	visual.position=base-body.position
	visual.terrain_pose("step_up" if int(span["rise"])>0 else "step_down",base,origin,float(m["yaw"]),Callable(m["ground"],"floor_at"),str(m["gait"]))
	a["terrain_drawn"]=true
	return true

# The calendar only creates work at day changes. One actor is processed per
# physics tick, using the existing registry and provider death authority.
# No individual timers, nodes, or per-frame aging loops.
func tick_life(day: int,region: String) -> void:
	if lifecycle_locked or day<1: return
	if day!=life_day:
		life_day=day; life_queue=ids.duplicate(); life_cursor=0
	if life_cursor>=life_queue.size(): return
	var id := life_queue[life_cursor]; life_cursor+=1
	advance_life_actor(id,day,region)

func advance_life_actor(id: String,day: int,region: String) -> void:
	if not records.has(id): return
	var a: Dictionary=records[id]
	if float(a.get("health",0.0))<=0.0 or not is_instance_valid(a.get("body")): return
	var species := C.instance_species(id,region)
	if species.is_empty(): return
	var entry: Dictionary=C.SPECIES[species]
	if not entry.has("life"): return
	var owner: Variant=profiles[id].get("owner")
	if not is_instance_valid(owner) or not owner.has_method("expire_life"): return
	var body: Node3D=a["body"]
	var previous_age := str(a.get("age",body.get_meta("age_class","adult")))
	if not a.has("life"):
		a["life"]={"days":C.life_initial_days(entry,previous_age,id),"day":day}
		a["age"]=previous_age; body.set_meta("age_class",previous_age)
		life_updates+=1
		return
	var life: Dictionary=a["life"]
	if day<=int(life["day"]): return
	var next := C.life_advance(entry,life,day)
	life_updates+=1
	if next.is_empty():
		owner.expire_life(id)
		return
	var age := C.life_stage(entry,int(next["days"]))
	a["life"]=next
	if age!=previous_age:
		# Preserve wound fraction; growth is not a free full heal.
		a["health"]=clampf(float(a["health"])*C.life_health(entry,age)/C.life_health(entry,previous_age),0.00001,C.life_health(entry,age))
		a["age"]=age; body.set_meta("age_class",age)
