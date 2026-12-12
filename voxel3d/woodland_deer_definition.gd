extends Resource
const C = preload("res://voxel3d/mob_config.gd")
## Data-only first-party species definition. Source policy: TAMU-K-K core:herd_herbivore.
@export var id: StringName = &"core:woodland_deer"
@export var label := "Orman Geyiği"
@export var policy_id: StringName = &"core:herd_herbivore"
@export var diet := "herbivore"
@export var temperament := "timid"
@export var social := true
@export var max_health: float = C.DEER_HEALTH
# Authored V03 gait speeds, expressed in metres/sec.
@export var walk_speed: float = C.DEER_WALK
@export var trot_speed: float = C.DEER_TROT
@export var run_speed: float = C.DEER_RUN
@export var alert_range: float = C.DEER_ALERT
@export var panic_range: float = C.DEER_PANIC
@export var safe_range: float = C.DEER_SAFE
@export var memory_seconds: float = C.DEER_MEMORY
@export var home_radius: float = C.DEER_HOME
@export var herd_distance: float = C.DEER_HERD_DISTANCE
@export var hunger_rate: float = C.DEER_HUNGER
@export var thirst_rate: float = C.DEER_THIRST
@export var spawn_count: int = C.DEER_COUNT
