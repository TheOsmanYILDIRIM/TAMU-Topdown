extends SceneTree
const R = preload("res://voxel3d/mob_runtime.gd")
const C = preload("res://voxel3d/mob_config.gd")
const DT := 1.0/60.0
var failures := 0
class FixtureWorld extends Node:
	var objects: Dictionary={}
	var object_revision := 0
	var nav_revision := 0
	var travel_calls := 0
	var flat_calls := 0
	var allowed := true
	func can_travel(_a: Vector2i,_b: Vector2i) -> bool:
		travel_calls+=1
		return allowed
	func flat_patch(_p: Vector2i) -> bool:
		flat_calls+=1
		return allowed
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: "+label)
	else: failures+=1; push_error("FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func actor(at: Vector3,cell: Vector2i) -> Dictionary:
	var body := Node3D.new(); root.add_child(body); body.position=at; body.set_meta("cell",cell)
	return {"body":body,"health":100.0,"cell":cell,"target":cell,"state":"idle","route":[]}
func run() -> void:
	var r := R.new(); var many: Dictionary={}
	for i: int in range(128):
		var cell := Vector2i(i%16,floori(float(i)/16.0))
		many[str(i)]=actor(Vector3(cell.x,0,cell.y),cell)
	r.register_source(many,"herbivore","prey")
	var seen := {}; var pose_seen := {}; var max_ai := 0; var max_pose := 0
	var start := Time.get_ticks_usec()
	for frame: int in range(180):
		r.begin_step(DT,Vector3.ZERO)
		for id: String in many:
			if r.take_decision(id): seen[id]=int(seen.get(id,0))+1
		max_ai=maxi(max_ai,r.decisions)
		r.begin_render(DT,Vector3.ZERO)
		for id: String in many:
			var body: Node3D=many[id]["body"]
			if r.pose_delta(id,DT,body.position)>0.0: pose_seen[id]=int(pose_seen.get(id,0))+1
		max_pose=maxi(max_pose,r.pose_updates)
		check_path_budget(r,frame)
	check(max_ai==C.DECISIONS_PER_TICK and max_pose==C.POSES_PER_FRAME,"128 actors respect shared decision and pose caps")
	check(seen.size()==128 and pose_seen.size()==128,"round robin no actor starved")
	var least := 100000
	for id: String in seen: least=mini(least,int(seen[id]))
	check(least>=4,"all crowded actors receive repeated decisions")
	print("MOB_STRESS_METRICS ",JSON.stringify({"actors":128,"sim_frames":180,"decision_peak":max_ai,"pose_peak":max_pose,"min_decisions_per_actor":least,"elapsed_usec":Time.get_ticks_usec()-start}))
	for a: Dictionary in many.values(): a["body"].queue_free()
	var lod := R.new(); var small: Dictionary={
		"near":actor(Vector3(2,0,0),Vector2i(2,0)),
		"mid":actor(Vector3(27,0,0),Vector2i(27,0)),
		"far":actor(Vector3(33,0,0),Vector2i(33,0)),
		"hidden":actor(Vector3(40,0,0),Vector2i(40,0))}
	lod.register_source(small,"herbivore","prey")
	var updates := {"near":0,"mid":0,"far":0,"hidden":0}; var choices := updates.duplicate()
	for frame: int in range(120):
		lod.begin_step(DT,Vector3.ZERO); lod.begin_render(DT,Vector3.ZERO)
		for id: String in small:
			var body: Node3D=small[id]["body"]
			if lod.take_decision(id): choices[id]+=1
			if lod.pose_delta(id,DT,body.position)>0.0: updates[id]+=1
	check(updates["near"]==120 and updates["mid"]>=35 and updates["mid"]<=42 and updates["far"]>=13 and updates["far"]<=17 and updates["hidden"]==0,"near 60 Hz / mid 20 Hz / far ~8 Hz / hidden no living pose")
	check(choices["near"]>choices["mid"] and choices["mid"]>choices["far"] and choices["hidden"]>0,"distant decisions slower, never suspend simulation")
	var h: Node3D=small["hidden"]["body"]; h.position.x=37.0
	lod.begin_step(DT,Vector3.ZERO); lod.begin_render(DT,Vector3.ZERO)
	check(not lod.drawn("hidden"),"visibility hysteresis avoids border flicker")
	h.position.x=34.0
	lod.begin_step(DT,Vector3.ZERO); lod.begin_render(DT,Vector3.ZERO)
	check(lod.drawn("hidden") and lod.consume_wake("hidden"),"wake resets stale visual anchors")
	check(not lod.consume_wake("hidden"),"wake consumed once")
	check(lod.nearby_ids(Vector3.ZERO,8.0,"prey")==["near"],"spatial query exact local result")
	var w := FixtureWorld.new(); root.add_child(w)
	var near: Node3D=small["near"]["body"]; w.objects["near"]=near
	var stone := Node3D.new(); root.add_child(stone); stone.set_meta("cell",Vector2i(5,5)); w.objects["stone"]=stone
	check(lod.object_near(w,Vector2i(5,5),0,""),"static index exact occupied cell")
	var builds := lod.static_index_builds
	for i: int in range(30):
		lod.begin_step(DT,Vector3.ZERO)
		lod.object_near(w,Vector2i(5,5),0,"")
	check(lod.static_index_builds==builds,"static index not rebuilt on every physics tick")
	check(lod.object_near(w,Vector2i(2,0),0,"") and not lod.object_near(w,Vector2i(2,0),0,"near"),"dynamic cell respects self exclusion")
	near.set_meta("cell",Vector2i(3,0)); near.set_meta("hunt_edge",Vector2i(4,0))
	check(not lod.object_near(w,Vector2i(2,0),0,"") and lod.object_near(w,Vector2i(4,0),0,""),"same-step current cell and reserved edge are exact")
	stone.set_meta("cell",Vector2i(10,10)); w.object_revision+=1
	check(not lod.object_near(w,Vector2i(5,5),0,"") and lod.object_near(w,Vector2i(10,10),0,""),"revision invalidates static index even at same count")
	var a := Vector2i.ZERO; var b := Vector2i.RIGHT
	check(lod.travel(w,a,b) and lod.travel(w,a,b) and w.travel_calls==1,"identical edge validation shared in one tick")
	check(lod.flat(w,a) and lod.flat(w,a) and w.flat_calls==1,"identical terrain probe shared in one tick")
	lod.begin_step(DT,Vector3.ZERO)
	check(lod.travel(w,a,b) and lod.flat(w,a) and w.travel_calls==1 and w.flat_calls==1,"static probes reused across physics ticks")
	w.allowed=false; w.nav_revision+=1
	check(not lod.travel(w,a,b) and not lod.flat(w,a) and w.travel_calls==2 and w.flat_calls==2,"navigation revision invalidates probe cache")
	small["near"]["health"]=0.0; lod.begin_step(DT,Vector3.ZERO)
	check(not lod.nearby_ids(Vector3.ZERO,8.0,"prey").has("near") and not lod.take_decision("near"),"dead actors excluded from perception and decisions")
	small["near"]["visual_done"]=true; lod.begin_render(DT,Vector3.ZERO)
	check(lod.pose_delta("near",DT,near.position)==0.0,"settled corpse has no pose cost")
	print("MOB_LOD_METRICS ",JSON.stringify({"pose_counts":updates,"decision_counts":choices,"static_builds":lod.static_index_builds}))
	for record: Dictionary in small.values(): record["body"].queue_free()
	stone.queue_free(); w.queue_free()
	# Integration: the main scene must have the same coordinator for all providers.
	var game: Node3D=load("res://voxel3d/main.tscn").instantiate(); root.add_child(game)
	game.set_process(false); game.set_physics_process(false)
	await process_frame
	check(game.mob_runtime!=null and game.mob_runtime.sources.size()==4,"actual surface registers enemy, hunting and both herbivores")
	check(game.wildlife.runtime==game.mob_runtime and game.armored_wildlife.runtime==game.mob_runtime and game.hunting.runtime==game.mob_runtime,"same scheduler instance for all living populations")
	game.paused_game=false
	for i: int in range(180):
		game._physics_process(DT); game.render_motion(DT,1.0)
	check(game.mob_runtime.total_decisions>0 and game.mob_runtime.peak_decisions<=C.DECISIONS_PER_TICK and game.mob_runtime.peak_poses<=C.POSES_PER_FRAME,"actual main scene consumes shared budget")
	# Deliberately saturate the real existing async dispatcher. Mob workers
	# remain bounded and the player channel can still start immediately.
	var mob_targets: Array[Vector2i]=[Vector2i(39,39)]
	var player_targets: Array[Vector2i]=[Vector2i(1,0)]
	for i: int in range(12): game.world.request_path("mob_fixture_%d"%i,Vector2i.ZERO,mob_targets)
	var player_token: int=game.world.request_path("player",Vector2i.ZERO,player_targets)
	check(game.world.nav_peak_mob_workers<=C.MAX_MOB_NAV_WORKERS and game.world.nav_peak_mob_workers>0,"real async worker cap")
	check(player_token>=0 and (game.world.nav_jobs.has("player") or game.world.nav_results.has("player")),"player route not blocked by mob queue")
	for i: int in range(12): game.world.cancel_path("mob_fixture_%d"%i)
	game.world.cancel_path("player")
	var previous: R=game.mob_runtime
	game.switch_region("cave",Vector2i.ZERO)
	check(game.mob_runtime!=previous and game.mob_runtime.sources.size()==1,"region switch drops old population providers")
	game.queue_free(); await process_frame
	print("MOB_RUNTIME_FAILURES=",failures); quit(0 if failures==0 else 1)
func check_path_budget(r: R,frame: int) -> void:
	if not r.take_path() or r.take_path():
		failures+=1
		push_error("FAIL: path budget frame %d"%frame)
