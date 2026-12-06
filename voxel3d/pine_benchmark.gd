extends Node3D
## Isolated GPU/CPU rendering benchmark; never loads or saves a gameplay world.
const Pine = preload("res://voxel3d/pine_full.gd")
const Baker = preload("res://voxel3d/pine_impostor_baker.gd")
const CARD_SHADER = preload("res://voxel3d/pine_impostor.gdshader")
const VIEW_DIR := Vector3(1,1.0235,1)
const DETAIL = preload("res://voxel3d/pine_detail.png")
const BARK = preload("res://voxel3d/bark_detail.png")
const SHADER = preload("res://voxel3d/pine_benchmark.gdshader")
const COUNTS: Array[int] = [0,16,32,64,128,256,512,1024,2048,4096,8192,16384,32768]
const SPACING: float = 2.6
const LOG_PATH: String = "user://pine_impostor_benchmark.jsonl"
var mesh: ArrayMesh
var source_triangles: int = 0
var shadow_batch := MultiMesh.new()
var shadow_forest := MultiMeshInstance3D.new()
var color_image: Image
var shadow_image: Image
var card_mesh: QuadMesh
var shadow_mesh: QuadMesh
var card_basis: Basis
var shadow_basis: Basis
var falling: MeshInstance3D
var ready_baked: bool = false
var positions: PackedVector3Array = []
var batch := MultiMesh.new()
var forest := MultiMeshInstance3D.new()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var floor_mesh := PlaneMesh.new()
var floor_node := MeshInstance3D.new()
var status := Label.new()
var feedback := Label.new()
var last_result := Label.new()
var records: PackedStringArray = []
var stages: Array[int] = []
var stage: int = 0
var active: bool = false
var measuring: bool = false
var with_shadows: bool = false
var ci: bool = false
var ci_pass: int = 0
var manual_step: bool = false
var current_count: int = 0
var sample_start: int = 0
var previous_tick: int = 0
var warm_until: int = 0
var drawn_start: int = 0
var times := PackedFloat64Array()
var warm_seconds: float = 3.0
var measure_seconds: float = 5.0
var geometry_triangles: int = 0
var stage_resolution := Vector2i.ZERO
var best_30: int = -1
var best_60: int = -1

