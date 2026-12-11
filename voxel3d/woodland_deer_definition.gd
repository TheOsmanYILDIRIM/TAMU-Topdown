extends Resource
## Data-only first-party species definition. Source policy: TAMU-K-K core:herd_herbivore.
@export var id: StringName = &"core:woodland_deer"
@export var label := "Orman Geyiği"
@export var policy_id: StringName = &"core:herd_herbivore"
@export var diet := "herbivore"
@export var temperament := "timid"
@export var social := true
@export var max_health := 45.0
# Authored V03 gait speeds, expressed in metres/sec.
@export var walk_speed := 0.30
@export var trot_speed := 0.62
@export var run_speed := 1.15
@export var alert_range := 6.5
@export var panic_range := 3.25
@export var safe_range := 11.5
@export var memory_seconds := 7.0
@export var home_radius := 27.5
@export var herd_distance := 5.5
@export var hunger_rate := 0.0015
@export var thirst_rate := 0.0022
@export var spawn_count := 2
