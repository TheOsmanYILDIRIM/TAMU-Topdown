extends SceneTree
# Observation harness only. Real world, providers, Hunting, HPA dispatcher,
# scheduler, game calendar, birth and death functions; no model of their own.
const C = preload("res://voxel3d/mob_config.gd")
const DT := 1.0/60.0
const SPECIES := ["core:woodland_deer","core:kabuk_sirti","core:iz_avcisi"]
var failures := 0
var seen: Dictionary={}
var last_live: Dictionary={}
var natural: Dictionary={}
var born: Dictionary={}
var migrants: Dictionary={}
var deaths: Dictionary={}
var modes: Dictionary={}
var daily: Array=[]
var first_live: Dictionary={}
var last_portions := 0
var start_usec := 0
var ticks := 0
var deer_escape_samples := 0
var deer_escape_blocked := 0
var deer_peak_speed := 0.0
var deer_escape_min_gap := INF
var deer_hit_trace: Array=[]
var last_hp: Dictionary={}
var last_age: Dictionary={}
var hunter_bites: Dictionary={}

func _initialize() -> void:
	call_deferred("run")

func live(game: Node3D) -> Dictionary:
	var out: Dictionary={}
	for provider: Node in game.prey_groups:
		for id: String in provider.animals:
			var a: Dictionary=provider.animals[id]
			if float(a["health"])>0.0 and is_instance_valid(a["body"]): out[id]=a
	for id: String in game.hunting.hunters:
		var a: Dictionary=game.hunting.hunters[id]
		if float(a["health"])>0.0 and is_instance_valid(a["body"]): out[id]=a
	return out

