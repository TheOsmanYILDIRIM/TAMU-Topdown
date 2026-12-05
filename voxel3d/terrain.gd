extends VoxelGeneratorScript
const S = preload("res://voxel3d/scale.gd")
const CHANNEL: int = VoxelBuffer.CHANNEL_TYPE
var cave: bool = false
## Immutable snapshot while worker threads generate terrain.
var edits: Dictionary = {}
var hills := FastNoiseLite.new()
var ridges := FastNoiseLite.new()
var biome := FastNoiseLite.new()

func configure(seed_number: int, is_cave: bool, delta: Dictionary = {}) -> void:
	cave = is_cave
	edits = delta.duplicate(true)
	hills.seed = seed_number
	hills.noise_type = FastNoiseLite.TYPE_PERLIN
	hills.frequency = 0.045
	hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	hills.fractal_octaves = 3
	hills.domain_warp_enabled = true
	hills.domain_warp_amplitude = 5.0
	hills.domain_warp_frequency = 0.035
	ridges.seed = seed_number + 11
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX
	ridges.frequency = 0.07
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 2
	biome.seed = seed_number + 23
	biome.noise_type = FastNoiseLite.TYPE_CELLULAR
	biome.frequency = 0.035

func inside(p: Vector2i) -> bool:
	return S.valid_voxel(p)

func base_height(p: Vector2i) -> int:
	var m := (Vector2(p)+Vector2(0.5,0.5))*S.VOXEL_M
	if cave:
		if maxf(absf(m.x),absf(m.y))>28.0:
			return S.MAX_HEIGHT
		return 8 if m.length()<6.0 else clampi(roundi(8.0+hills.get_noise_2d(m.x,m.y)*3.0),6,10)
	# Preserve a flat starting clearing, blend its edges instead of creating a cliff.
	var n := hills.get_noise_2d(m.x,m.y)
	var ridge := ridges.get_noise_2d(m.x,m.y)
	var h := clampf(7.0+n*10.0+ridge*2.0,4.0,float(S.MAX_HEIGHT))
	return clampi(roundi(lerpf(10.0,h,smoothstep(6.0,10.0,m.length()))),1,S.MAX_HEIGHT)

func height_at(p: Vector2i) -> int:
	return clampi(base_height(p)+int(edits.get(S.key(S.nav_from_voxel(p)),0)),1,S.MAX_HEIGHT)

func type_at(p: Vector2i,y: int,h: int) -> int:
	if y<0 or y>=h or not inside(p):
		return 0
	if y==0:
		return 3
	if cave:
		return 3 if y<h-1 else 5
	if y<h-1:
		return 2
	if h<=S.WATER_HEIGHT:
		return 4
	var m := Vector2(p)*S.VOXEL_M
	return 6 if biome.get_noise_2d(m.x,m.y)<-0.42 else 1

func _get_used_channels_mask() -> int:
	return 1 << CHANNEL

func _generate_block(buffer: VoxelBuffer,origin: Vector3i,lod: int) -> void:
	var size := buffer.get_size()
	if lod!=0 or origin.y>=S.MAX_HEIGHT or origin.y+size.y<=0:
		return
	for z: int in range(size.z):
		for x: int in range(size.x):
			var p := Vector2i(origin.x+x,origin.z+z)
			if not inside(p):
				continue
			var h := height_at(p)
			var top := type_at(p,h-1,h)
			for y: int in range(maxi(0,-origin.y),mini(size.y,h-origin.y)):
				var gy := origin.y+y
				var material := 3 if gy==0 else (top if gy==h-1 else (3 if cave else 2))
				buffer.set_voxel(material,x,y,z,CHANNEL)
