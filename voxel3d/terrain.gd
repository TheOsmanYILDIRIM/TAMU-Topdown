extends VoxelGeneratorScript
## One 2D sample per X/Z column. All air above the surface and below a shallow floor.
const LIMIT: int = 32
const CHANNEL: int = VoxelBuffer.CHANNEL_TYPE
const WATER: int = 1
var seed_value: int = 20261205
var cave: bool = false
var edits: Dictionary = {}
var hills := FastNoiseLite.new()
var ridges := FastNoiseLite.new()
var biome := FastNoiseLite.new()

func configure(seed_number: int, is_cave: bool, delta: Dictionary = {}) -> void:
	seed_value = seed_number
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

static func key(p: Vector2i) -> String:
	return "%d:%d" % [p.x, p.y]

func inside(p: Vector2i) -> bool:
	return absi(p.x) < LIMIT and absi(p.y) < LIMIT

func base_height(p: Vector2i) -> int:
	if cave:
		if absi(p.x) > 27 or absi(p.y) > 27:
			return 5
		if p.length() < 6.0:
			return 2
		return 2 if hills.get_noise_2d(p.x, p.y) > -0.3 else 3
	if p.length() < 7.0:
		return 3
	var n := hills.get_noise_2d(p.x, p.y)
	var ridge := ridges.get_noise_2d(p.x, p.y)
	return clampi(roundi(2.5 + n * 5.0 + ridge * 0.8), 1, 5)

func height_at(p: Vector2i) -> int:
	return int(edits.get(key(p), base_height(p)))

func type_at(p: Vector2i, y: int, h: int) -> int:
	if y < 0 or y >= h or not inside(p):
		return 0
	if y == 0:
		return 3
	if cave:
		return 3 if y < h - 1 else 5
	if y < h - 1:
		return 2
	if h <= WATER:
		return 4
	return 6 if biome.get_noise_2d(p.x, p.y) < -0.42 else 1

func _get_used_channels_mask() -> int:
	return 1 << CHANNEL

func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	if lod != 0 or origin.y >= 5 or origin.y + buffer.get_size().y <= 0:
		return
	var size := buffer.get_size()
	for z: int in range(size.z):
		for x: int in range(size.x):
			var p := Vector2i(origin.x + x, origin.z + z)
			if not inside(p):
				continue
			var h := height_at(p)
			for y: int in range(maxi(0, -origin.y), mini(size.y, h - origin.y)):
				buffer.set_voxel(type_at(p, y + origin.y, h), x, y, z, CHANNEL)
