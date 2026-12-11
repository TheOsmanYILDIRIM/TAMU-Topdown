extends Control
# Full-screen mobile modal. Draft only until Apply; no world edits while open.
signal accepted(value: Dictionary)
signal dismissed
const Appearance = preload("res://voxel3d/appearance.gd")
const Character = preload("res://voxel3d/character.gd")
var draft: Dictionary
var avatar: Character
var camera: Camera3D
var viewport: SubViewport
var labels: Dictionary = {}
var swatches: Dictionary = {}
var angle := -0.45
var closeup := false
var ready_ui := false
var preview_clip := ""
var preview_time := 0.0
var preview_disk: CylinderMesh

func setup(value: Dictionary) -> void:
	draft=Appearance.canonical(value)

func panel_style(bg: Color, border: Color, radius: int=12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color=bg
	s.border_color=border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left=12
	s.content_margin_right=12
	s.content_margin_top=8
	s.content_margin_bottom=8
	return s

func text_label(value: String, size_px: int, color: Color) -> Label:
	var lab := Label.new()
	lab.text=value
	lab.add_theme_font_size_override("font_size",size_px)
	lab.add_theme_color_override("font_color",color)
	return lab

func action(parent: Control, caption: String, fn: Callable, primary: bool=false) -> Button:
	var b := Button.new()
	b.text=caption
	b.custom_minimum_size=Vector2(48,48)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_stylebox_override("normal",panel_style(Color("#b49b61") if primary else Color("#303c34"),Color("#d2b879") if primary else Color("#526051"),8))
	b.add_theme_stylebox_override("pressed",panel_style(Color("#776744"),Color("#d2b879"),8))
	if primary: b.add_theme_color_override("font_color",Color("#172019"))
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func _ready() -> void:
	if draft.is_empty(): draft=Appearance.defaults()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color=Color("#18241f")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left","right","top","bottom"]: margins.add_theme_constant_override("margin_"+side,18)
	add_child(margins)
	var main := VBoxContainer.new()
	main.add_theme_constant_override("separation",10)
	margins.add_child(main)
	var header := HBoxContainer.new()
	main.add_child(header)
	var title := text_label("TAMU  /  Karakter",28,Color("#eee2c9"))
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var back := action(header,"Kapat",func(): dismissed.emit())
	back.size_flags_horizontal=Control.SIZE_SHRINK_END
	var sub := text_label("GÖRÜNÜMÜNÜ SEÇ",14,Color("#b9ab86"))
	main.add_child(sub)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	main.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation",10)
	scroll.add_child(stack)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel",panel_style(Color("#24372e"),Color("#586b55")))
	stack.add_child(frame)
	var preview_box := VBoxContainer.new()
	frame.add_child(preview_box)
	var container := SubViewportContainer.new()
	container.custom_minimum_size=Vector2(0,340)
	container.stretch=true
	preview_box.add_child(container)
	viewport=SubViewport.new()
	viewport.own_world_3d=true
	viewport.size=Vector2i(460,340)
	viewport.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	container.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("#34473b")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("#e7dfc9")
	env.environment.ambient_light_energy=0.7
	stage.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-42,-35,0)
	light.light_color=Color("#fff0d9")
	light.light_energy=1.0
	stage.add_child(light)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees=Vector3(-25,150,0)
	rim.light_energy=0.32
	stage.add_child(rim)
	var plinth := MeshInstance3D.new()
	var disk := CylinderMesh.new()
	disk.top_radius=0.53
	disk.bottom_radius=0.59
	disk.height=0.09
	disk.radial_segments=12
	plinth.mesh=disk
	preview_disk=disk
	var ground := StandardMaterial3D.new()
	ground.albedo_color=Color("#65715a")
	ground.roughness=1
	plinth.material_override=ground
	plinth.position.y=-0.045
	stage.add_child(plinth)
	avatar=Character.new()
	stage.add_child(avatar)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	camera.current=true
	# Preview is the real runtime rig, not an image.
	var rotate := HBoxContainer.new()
	preview_box.add_child(rotate)
	action(rotate,"↶",func(): angle-=PI/4; update_camera())
	action(rotate,"Yakın / Uzak",func(): closeup=not closeup; update_camera())
	action(rotate,"↷",func(): angle+=PI/4; update_camera())
	make_animation_preview(preview_box)
	make_selector(stack,"Saç","hair",Appearance.HAIR)
	make_palette(stack,"Saç rengi","hair_color")
	make_selector(stack,"Sakal / Bıyık","beard",Appearance.BEARD)
	make_palette(stack,"Sakal rengi","beard_color")
	var footer := HBoxContainer.new()
	main.add_child(footer)
	action(footer,"Rastgele",randomize_draft)
	action(footer,"Uygula",func(): accepted.emit(draft.duplicate(true)),true)
	var note := text_label("Dünya kaydında saklanır · Ayarlar > Kaydet",13,Color("#b9c4b1"))
	note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	main.add_child(note)
	ready_ui=true
	update_camera()
	refresh_preview()

