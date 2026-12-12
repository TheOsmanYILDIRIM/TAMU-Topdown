extends SceneTree
const Hunting = preload("res://voxel3d/hunting.gd")
const DT := 1.0/60.0
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: "+label)
	else: failures+=1; push_error("FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var game: Node3D=load("res://voxel3d/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false); game.set_physics_process(false)
	game.paused_game=false
	await process_frame
	var hunt: Hunting=game.hunting
	check(is_instance_valid(hunt) and hunt.hunters.has(Hunting.C05_ID),"actual surface has live predator")
	if not is_instance_valid(hunt) or not hunt.hunters.has(Hunting.C05_ID): quit(1); return
	var a: Dictionary=hunt.hunters[Hunting.C05_ID]
	var body: Node3D=a["body"]; var visual: Node3D=a["visual"]
	var last := body.position; var moved := 0.0; var modes := {}; var clips := {}
	var threatened := false; var alarm := false
	for frame: int in range(1200):
		game._physics_process(DT); game.render_motion(DT,1.0)
		moved+=body.position.distance_to(last); last=body.position
		modes[a["mode"]]=int(modes.get(a["mode"],0))+1
		clips[visual.clip]=int(clips.get(visual.clip,0))+1
		threatened=threatened or hunt.threats().has(Hunting.C05_ID)
		alarm=alarm or (game.armored_wildlife.threats.has(Hunting.C05_ID) and game.armored_wildlife.alarm_time>0.0)
	check(moved>0.5,"predator moves on actual surface")
	check(threatened and alarm,"active predator triggers actual herd alarm")
	check(int(a["decision_count"])<=60 and int(a["edge_checks"])<=400 and int(a["token"])==-1,"bounded local work over twenty simulated seconds")
	check(clips.has("walk") or clips.has("stalk") or clips.has("trot") or clips.has("gallop"),"actual motion selects native animation")
	print("C05_GAMEPLAY_METRICS ",JSON.stringify({"distance_m":moved,"modes":modes,"clips":clips,"decisions":a["decision_count"],"neighbor_checks":a["edge_checks"],"herd_alarm":alarm}))
	print("C05_GAMEPLAY_FAILURES=",failures)
	game.queue_free(); await process_frame
	quit(0 if failures==0 else 1)
