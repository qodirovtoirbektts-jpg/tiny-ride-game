extends Node2D

## Coordinates terrain chunks (in _process), active vehicle instance, camera, parallax backdrop, and run progress.

signal biome_announced(biome_name: String)
signal stuck_button_changed(visible: bool)

const VEHICLE_SCENE: PackedScene = preload("res://scenes/vehicle/VehicleBase.tscn")

@onready var parallax_backdrop: CanvasLayer = $ParallaxBackdrop
@onready var terrain_generator: Node2D = $TerrainGenerator
@onready var game_camera: Camera2D = $GameCamera

var vehicle: Node2D = null
var _start_x: float = 120.0
var _max_x_reached: float = 120.0
var _last_biome_id: String = ""


func _ready() -> void:
	terrain_generator.biome_changed.connect(_on_biome_changed)
	GameManager.revive_requested.connect(_on_revive_requested)


func start_race() -> void:
	terrain_generator.reset_world()
	if vehicle != null and is_instance_valid(vehicle):
		vehicle.queue_free()
		vehicle = null

	var vid: String = GameManager.get_selected_vehicle()
	var upgrades: Dictionary = SaveManager.get_vehicle_upgrades(vid)
	var ground_y: float = terrain_generator.sample_height_at(_start_x)

	vehicle = VEHICLE_SCENE.instantiate() as Node2D
	vehicle.position = Vector2(_start_x, ground_y - 68.0)
	add_child(vehicle)
	vehicle.call("setup_vehicle", vid, upgrades)

	var chassis: RigidBody2D = vehicle.get_node("Chassis") as RigidBody2D
	vehicle.connect("hard_landing", Callable(game_camera, "trigger_shake"))
	vehicle.connect("stuck_state_changed", _on_vehicle_stuck_changed)
	game_camera.set_target(chassis, float(vehicle.call("get_max_speed")))

	_max_x_reached = _start_x
	_last_biome_id = ""
	stuck_button_changed.emit(false)


func clear_race() -> void:
	if vehicle != null and is_instance_valid(vehicle):
		vehicle.queue_free()
		vehicle = null
	terrain_generator.call("clear_world")
	stuck_button_changed.emit(false)


func nudge_vehicle() -> void:
	if vehicle != null and is_instance_valid(vehicle):
		vehicle.call("nudge")


func debug_teleport_forward(meters: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	var chassis: RigidBody2D = vehicle.get_node("Chassis") as RigidBody2D
	var target_x: float = chassis.global_position.x + meters * GameConfig.PIXELS_PER_METER
	var step_x: float = chassis.global_position.x
	while step_x < target_x:
		step_x = minf(step_x + GameConfig.CHUNK_WIDTH * 0.8, target_x)
		terrain_generator.update_for_player_x(step_x)
	var target_y: float = terrain_generator.sample_height_at(target_x) - 96.0
	vehicle.call("reset_for_revive", Vector2(target_x, target_y))
	game_camera.set_target(chassis, float(vehicle.call("get_max_speed")))
	_max_x_reached = maxf(_max_x_reached, target_x)


func get_active_chunk_count() -> int:
	return (terrain_generator.get("active_chunks") as Array).size()


func _process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	var chassis: RigidBody2D = vehicle.get_node("Chassis") as RigidBody2D
	var cx: float = chassis.global_position.x
	# Chunk lifecycle (including queue_free) runs strictly inside _process per project rules
	terrain_generator.update_for_player_x(cx)
	parallax_backdrop.update_scroll(cx, delta)


func _physics_process(_delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	if GameManager.current_state == GameManager.State.PLAYING:
		var chassis: RigidBody2D = vehicle.get_node("Chassis") as RigidBody2D
		_max_x_reached = maxf(_max_x_reached, chassis.global_position.x)
		var dist_m: float = maxf((_max_x_reached - _start_x) / GameConfig.PIXELS_PER_METER, 0.0)
		GameManager.update_run_progress(dist_m, GameManager.run_fuel_seconds)


func _on_biome_changed(biome_data: Dictionary) -> void:
	parallax_backdrop.set_biome(biome_data)
	var bid: String = str(biome_data.get("id", ""))
	if bid != _last_biome_id:
		_last_biome_id = bid
		if GameManager.current_state == GameManager.State.PLAYING:
			biome_announced.emit(str(biome_data.get("name", "")))


func _on_vehicle_stuck_changed(is_stuck: bool) -> void:
	stuck_button_changed.emit(is_stuck)


func _on_revive_requested() -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	var chassis: RigidBody2D = vehicle.get_node("Chassis") as RigidBody2D
	var rx: float = maxf(chassis.global_position.x, _start_x)
	var ry: float = terrain_generator.sample_height_at(rx) - 72.0
	vehicle.call("reset_for_revive", Vector2(rx, ry))
	game_camera.set_target(chassis, float(vehicle.call("get_max_speed")))
	stuck_button_changed.emit(false)