func make_animation_preview(parent: Control) -> void:
	var options := OptionButton.new()
	options.custom_minimum_size=Vector2(0,48)
	options.add_item("Animasyon önizleme / Duruş")
	options.set_item_metadata(0,"")
	var captions := {"jump":"Zıplama","fall":"Düşme ve iniş","crouch":"Çömelme","dash":"İleri atılma","dodge_left":"Sola kaçınma","dodge_right":"Sağa kaçınma","back":"Geri kaçınma","step":"20 cm basamak","axe":"Balta","pick":"Kazma","hammer":"Çekiç","pickup":"Yerden toplama","slash":"Kılıç yatay","diagonal":"Kılıç çapraz","stab":"Kılıç saplama","bow":"Yay","spear":"Mızrak","farm_hoe":"Çapalama","farm_seed":"Ekim","farm_water":"Sulama","farm_harvest":"Hasat","craft":"Üretim","build":"İnşaat","carry":"Yük taşıma","block":"Kalkanla blok","parry":"Savuşturma","hit":"Darbe alma","death":"Ölüm","idle":"Doğal bekleme","listen_left":"Solda ses","listen_right":"Sağda ses","search":"Çevreyi tara","startle":"İrkilme","guard":"Tetikte bekle","relax":"Rahatlama","swim":"Yüzme","tread":"Suda bekleme"}
	for name: String in captions:
		if Character.ActionPlayer.duration(name)>0.0:
			options.add_item(String(captions[name]))
			options.set_item_metadata(options.item_count-1,name)
	options.item_selected.connect(func(index: int):
		preview_clip=String(options.get_item_metadata(index))
		preview_time=0.0
		closeup=false
		avatar.position=Vector3.ZERO
		avatar.rig.reset_bone_poses()
		avatar.action_player.clear_props()
		preview_disk.top_radius=0.53 if preview_clip.is_empty() else 1.8
		preview_disk.bottom_radius=0.59 if preview_clip.is_empty() else 1.86
		update_camera())
	parent.add_child(options)
	parent.add_child(text_label("Yalnız önizleme · oyun mekaniği veya kayıt değişmez",12,Color("#b9c4b1")))

func _process(delta: float) -> void:
	if not ready_ui or preview_clip.is_empty(): return
	var length := Character.ActionPlayer.duration(preview_clip)
	if length<=0.0: return
	preview_time=fposmod(preview_time+minf(delta,0.1),length+0.35)
	var state := avatar.action_player.apply_exact(preview_clip,minf(preview_time,length))
	if state.is_empty(): return
	avatar.position=state["root"]
	update_camera()

func make_selector(parent: Control, heading: String, key: String, choices: Array) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",panel_style(Color("#223029"),Color("#435447")))
	parent.add_child(card)
	var col := VBoxContainer.new()
	card.add_child(col)
	col.add_child(text_label(heading,16,Color("#d8c8a4")))
	var row := HBoxContainer.new()
	col.add_child(row)
	var prev := action(row,"‹",func(): cycle(key,-1,choices.size()))
	prev.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	var label := text_label("",18,Color("#f1e8d5"))
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(label)
	labels[key]=label
	var next := action(row,"›",func(): cycle(key,1,choices.size()))
	next.size_flags_horizontal=Control.SIZE_SHRINK_END

func make_palette(parent: Control, heading: String, key: String) -> void:
	var col := VBoxContainer.new()
	parent.add_child(col)
	var label := text_label(heading,15,Color("#d8c8a4"))
	col.add_child(label)
	labels[key]=label
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",5)
	col.add_child(row)
	var buttons: Array[Button]=[]
	for i: int in range(Appearance.COLORS.size()):
		var b := Button.new()
		b.custom_minimum_size=Vector2(0,46)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.focus_mode=Control.FOCUS_NONE
		b.tooltip_text=Appearance.COLOR_NAMES[i]
		b.pressed.connect(func(): draft[key]=i; refresh_preview())
		row.add_child(b)
		buttons.append(b)
	swatches[key]=buttons

func cycle(key: String, amount: int, size_count: int) -> void:
	draft[key]=posmod(int(draft[key])+amount,size_count)
	refresh_preview()

func randomize_draft() -> void:
	draft["hair"]=randi_range(0,Appearance.HAIR.size()-1)
	draft["beard"]=randi_range(0,Appearance.BEARD.size()-1)
	draft["hair_color"]=randi_range(0,Appearance.COLORS.size()-1)
	draft["beard_color"]=draft["hair_color"]
	refresh_preview()

func update_camera() -> void:
	var focus := Vector3(0,1.32 if closeup else 0.85,0)
	if is_instance_valid(avatar): focus+=avatar.position
	camera.size=0.73 if closeup else (2.65 if not preview_clip.is_empty() else 2.02)
	camera.position=focus+Vector3(sin(angle)*3.0,0.22 if closeup else 0.62,cos(angle)*3.0)
	camera.look_at(focus,Vector3.UP)

func refresh_preview() -> void:
	if not ready_ui: return
	Appearance.apply(avatar.rig,draft)
	for key: String in ["hair","beard"]:
		var values: Array=Appearance.HAIR if key=="hair" else Appearance.BEARD
		var label: Label=labels[key]
		label.text="%s  ·  %d/%d"%[values[int(draft[key])],int(draft[key])+1,values.size()]
	for key: String in ["hair_color","beard_color"]:
		var label: Label=labels[key]
		label.text=("Saç rengi" if key=="hair_color" else "Sakal rengi")+"  ·  "+Appearance.COLOR_NAMES[int(draft[key])]
		var buttons: Array=swatches[key]
		for i: int in range(buttons.size()):
			var b: Button=buttons[i]
			var style := panel_style(Color(Appearance.COLORS[i]),Color("#f5dd91") if i==int(draft[key]) else Color("#63715f"),8)
			style.set_border_width_all(3 if i==int(draft[key]) else 1)
			b.add_theme_stylebox_override("normal",style)
			b.add_theme_stylebox_override("pressed",style)
			b.add_theme_stylebox_override("hover",style)
			b.text="✓" if i==int(draft[key]) else ""

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismissed.emit()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and ready_ui: dismissed.emit()