func species_counts(actors: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for sp: String in SPECIES: result[sp]={"live":0,"juvenile":0,"adult":0,"old":0}
	for id: String in actors:
		var sp := C.instance_species(id,"surface")
		if not result.has(sp): continue
		var row: Dictionary=result[sp]
		var a: Dictionary=actors[id]
		var age := str(a.get("age",a["body"].get_meta("age_class","adult")))
		row["live"]+=1
		row[age]=int(row.get(age,0))+1
	return result

func event_sample(game: Node3D,measure_modes: bool=false) -> void:
	var actors := live(game)
	for id: String in actors:
		var a: Dictionary=actors[id]
		if not seen.has(id):
			seen[id]=true
			if not first_live.has(id):
				if C.is_migration_id(id): migrants[id]=game.clock.day
				else: born[id]=game.clock.day
		if measure_modes:
			var sp := C.instance_species(id,"surface")
			var mode := str(a.get("state",a.get("mode","idle")))
			if sp=="core:iz_avcisi":
				hunter_bites[id]={"attempts":int(a.get("bite_attempts",0)),"hits":int(a.get("successful_bites",0)),"satiety_remaining":maxf(0.0,float(a.get("sated_until",0.0))-game.hunting.elapsed)}
			if sp=="core:woodland_deer":
				var hp := float(a["health"])
				var gap := INF
				for hunter: Dictionary in game.hunting.hunters.values():
					if float(hunter["health"])>0.0: gap=minf(gap,a["body"].position.distance_to(hunter["body"].position))
				if mode in ["flee","alert"]:
					deer_escape_samples+=1
					if a["target"]==a["cell"]: deer_escape_blocked+=1
					deer_peak_speed=maxf(deer_peak_speed,float(a["speed"]))
					deer_escape_min_gap=minf(deer_escape_min_gap,gap)
				var age := str(a.get("age",a["body"].get_meta("age_class","adult")))
				if last_hp.has(id) and hp<float(last_hp[id]) and last_age.get(id)==age:
					deer_hit_trace.append({"id":id,"seconds":float(ticks)*DT,"hp":hp,"mode":mode,"speed":float(a["speed"]),"gap":gap if is_finite(gap) else -1.0,"cell":C.cell_data(a["cell"]),"target":C.cell_data(a["target"])})
				last_hp[id]=hp; last_age[id]=age
			if not modes.has(sp): modes[sp]={}
			modes[sp][mode]=int(modes[sp].get(mode,0))+1
	for id: String in last_live:
		if not actors.has(id):
			if deaths.has(id):
				failures+=1
				push_error("FAIL: duplicate death "+id)
			deaths[id]={"day":game.clock.day,"cause":"natural" if natural.has(id) else str(last_live[id].get("death_cause","combat"))}
	last_live=actors

func portions(game: Node3D) -> int:
	var amount := 0
	for record: Dictionary in game.hunting.carcasses.values(): amount+=int(record["portions"])
	return amount

func tally(game: Node3D,day: int) -> Dictionary:
	var actors := live(game)
	var save: Dictionary=game.capture_mob_state()
	var counts: Dictionary=game.state().get("mob_counts",{})
	var corpses: Dictionary=game.hunting.carcasses
	var row := {"day":day,"seconds":float(ticks)*DT,"population":species_counts(actors),"dormant":game.dormant_mobs.size(),"corpses":corpses.size(),"portions":portions(game),"births":born.size(),"migrations":migrants.size(),"deaths":deaths.size(),"natural":natural.size(),"decisions":game.mob_runtime.total_decisions,"paths":game.mob_runtime.total_paths}
	if not C.valid_mob_state(save,"surface",counts,game.state()["removed"]) or not C.valid_population_records(save["actors"],corpses,"surface",counts):
		failures+=1; push_error("FAIL: invalid population save day "+str(day))
	for id: String in actors:
		var body: Node3D=actors[id]["body"]
		if not game.world.inside(game.world.cell_at(body.position)) or not body.position.is_finite():
			failures+=1; push_error("FAIL: actor outside world "+id)
	daily.append(row)
	print("POP_DAY ",JSON.stringify(row))
	return row

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if args.size()>0 else "normal"
	var days := int(args[1]) if args.size()>1 else 7
	var day_seconds := float(args[2]) if args.size()>2 else 480.0
	var dense := args.size()>3 and args[3]=="dense"
	var game: Node3D=load("res://voxel3d/main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false); game.set_physics_process(false)
	await process_frame
	if dense:
		game.state()["mob_counts"]={"core:woodland_deer":4,"core:kabuk_sirti":10,"core:iz_avcisi":2}
		game.switch_region("surface",Vector2i.ZERO,false)
	# Exclude only the unrelated non-biological enemy, not any animal policy.
	if is_instance_valid(game.enemy):
		game.world.objects.erase(str(game.enemy.get_meta("id")))
		game.enemy.free(); game.enemy=null
	game.enemy_records.clear()
	for index: int in range(game.mob_runtime.sources.size()-1,-1,-1):
		if game.mob_runtime.sources[index]["category"]=="enemy": game.mob_runtime.sources.remove_at(index)
	# Observe the actual player-centered policy, rather than parking every
	# animal outside its simulation window. Maximize separation while keeping
	# the initial animals in the 40 m band (and prefer a 4 m motion buffer).
	var initial := live(game)
	var best := -INF
	var parking: Vector2i=game.world.player_cell
	var parked_active := 0
	var parked_predators := 0
	var parked_prey := 0
	var parked_nearest := 0.0
	for z: int in range(-39,40):
		for x: int in range(-39,40):
			var p := Vector2i(x,z)
			if not game.world.passable(p) or not game.world.dry(p) or game.world.reserved.has(p): continue
			var distance := INF
			var furthest := 0.0
			var active := 0
			var predators := 0
			var prey_count := 0
			var at: Vector3=game.world.center(p)
			for id: String in initial:
				var body: Node3D=initial[id]["body"]
				var d := Vector2(at.x-body.position.x,at.z-body.position.z).length()
				distance=minf(distance,d); furthest=maxf(furthest,d)
				if d<=C.SIM_FAR:
					active+=1
					if C.instance_species(id,"surface")=="core:iz_avcisi": predators+=1
					else: prey_count+=1
			if predators==0 or prey_count==0: continue
			var score := float(active)*1000.0+distance-maxf(0.0,furthest-(C.SIM_FAR-4.0))*3.0
			if score>best:
				best=score; parking=p
				parked_active=active; parked_predators=predators; parked_prey=prey_count; parked_nearest=distance
	if parked_predators==0 or parked_prey==0:
		push_error("FAIL: no legal observation point with predator and prey inside the real simulation window")
		quit(1); return
	print("POP_WINDOW ",JSON.stringify({"active":parked_active,"predators":parked_predators,"prey":parked_prey,"initial":initial.size(),"nearest_m":parked_nearest,"radius_m":C.SIM_FAR}))
	game.player.position=game.world.center(parking); game.world.player_cell=parking; game.camera_follow()
	game.observe_births=true
	game.clock.day=1; game.clock.time_of_day=0.0; game.clock.day_length_sec=day_seconds
	first_live=initial.duplicate()
	last_live=initial
	for id: String in initial: seen[id]=true
	last_portions=portions(game)
	var initial_portions := last_portions
	var initial_count := species_counts(initial)
	print("POP_CONFIG ",JSON.stringify({"label":label,"days":days,"day_seconds":day_seconds,"dt":DT,"world_m":[64,64],"seed":game.SEED,"parking":[parking.x,parking.y],"initial":initial_count,"dense":dense,"dormant":game.dormant_mobs.size()}))
	if initial.is_empty():
		push_error("FAIL: no real native actors spawned"); quit(1); return
	start_usec=Time.get_ticks_usec()
	tally(game,0)
	var total_ticks := roundi(float(days)*day_seconds/DT)
	var tick_per_day := roundi(day_seconds/DT)
	# Never enlarge movement dt to speed up the run. Headless, no render or
	# player survival/harvest/UI work. Keep the existing worker dispatcher.
	for i: int in range(total_ticks):
		game.world.pump_navigation()
		game.mob_runtime.begin_step(DT,game.player.position)
		game.mob_runtime.simulate(DT,game.player.position,100.0)
		game.clock.tick(DT)
		ticks+=1
		if game.mob_runtime.life_day!=game.clock.day or game.mob_runtime.life_cursor<game.mob_runtime.life_queue.size():
			var before := live(game)
			game.mob_runtime.tick_life(game.clock.day,"surface")
			for id: String in before:
				if float(before[id]["health"])<=0.0: natural[id]=game.clock.day
			event_sample(game)
		elif game.population_due(game.clock.day):
			game.tick_population(game.clock.day)
			event_sample(game)
		if ticks%60==0: event_sample(game,true)
		if ticks%tick_per_day==0:
			event_sample(game)
			tally(game,ticks/tick_per_day)
		# Release queued nodes and let the native workers make progress.
		if ticks%600==0: await process_frame
		# Empty regions may receive immigrants at the next daily census.
		# Never terminate early on extinction.
	event_sample(game)
	var produced := 0
	var event_totals: Dictionary={}
	for sp: String in SPECIES: event_totals[sp]={"births":0,"migration":0,"natural":0,"combat":0,"starvation":0}
	for id: String in born:
		var sp := C.instance_species(id,"surface")
		if event_totals.has(sp): event_totals[sp]["births"]+=1
	for id: String in migrants:
		var sp := C.instance_species(id,"surface")
		if event_totals.has(sp): event_totals[sp]["migration"]+=1
	for id: String in deaths:
		var sp := C.instance_species(id,"surface")
		produced+=C.corpse_limit(id,"surface")
		if event_totals.has(sp): event_totals[sp][deaths[id]["cause"]]+=1
	var consumed: int=initial_portions+produced-portions(game)-int(game.hunting.decayed_portions)
	var result := {"label":label,"planned_days":days,"actual_days":float(ticks)*DT/day_seconds,"day_seconds":day_seconds,"physics_hz":60,"ticks":ticks,"initial":initial_count,"final":species_counts(live(game)),"births":born,"migrations":migrants,"deaths":deaths,"events":event_totals,"birth_outcomes":game.birth_outcomes,"population_passes":game.population_passes,"population_site_checks":game.population_site_checks,"hunter_bites":hunter_bites,"modes_actor_seconds":modes,"corpse_portions_produced":produced,"corpse_portions_consumed":consumed,"corpse_portions_decayed":game.hunting.decayed_portions,"water_field_work":game.mob_runtime.water_work,"water_peak_usec":game.mob_runtime.water_peak_usec,"deer_escape_samples":deer_escape_samples,"deer_escape_blocked":deer_escape_blocked,"deer_peak_speed":deer_peak_speed,"deer_escape_min_gap":deer_escape_min_gap if is_finite(deer_escape_min_gap) else -1.0,"deer_hit_trace":deer_hit_trace,"remaining_portions":portions(game),"remaining_corpses":game.hunting.carcasses.size(),"dormant":game.dormant_mobs.size(),"wall_ms":float(Time.get_ticks_usec()-start_usec)/1000.0,"peak_decisions":game.mob_runtime.peak_decisions,"peak_workers":game.world.nav_peak_mob_workers,"total_decisions":game.mob_runtime.total_decisions,"total_paths":game.mob_runtime.total_paths,"failures":failures,"extinct":last_live.is_empty() and game.dormant_mobs.is_empty(),"daily":daily}
	if consumed<0 or game.mob_runtime.peak_decisions>C.DECISIONS_PER_TICK or game.world.nav_peak_mob_workers>C.MAX_MOB_NAV_WORKERS:
		failures+=1; push_error("FAIL: invariant budget or corpse accounting")
	result["failures"]=failures
	var output := OS.get_environment("TAMU_POPULATION_OUT")
	if not output.is_empty():
		var f := FileAccess.open(output,FileAccess.WRITE)
		if f!=null: f.store_string(JSON.stringify(result,"\t")); f.close()
		else: failures+=1; push_error("FAIL: cannot write report")
	var compact := result.duplicate()
	compact.erase("daily")
	print("POP_RESULT ",JSON.stringify(compact))
	print("POPULATION_FAILURES=",failures)
	game.queue_free(); await process_frame
	quit(0 if failures==0 else 1)