func _ready() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	ci = OS.get_cmdline_user_args().has("--pine-bench-ci")
	if ci:
		warm_seconds = 0.3
		measure_seconds = 0.8
	var build_start: int = Time.get_ticks_usec()
	mesh = Pine.build()
	for s: int in range(mesh.get_surface_count()):
		var arrays: Array = mesh.surface_get_arrays(s)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		source_triangles += int((indices.size() if not indices.is_empty() else positions.size()) / 3.0)
	if source_triangles != Pine.TRIANGLE_COUNT or mesh.get_surface_count() != 2:
		push_error("PINE_BENCH_WRONG_GEOMETRY: %d" % source_triangles)
		get_tree().quit(1)
		return
	var build_ms: float = (Time.get_ticks_usec()-build_start)/1000.0
	# Two shared opaque surfaces, no per-tree mesh generation or material copies.
	mesh.surface_set_material(0,_material(BARK,Color("#76624b"),119.0/255.0,0.5))
	mesh.surface_set_material(1,_material(DETAIL,Color("#53704a"),145.0/255.0,1.0))
	var world_env := WorldEnvironment.new()
	world_env.environment = Environment.new()
	world_env.environment.background_mode = Environment.BG_COLOR
	world_env.environment.background_color = Color("#777f70")
	world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.environment.ambient_light_color = Color("#e0dfca")
	world_env.environment.ambient_light_energy = 0.65
	add_child(world_env)
	sun.rotation_degrees = Vector3(-48,-40,0)
	sun.light_color = Color("#fff0d5")
	add_child(sun)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.far = 5000.0
	add_child(camera)
	camera.current = true
	floor_node.mesh = floor_mesh
	floor_node.rotation.y = PI/4.0
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("#68794c")
	floor_mat.roughness = 1.0
	floor_node.material_override = floor_mat
	floor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_node)
	# Render the source only twice, then free the offscreen viewports.
	var bake_start: int = Time.get_ticks_usec()
	color_image = await Baker.capture(self,mesh,VIEW_DIR,sun.basis,false)
	shadow_image = await Baker.capture(self,mesh,sun.basis.z,sun.basis,true)
	if color_image == null or shadow_image == null:
		push_error("PINE_BENCH_BAKE_FAILED")
		get_tree().quit(1)
		return
	card_mesh = Baker.card(color_image,CARD_SHADER)
	shadow_mesh = Baker.card(shadow_image,CARD_SHADER)
	geometry_triangles = 2
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = card_mesh
	forest.multimesh = batch
	forest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(forest)
	shadow_batch.transform_format = MultiMesh.TRANSFORM_3D
	shadow_batch.mesh = shadow_mesh
	shadow_forest.multimesh = shadow_batch
	shadow_forest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shadow_forest)
	shadow_basis = Basis.looking_at(-sun.basis.z,Vector3.UP)
	card_basis = Basis.looking_at(-VIEW_DIR,Vector3.UP)
	ready_baked = true
	_ui()
	_record({"event":"device","model":OS.get_model_name(),"os":OS.get_name(),"os_version":OS.get_version(),"cpu":OS.get_processor_name(),"gpu":RenderingServer.get_video_adapter_name(),"gpu_api":RenderingServer.get_video_adapter_api_version(),"renderer":RenderingServer.get_current_rendering_method(),"engine":Engine.get_version_info().get("string","unknown"),"vsync_reported":int(DisplayServer.window_get_vsync_mode()),"fps_limit":Engine.max_fps,"mesh_triangles":geometry_triangles,"mesh_surfaces":1,"source_mesh_triangles":source_triangles,"mesh_build_ms":build_ms,"bake_ms":(Time.get_ticks_usec()-bake_start)/1000.0,"texture_px":[Baker.SIZE.x,Baker.SIZE.y],"mode":"fixed-angle baked RGBA alpha scissor; 2 tris per standing tree; separate 2-tri shadow proxy when enabled; no gameplay terrain or collision; fixed baked lighting"})
	_configure(16)
	if ci:
		call_deferred("_ci_start")
	else:
		status.text = "2 üçgen / ağaç • 16 önizleme"
		last_result.text = "Otomatik test: 0–32.768 ağaç. Gölgeli ve gölgesiz ayrı."

