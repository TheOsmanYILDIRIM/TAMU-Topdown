extends RefCounted
## All distances in gameplay are metres; only native terrain uses voxel units.
const VOXEL_M: float = 0.2
const NAV_VOXELS: int = 4
const NAV_M: float = VOXEL_M * NAV_VOXELS
const VOXEL_HALF: int = 160
const NAV_HALF: int = 40
const MAX_HEIGHT: int = 15
const WATER_HEIGHT: int = 5
const MAX_STEP: int = 2
const EDIT_DEPTH: int = 1
const MESH_SIZE: int = 32
const VIEW_M: int = 38
const NAV_BOUNDS := Rect2i(-NAV_HALF,-NAV_HALF,NAV_HALF*2,NAV_HALF*2)

static func key(p: Vector2i) -> String:
	return "%d:%d" % [p.x,p.y]

static func nav_at(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / NAV_M),floori(p.z / NAV_M))

static func nav_from_voxel(p: Vector2i) -> Vector2i:
	return Vector2i(floori(float(p.x)/NAV_VOXELS),floori(float(p.y)/NAV_VOXELS))

static func voxel_at(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / VOXEL_M),floori(p.z / VOXEL_M))

static func nav_sample(p: Vector2i) -> Vector2i:
	return p*NAV_VOXELS + Vector2i(NAV_VOXELS/2,NAV_VOXELS/2)

static func nav_center(p: Vector2i) -> Vector2:
	return (Vector2(p)+Vector2(0.5,0.5))*NAV_M

static func valid_nav(p: Vector2i) -> bool:
	return NAV_BOUNDS.has_point(p)

static func valid_voxel(p: Vector2i) -> bool:
	return p.x>=-VOXEL_HALF and p.x<VOXEL_HALF and p.y>=-VOXEL_HALF and p.y<VOXEL_HALF

# Fixed-size active pages, globally addressed; bound protects float sampling precision.
const SECTOR_WIDTH := NAV_HALF*2
const SECTOR_VOXELS := VOXEL_HALF*2
const SECTOR_METRES := SECTOR_WIDTH*NAV_M
const SECTOR_LIMIT := 8191

static func valid_sector(p: Vector2i) -> bool:
	return absi(p.x)<=SECTOR_LIMIT and absi(p.y)<=SECTOR_LIMIT

static func sector_seed(seed_number: int,p: Vector2i) -> int:
	return seed_number+p.x*73856093+p.y*19349663

static func sector_key(layer: String,p: Vector2i) -> String:
	return "%s:%d:%d"%[layer,p.x,p.y]

static func global_nav(sector: Vector2i,p: Vector2i) -> Vector2i:
	return sector*SECTOR_WIDTH+p

static func sector_at(global_cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(global_cell.x+NAV_HALF)/SECTOR_WIDTH),floori(float(global_cell.y+NAV_HALF)/SECTOR_WIDTH))

static func sector_local(global_cell: Vector2i) -> Vector2i:
	return global_cell-sector_at(global_cell)*SECTOR_WIDTH
