extends SceneTree
const Visual = preload("res://voxel3d/kabuk_sirti.gd")
const Population = preload("res://voxel3d/kabuk_sirti_population.gd")
const World = preload("res://voxel3d/world.gd")
const Hunting = preload("res://voxel3d/hunting.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: "+label)
	else: failures+=1; push_error("FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var a := Visual.new(); root.add_child(a)
	await process_frame
	check(a.model!=null and Visual.shared_mesh!=null,"approved native mesh loaded")
	if a.model==null: quit(1); return
	check(Visual.shared_mesh.surface_get_array_index_len(0)==1844*3 and Visual.data["plates"].size()==14,"1844 original triangles and 14 plates")
	check(Visual.data["clips"].size()==12 and Visual.data["clips"].has("step_up") and Visual.data["clips"].has("step_down") and Visual.data["max_quant_error_mm"]<0.5 and Visual.data["max_dedup_error_mm"]<0.001,"eight approved clips, two turns, two terrain clips, sub-mm baked quantization")
	var skin := Visual.skin_texture.get_image(); skin.clear_mipmaps(); skin.convert(Image.FORMAT_RGBA8)
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(skin.get_data())
	check(hash.finish().hex_encode()=="ed094d0c9262e94fdcc7b0ebcc6cc9e1d834ea2504b55994776db7cd418b4dbc","exact approved RGBA texture")
	for name: String in ["idle","walk","trot","charge","graze","threat"]:
		for i: int in range(180): a.advance(1.0/60.0,name,float(Visual.data["clips"][name]["speed"]))
		check(a.clip==name and a.current.x>=0.0 and a.current.y<479,"clip "+name)
	for alternative: int in [1,2]:
		var b := Visual.new(); root.add_child(b); b.die(alternative)
		b.advance(2.0,"idle"); var sample := b.current; b.advance(2.0,"idle")
		check(b.dead and b.death_time==1.8 and b.current==sample and b.clip==("death_side" if alternative==1 else "death_collapse"),"death alternative "+str(alternative))
		b.queue_free()
	check(float(Visual.data["turn_sole_slide_mm"])<0.001 and float(Visual.data["turn_min_clearance_mm"])>120.0,"turn sole lock and separation in source bake")
	for name: String in ["turn_left","turn_right"]:
		for i: int in range(90): a.advance(1.0/60.0,name,1.0)
		check(a.clip==name and a.current.x>=479.0 and a.current.y<525.0,"turn clip "+name)
	# Baked shader has no independent leg correction. Measure the mismatch
	# when its exact sampled support feet straddle a one-voxel ledge.
	var step_visual := Visual.new(); root.add_child(step_visual)
	var split_frames := 0; var peak_relief := 0.0
	var at := Vector3(0,0,-1.1)
	for frame: int in range(360):
		var distance := 0.45/60.0
		at.z+=distance
		step_visual.advance_motion(1.0/60.0,"walk",distance,0.0)
		var low := INF; var high := -INF; var supports := 0
		for leg: int in range(4):
			if not step_visual.foot_supported(leg): continue
			var p := at+step_visual.foot_centre(leg)
			var ground := 0.2 if p.z>=0.0 else 0.0
			low=minf(low,ground); high=maxf(high,ground); supports+=1
		if supports>=2 and high>low:
			split_frames+=1; peak_relief=maxf(peak_relief,high-low)
	print("KABUK_STEP_METRICS ",JSON.stringify({"split_support_frames":split_frames,"peak_ground_relief":peak_relief}))
	check(split_frames>0 and is_equal_approx(peak_relief,0.2),"baked support feet straddle a 20cm ledge; flat-only gate required")
	step_visual.queue_free()
	a.detach_plate(3); check(a.broken_mask==8,"individual plate mask")
	var world := World.new(); root.add_child(world); world.setup(20261205,false,{},false)
	var population := Population.new(); population.name="KabukSirtiPopulation"; world.add_child(population); var removed := {}; population.setup(world,removed,Vector2i.ZERO,20261205)
	check(not population.animals.is_empty(),"real surface population")
	check(population.animals.size()>=3 and population.animals.size()<=Population.HERD_SIZE,"real age-mixed herd on reference seed")
	var hunt := Hunting.new(); world.add_child(hunt); hunt.setup(world,[population],{})
	var first := "surface:kabuk_sirti:0"
	var young := "surface:kabuk_sirti:1"
	var old := "surface:kabuk_sirti:2"
	if population.animals.has(first) and population.animals.has(young) and population.animals.has(old):
		var adult: Dictionary=population.animals[first]
		var calf: Dictionary=population.animals[young]
		var elder: Dictionary=population.animals[old]
		check(adult["age"]=="adult" and calf["age"]=="juvenile" and elder["age"]=="old","stable age classes by instance ID")
		check(calf["health"]<elder["health"] and elder["health"]<adult["health"],"age-specific health")
		var adult_body: StaticBody3D=adult["body"]
		var calf_body: StaticBody3D=calf["body"]
		check(calf_body.get_meta("herd_id")==adult_body.get_meta("herd_id"),"same herd metadata")
		check(population.prey_vulnerability("missing")<0.0,"invalid prey rejected")
		var before_score := population.prey_vulnerability(first)
		var adult_health: float=adult["health"]
		adult["health"]=adult_health*0.2
		check(population.prey_vulnerability(first)>before_score,"wounds increase prey vulnerability")
		adult["health"]=adult_health
		check(population.prey_vulnerability(young)>population.prey_vulnerability(first) or population.prey_vulnerability(old)>population.prey_vulnerability(first),"age influences prey vulnerability")
		for phase: Vector2 in [Vector2(0,0),Vector2(25,1),Vector2(40,2),Vector2(55,3)]:
			population.routine_time=phase.x
			check(population.routine()==["food","wander","water","rest"][int(phase.y)],"shared routine phase "+str(phase.x))
		population.routine_time=0.0
		population.perceive(adult_body.position)
		check(population.alarm_time>0.0 and population.threat_at==adult_body.position,"one shared herd alarm")
		population.decide(young,calf,adult_body.position)
		check(calf["state"] in ["retreat","alert"],"juvenile flees or alerts; never defends")
		var next_cell: Vector2i=calf["target"]
		if next_cell!=calf["cell"]:
			check(world.center(next_cell).distance_to(population.threat_at)>calf_body.position.distance_to(population.threat_at),"retreat increases distance from threat")
		var origin := adult_body.position
		population.perceive(origin+Vector3(2,0,0),{"other":origin+Vector3(-2,0,0)})
		check(population.danger(origin+Vector3(0,0,2),origin)<population.danger(origin,origin),"lateral escape reduces pressure from both hunters")
		var calf_health: float=calf["health"]
		var calf_pos := calf_body.position
		calf_body.position=adult_body.position+Vector3(20,0,0)
		check(not population.juvenile_near(first,adult_body.position),"distant calf is not defended")
		calf_body.position=adult_body.position+Vector3(1,0,0)
		calf["health"]=0.0
		check(not population.juvenile_near(first,adult_body.position),"dead calf is not defended")
		calf["health"]=calf_health; calf_body.position=calf_pos
		for member_id: Variant in population.animals:
			var member: Dictionary=population.animals[member_id]
			member["route"].clear(); member["target"]=member["cell"]
		var hit := population.hurt(first,1.0,adult_body.position+Vector3(3,0,0))
		check(hit.get("ok",false) and population.alarm_time>0.0 and population.threat_at==adult_body.position+Vector3(3,0,0),"damage reports remembered threat")
	if not population.animals.is_empty():
		var id: String=population.animals.keys()[0]
		check(id=="surface:kabuk_sirti:0" and world.objects.has(id),"stable ID and pick registration")
		var result := population.hurt(id,300.0,Vector3.ZERO)
		check(result.get("dead",false) and removed.has(id) and not world.objects.has(id),"lethal damage persists and disables picking")
		check(not population.hurt(id,1.0,Vector3.ZERO).get("ok",false),"no duplicate lethal hit")
		population.render(2.0,1.0,false)
		check(population.animals[id]["visual"].death_time==1.8,"population corpse hold")
		check(hunt.carcasses.has(id) and int(hunt.carcasses[id]["portions"])==3,"death leaves food, not instant loot")
		# Save data uses JSON-safe cell coordinates and remaining servings.
		var roundtrip: Variant=JSON.parse_string(JSON.stringify(hunt.carcasses))
		var dead_body: Node3D=population.animals[id]["body"]
		dead_body.queue_free()
		population.animals.erase(id)
		hunt.setup(world,[population],roundtrip)
		check(population.animals.has(id) and float(population.animals[id]["health"])==0.0 and population.animals[id]["visual"].death_time==1.8 and not world.objects.has(id),"saved carcass restores dead, settled and non-harvestable")
		var corpse: Vector3=hunt.corpse_at(id)
		var spot := world.cell_at(corpse)
		var strong := Node3D.new(); world.add_child(strong); strong.position=world.center(spot)
		var weak := Node3D.new(); world.add_child(weak); weak.position=strong.position
		check(hunt.register("strong",strong,"pack_a",false,80.0,1.5,10.0),"register actual hunt agent")
		check(hunt.register("weak",weak,"pack_b",true,20.0,1.5,6.0),"register scavenger")
		hunt.plan("strong",{}, {},Vector3(1000,0,1000),100.0)
		hunt.plan("weak",{}, {},Vector3(1000,0,1000),100.0)
		check(hunt.hunters["strong"]["mode"]=="contest" and hunt.hunters["weak"]["mode"]=="watch","strong contests; weaker waits")
		hunt.tick(0.36,Vector3(1000,0,1000),100.0)
		check(float(hunt.hunters["weak"]["health"])<20.0,"actual contest damages rival")
		# Fixture positions: weak has yielded; only the stronger can eat now.
		weak.position=strong.position+Vector3(0,0,5)
		hunt.elapsed+=1.1
		hunt.tick(0.36,Vector3(1000,0,1000),100.0)
		check(int(hunt.carcasses[id]["portions"])==2,"feeding consumes one portion through actual tick")
		check(not hunt.eat("strong",id),"sated hunter cannot consume twice")
		weak.position=corpse
		check(hunt.eat("weak",id) and int(hunt.carcasses[id]["portions"])==1,"scavenger can feed after rival is sated")
		hunt.elapsed+=Hunting.MEAL+1.0
		check(hunt.eat("strong",id) and not hunt.carcasses.has(id) and not population.animals.has(id) and removed.has(id),"last portion removes corpse, never respawns prey")
		hunt.noise(strong.position)
		check(hunt.nearest_noise(strong.position+Vector3(14,0,0))==strong.position,"sound attracts outside smell radius")
		check(hunt.nearest_noise(strong.position+Vector3(30,0,0))==strong.position+Vector3(30,0,0),"distant sound ignored")
		var live := hunt.prey()
		if not live.is_empty():
			var target: String=live.keys()[0]
			var prey_at: Vector3=live[target]["body"].position
			# Two test actors use the real shared plan on the same living prey.
			strong.position=prey_at+Vector3(2.5,0,0)
			weak.position=prey_at+Vector3(4.0,0,0)
			hunt.elapsed+=Hunting.MEAL+1.0
			hunt.hunters["weak"]["scavenger"]=false
			hunt.hunters["weak"]["pack"]="pack_a"
			var shared: Dictionary={}
			var one: Dictionary={}
			one[target]=live[target]
			hunt.plan("strong",one,shared,Vector3(1000,0,1000),100.0)
			hunt.plan("weak",one,shared,Vector3(1000,0,1000),100.0)
			check(hunt.hunters["strong"]["target"]==target and hunt.hunters["weak"]["target"]==target,"pack shares a live prey target")
			check(hunt.hunters["strong"]["mode"]=="chase" and hunt.hunters["weak"]["mode"]=="intercept","nearest pack member drives, second intercepts")
		hunt.hurt("weak",1000.0,strong.position)
		check(int(hunt.hunters["weak"].get("portions",0))==2 and hunt.nearest_carcass(weak.position)=="weak","defeated predator becomes edible remains")
		strong.position=weak.position
		check(hunt.eat("strong","weak"),"predator carcass first serving")
		hunt.elapsed+=Hunting.MEAL+1.0
		check(hunt.eat("strong","weak") and int(hunt.hunters["weak"]["portions"])==0,"predator carcass depleted")
		await process_frame
		hunt.plan("weak",{}, {},Vector3(1000,0,1000),100.0)
		check(hunt.hunters["weak"]["mode"]=="death","freed dead actor cannot plan again")
	# Use actual approved visual/HP records for a second group fixture.
	# The terrain site is selected by its own provider; no shared alarm/home.
	var other_group := Population.new(); world.add_child(other_group)
	other_group.setup(world,removed,Vector2i(-22,0),20262214,1)
	check(other_group.mob_group()=="surface:kabuk_sirti:herd:1","stable second herd")
	# A small terrain can lack five legal slots. Exercise routing with a
	# legal existing footprint if no complete second herd could be placed.
	if other_group.animals.is_empty():
		for candidate: Vector2i in [Vector2i(-22,0),Vector2i(0,-22),Vector2i(22,0),Vector2i(0,22)]:
			for z: int in range(-8,9):
				for x: int in range(-8,9):
					var cell := candidate+Vector2i(x,z)
					if not other_group.site_ok(cell,""): continue
					other_group.spawn("surface:kabuk_sirti:5",cell)
					if not other_group.animals.is_empty(): break
				if not other_group.animals.is_empty(): break
			if not other_group.animals.is_empty(): break
	check(not other_group.animals.is_empty(),"second group has actual mob")
	hunt.setup(world,[population,other_group],hunt.carcasses)
	check(hunt.population_for("surface:kabuk_sirti:0")==population and hunt.population_for("surface:kabuk_sirti:5")==other_group,"group-specific corpse/attack provider")
	if not other_group.animals.is_empty():
		var second_id: String=other_group.animals.keys()[0]
		var member: Dictionary=other_group.animals[second_id]
		check(member["body"].get_meta("herd_id")!=population.mob_group(),"independent herd metadata")
		var unchanged_home := other_group.herd_home
		var conflicting := other_group.capture_live_record(second_id)
		conflicting["home"]=[unchanged_home.x+1,unchanged_home.y]
		check(not other_group.restore_live(second_id,conflicting) and other_group.herd_home==unchanged_home,"failed duplicate restore cannot mutate shared herd home")
		population.alarm_time=0.0; other_group.alarm_time=0.0
		other_group.raise_alarm(member["body"].position)
		check(population.alarm_time==0.0 and other_group.alarm_time>0.0,"alarm stays local to group")
		other_group.hurt(second_id,1000.0,Vector3.ZERO)
		check(removed.has(second_id) and hunt.carcasses.has(second_id) and not population.animals.has(second_id),"second group death stays in its own provider")
	world.queue_free(); a.queue_free(); await process_frame
	print("KABUK_SIRTI_FAILURES=",failures)
	quit(0 if failures==0 else 1)