func _material(texture: Texture2D, color: Color, ref_gray: float, uv_scale: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("detail_map",texture)
	mat.set_shader_parameter("base_color",color)
	mat.set_shader_parameter("reference_gray",ref_gray)
	mat.set_shader_parameter("uv_scale",uv_scale)
	return mat

func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for margin: String in ["left","right","top","bottom"]:
		root.add_theme_constant_override("margin_"+margin,12)
	layer.add_child(root)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(col)
	var top := PanelContainer.new()
	col.add_child(top)
	var info := VBoxContainer.new()
	top.add_child(info)
	var title := Label.new()
	title.text = "TAMU • IMPOSTOR TESTİ"
	title.add_theme_font_size_override("font_size",22)
	info.add_child(title)
	for label: Label in [status,last_result,feedback]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size",17)
		info.add_child(label)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	var row := HBoxContainer.new()
	col.add_child(row)
	_button(row,"Gölgesiz test",func(): _start(false))
	_button(row,"Gölgeli test",func(): _start(true))
	var row2 := HBoxContainer.new()
	col.add_child(row2)
	_button(row2,"Sonraki yoğunluk",_next_manual)
	_button(row2,"Durdur",_stop)
	_button(col,"Ağaç devir (3D)",_fall_one)
	_button(col,"LOGU KOPYALA",_copy_log)

func _button(parent: Control, title: String, action: Callable) -> void:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(0,54)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",18)
	b.pressed.connect(action)
	parent.add_child(b)

func _record(data: Dictionary) -> void:
	var line: String = JSON.stringify(data)
	records.append(line)
	print("PINE_BENCH ",line)
	var file := FileAccess.open(LOG_PATH,FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(records)+"\n")
	else:
		feedback.text = "Dosya kaydedilemedi; log panodan alınabilir."

func _copy_log() -> void:
	var report: String = "\n".join(records)
	DisplayServer.clipboard_set(report)
	feedback.text = "Log panoya kopyalandı (%d kayıt)." % records.size()

func _start(shadows: bool) -> void:
	if active:
		feedback.text = "Önce mevcut testi durdur."
		return
	with_shadows = shadows
	manual_step = false
	stages.assign([0,16,64] if ci else COUNTS)
	stage = 0
	best_30 = -1
	best_60 = -1
	_record({"event":"start","shadows":shadows,"warm_seconds":warm_seconds,"sample_seconds":measure_seconds,"counts":stages,"vsync_reported":int(DisplayServer.window_get_vsync_mode())})
	_begin_stage()

func _ci_start() -> void:
	_start(false)

func _next_manual() -> void:
	if active:
		feedback.text = "Mevcut ölçüm sürüyor."
		return
	var i: int = COUNTS.find(current_count)+1
	if i >= COUNTS.size():
		feedback.text = "En yüksek yoğunluk zaten seçildi."
		return
	manual_step = true
	stages.assign([COUNTS[i]])
	stage = 0
	best_30 = -1
	best_60 = -1
	_record({"event":"manual","shadows":with_shadows,"count":stages[0]})
	_begin_stage()

func _stop() -> void:
	if not active:
		return
	active = false
	measuring = false
	_record({"event":"stopped","count":current_count,"shadows":with_shadows,"reason":"user; incomplete stage discarded"})
	status.text = "Durduruldu. Tamamlanan ölçümler logda."

func _configure(count: int) -> void:
	_clear_falling()
	current_count = count
	var layout_count: int = maxi(16,count)
	var view: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = maxf(0.1,view.x/maxf(1.0,view.y))
	var cols: int = maxi(1,ceili(sqrt(float(layout_count)*aspect*0.59)))
	var rows: int = ceili(float(layout_count)/float(cols))
	var right := Vector3(1,0,-1).normalized()
	var depth := Vector3(1,0,1).normalized()
	batch.instance_count = count
	shadow_batch.instance_count = count if with_shadows else 0
	batch.visible_instance_count = count
	shadow_batch.visible_instance_count = shadow_batch.instance_count
	positions.resize(count)
	for i: int in range(count):
		var x: float = (float(i%cols)-float(cols-1)*0.5)*SPACING
		var z: float = (floorf(float(i)/float(cols))-float(rows-1)*0.5)*SPACING
		var p: Vector3 = right*x+depth*z
		positions[i] = p
		batch.set_instance_transform(i,Transform3D(card_basis,p+Baker.CENTER))
		if with_shadows:
			shadow_batch.set_instance_transform(i,Transform3D(shadow_basis,p+Baker.CENTER))
	# Widen the orthographic view, not the tree geometry. Every instance is framed.
	var width: float = float(cols-1)*SPACING+5.0
	var height: float = float(rows-1)*SPACING*0.586+7.0
	camera.size = maxf(14.0,maxf(width/aspect,height))*1.03
	var extent: float = float(maxi(cols,rows))*SPACING
	camera.position = Vector3(1,1.0235,1).normalized()*(extent+24.0)+Vector3(0,2,0)
	camera.look_at(Vector3(0,2,0),Vector3.UP)
	floor_mesh.size = Vector2(float(cols)*SPACING+6,float(rows)*SPACING+6)
	sun.shadow_enabled = with_shadows
	# For the stress pass cover the entire grove, including the zoomed-out stages.
	sun.directional_shadow_max_distance = camera.position.length()+extent+12.0
	shadow_forest.visible = with_shadows

func _all_framed() -> bool:
	var bounds: AABB = card_mesh.get_aabb()
	var view: Rect2 = get_viewport().get_visible_rect()
	for i: int in range(batch.instance_count):
		var t: Transform3D = batch.get_instance_transform(i)
		for j: int in range(8):
			var world: Vector3 = t*bounds.get_endpoint(j)
			if camera.is_position_behind(world) or not view.has_point(camera.unproject_position(world)):
				return false
	return true

func _begin_stage() -> void:
	_configure(stages[stage])
	stage_resolution = DisplayServer.window_get_size()
	status.text = "%d ağaç • %d üçgen • %s" % [current_count,current_count*geometry_triangles,"gölgeli" if with_shadows else "gölgesiz"]
	feedback.text = "Isınma, ardından ölçüm…"
	active = true
	measuring = false
	times.clear()
	warm_until = Time.get_ticks_usec()+int(warm_seconds*1000000.0)

func _process(_delta: float) -> void:
	if not active:
		return
	var now: int = Time.get_ticks_usec()
	if DisplayServer.window_get_size() != stage_resolution:
		active = false
		measuring = false
		_record({"event":"invalidated","reason":"window resized","count":current_count})
		status.text = "Çözünürlük değişti; testi yeniden başlat."
		if ci: get_tree().quit(1)
		return
	if not measuring:
		if now < warm_until:
			return
		if not _all_framed():
			active = false
			push_error("PINE_BENCH_FRAMING_FAILED")
			feedback.text = "Kamera kontrolü başarısız."
			if ci: get_tree().quit(1)
			return
		measuring = true
		sample_start = Time.get_ticks_usec()
		previous_tick = sample_start
		drawn_start = Engine.get_frames_drawn()
		feedback.text = "Ölçülüyor…"
		return
	var elapsed: float = (now-sample_start)/1000000.0
	times.append((now-previous_tick)/1000.0)
	previous_tick = now
	if elapsed >= measure_seconds:
		_finish_stage(elapsed)

func _percentile(sorted: PackedFloat64Array, p: float) -> float:
	return sorted[clampi(ceili(float(sorted.size())*p)-1,0,sorted.size()-1)]

func _finish_stage(elapsed: float) -> void:
	active = false
	measuring = false
	times.sort()
	var frames: int = Engine.get_frames_drawn()-drawn_start
	var fps: float = float(frames)/maxf(0.001,elapsed)
	var p95: float = _percentile(times,0.95)
	var p99: float = _percentile(times,0.99)
	if fps >= 30.0 and p95 <= 33.34: best_30 = maxi(best_30,current_count)
	if fps >= 60.0 and p95 <= 16.67: best_60 = maxi(best_60,current_count)
	var primitives: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var draws: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var gpu_bytes: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	_record({"event":"sample","trees_framed":current_count,"mesh_triangles":geometry_triangles,"tree_triangles_before_passes":current_count*geometry_triangles,"shadow_proxy_triangles":current_count*2 if with_shadows else 0,"source_mesh_triangles":source_triangles,"shadows":with_shadows,"shadow_max_distance_m":sun.directional_shadow_max_distance,"camera_size_m":camera.size,"window_px":[stage_resolution.x,stage_resolution.y],"viewport_px":[viewport_size.x,viewport_size.y],"seconds":elapsed,"drawn_frames":frames,"process_samples":times.size(),"fps":fps,"p95_ms":p95,"p99_ms":p99,"worst_ms":times[-1],"render_primitives_last_frame":primitives if primitives>0 else null,"draw_calls_last_frame":draws if draws>0 else null,"static_memory_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),"video_memory_bytes":gpu_bytes if gpu_bytes>0 else null})
	last_result.text = "%d ağaç: %.1f FPS | p95 %.1f ms\n30 FPS: %s | 60 FPS: %s" % [current_count,fps,p95,str(best_30) if best_30>=0 else "—",str(best_60) if best_60>=0 else "—"]
	if ci and frames < 1:
		push_error("PINE_BENCH_NO_DRAWN_FRAMES")
		get_tree().quit(1)
		return
	stage += 1
	var safety_stop: bool = (fps<5.0 or times[-1]>2000.0) and not ci
	if stage < stages.size() and not safety_stop:
		call_deferred("_begin_stage")
		return
	_record({"event":"finish","shadows":with_shadows,"stable_30_max":best_30 if best_30>=0 else null,"stable_60_max":best_60 if best_60>=0 else null,"reason":"safety stop (<5 FPS or >2 s frame)" if safety_stop else "completed"})
	feedback.text = "Güvenlik duruşu; istersen sonraki yoğunluğu elle ölç." if safety_stop else "Test bitti. Logu kopyala."
	if ci:
		ci_pass += 1
		if ci_pass == 1:
			call_deferred("_start",true)
		else:
			call_deferred("_ci_finish")

func _ci_finish() -> void:
	_copy_log()
	if DisplayServer.clipboard_get() != "\n".join(records):
		push_error("PINE_BENCH_CLIPBOARD_FAILED")
		get_tree().quit(1)
		return
	await RenderingServer.frame_post_draw
	var dir: String = ProjectSettings.globalize_path("res://voxel-captures")
	DirAccess.make_dir_recursive_absolute(dir)
	var result: Error = get_viewport().get_texture().get_image().save_png(dir+"/pine-benchmark.png")
	if result != OK:
		push_error("PINE_BENCH_CAPTURE_FAILED")
		get_tree().quit(1)
		return
	if color_image.save_png(dir+"/pine-impostor-rgba.png") != OK or shadow_image.save_png(dir+"/pine-impostor-shadow.png") != OK:
		push_error("PINE_BENCH_BAKE_SAVE_FAILED")
		get_tree().quit(1)
		return
	_fall_one()
	if not is_instance_valid(falling) or batch.visible_instance_count != current_count-1 or shadow_batch.visible_instance_count != current_count-1 or falling.mesh != mesh:
		push_error("PINE_BENCH_SWAP_FAILED")
		get_tree().quit(1)
		return
	await get_tree().create_timer(1.1).timeout
	await RenderingServer.frame_post_draw
	if absf(falling.rotation.z) < 1.0 or get_viewport().get_texture().get_image().save_png(dir+"/pine-impostor-fall.png") != OK:
		push_error("PINE_BENCH_FALL_FAILED")
		get_tree().quit(1)
		return
	_configure(16)
	if is_instance_valid(falling) or batch.visible_instance_count != 16:
		push_error("PINE_BENCH_RESET_FAILED")
		get_tree().quit(1)
		return
	print("PINE_BENCH_CI_OK")
	get_tree().quit()

func _clear_falling() -> void:
	if is_instance_valid(falling):
		falling.queue_free()
		falling = null

func _fall_one() -> void:
	if active or not ready_baked or current_count == 0 or is_instance_valid(falling):
		feedback.text = "Ölçüm dışında, en az bir ağaç varken dene."
		return
	# Choose the closest central tree by projected position, once, not per frame.
	var center: Vector2 = get_viewport().get_visible_rect().get_center()
	var selected: int = 0
	var closest: float = INF
	for i: int in range(positions.size()):
		var d: float = camera.unproject_position(positions[i]+Baker.CENTER).distance_squared_to(center)
		if d < closest:
			closest = d
			selected = i
	var last: int = current_count-1
	if selected != last:
		batch.set_instance_transform(selected,batch.get_instance_transform(last))
		if with_shadows:
			shadow_batch.set_instance_transform(selected,shadow_batch.get_instance_transform(last))
	batch.visible_instance_count = last
	if with_shadows:
		shadow_batch.visible_instance_count = last
	falling = MeshInstance3D.new()
	falling.mesh = mesh
	falling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if with_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(falling)
	falling.position = positions[selected]
	var tween := create_tween().bind_node(falling)
	tween.tween_property(falling,"rotation:z",-PI*0.48,0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_record({"event":"swap_to_3d","tree_index":selected,"standing_impostors":last,"dynamic_source_triangles":source_triangles,"shadow_proxies":last if with_shadows else 0})
	feedback.text = "1 gerçek 3D ağaç devriliyor. Sonraki test sıfırlar."
