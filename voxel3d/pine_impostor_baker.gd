extends RefCounted
## Bake one fixed-view RGBA from the actual approved source mesh. No imported art.
const SIZE := Vector2i(384,512)
const HEIGHT: float = 4.6
const WIDTH: float = HEIGHT*0.75
const CENTER := Vector3(0,2,0)

static func capture(host: Node, source: Mesh, direction: Vector3, sun_basis: Basis, shadow_bake: bool) -> Image:
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(viewport)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0,0,0,0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#e0dfca")
	env.environment.ambient_light_energy = 0.65
	viewport.add_child(env)
	var light := DirectionalLight3D.new()
	light.basis = sun_basis
	light.light_color = Color("#fff0d5")
	light.shadow_enabled = not shadow_bake
	light.directional_shadow_max_distance = 24.0
	viewport.add_child(light)
	var model := MeshInstance3D.new()
	model.mesh = source
	viewport.add_child(model)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = HEIGHT
	cam.far = 24.0
	viewport.add_child(cam)
	cam.position = CENTER+direction.normalized()*8.0
	cam.look_at(CENTER,Vector3.UP)
	cam.current = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = viewport.get_texture().get_image()
	viewport.queue_free()
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	var rect: Rect2i = img.get_used_rect()
	if rect.size.x < 20 or rect.size.y < 20 or rect.position.x <= 0 or rect.position.y <= 0 or rect.end.x >= SIZE.x or rect.end.y >= SIZE.y:
		return null
	img.fix_alpha_edges()
	img.generate_mipmaps()
	return img

static func card(img: Image, shader: Shader) -> QuadMesh:
	var result := QuadMesh.new()
	result.size = Vector2(WIDTH,HEIGHT)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tree_image",ImageTexture.create_from_image(img))
	result.material = mat
	return result
