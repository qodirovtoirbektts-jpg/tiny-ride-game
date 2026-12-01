extends Node2D

## Infinite chunked terrain generator: strict 3-chunk window (Previous, Current, Next), 2400px chunks, 60px steps.

signal biome_changed(biome_data: Dictionary)

const CHUNK_SCENE: PackedScene = preload("res://scenes/world/TerrainChunk.tscn")
const COIN_SCENE: PackedScene = preload("res://scenes/world/CoinPickup.tscn")
const FUEL_SCENE: PackedScene = preload("res://scenes/world/FuelPickup.tscn")

var active_chunks: Array[Node2D] = []
var _noise: FastNoiseLite = FastNoiseLite.new()
var _seed_offset: float = 0.0
var _current_chunk_idx: int = 0
var _next_fuel_x: float = GameConfig.FUEL_CAN_INTERVAL_METERS * GameConfig.PIXELS_PER_METER
var _last_emitted_biome_id: String = ""


func reset_world(seed_val: int = -1) -> void:
	clear_world()

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	if seed_val >= 0:
		rng.seed = seed_val
		_noise.seed = seed_val
	else:
		rng.randomize()
		_noise.seed = int(rng.randi())
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.00085
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 3
	_noise.fractal_lacunarity = 2.0
	_noise.fractal_gain = 0.45

	_seed_offset = rng.randf_range(0.0, 5000.0)
	_current_chunk_idx = 0
	_next_fuel_x = GameConfig.FUEL_CAN_INTERVAL_METERS * GameConfig.PIXELS_PER_METER
	_last_emitted_biome_id = ""

	# Strict 3-chunk window: Previous (-1), Current (0), Next (1)
	active_chunks.append(_spawn_chunk(-1))
	active_chunks.append(_spawn_chunk(0))
	active_chunks.append(_spawn_chunk(1))
	_check_biome_at_x(0.0)


func clear_world() -> void:
	for c: Node2D in active_chunks:
		if is_instance_valid(c):
			c.queue_free()
	active_chunks.clear()


func update_for_player_x(player_x: float) -> void:
	if active_chunks.size() < 3:
		return
	_check_biome_at_x(player_x)

	var steps: int = 0
	while player_x >= float(_current_chunk_idx + 1) * GameConfig.CHUNK_WIDTH and steps < 16:
		var old_prev: Node2D = active_chunks[0]
		active_chunks.remove_at(0)
		if is_instance_valid(old_prev):
			old_prev.queue_free()

		_current_chunk_idx += 1
		var new_next: Node2D = _spawn_chunk(_current_chunk_idx + 1)
		active_chunks.append(new_next)
		steps += 1


func _check_biome_at_x(world_x: float) -> void:
	var dist_m: float = maxf(world_x / GameConfig.PIXELS_PER_METER, 0.0)
	var b: Dictionary = GameConfig.get_biome_for_distance(dist_m)
	var bid: String = str(b.get("id", "valley"))
	if bid != _last_emitted_biome_id:
		_last_emitted_biome_id = bid
		biome_changed.emit(b)


func sample_height_at(world_x: float) -> float:
	# Flat/gentle starter pad up to 300px so countdown & initial launch feel clean
	if world_x <= 180.0:
		return 240.0

	var dist_m: float = world_x / GameConfig.PIXELS_PER_METER
	var blend_start: float = clampf((world_x - 180.0) / 360.0, 0.0, 1.0)

	# Difficulty curve:
	# 0-500m: 60-140 px
	# 500-1500m: 150-280 px
	# 1500m+: 250-380 px
	var amp: float = 100.0
	var freq_scale: float = 1.0
	if dist_m < 500.0:
		var t: float = dist_m / 500.0
		amp = lerpf(60.0, 140.0, t)
		freq_scale = lerpf(0.85, 1.05, t)
	elif dist_m < 1500.0:
		var t: float = (dist_m - 500.0) / 1000.0
		amp = lerpf(150.0, 280.0, t)
		freq_scale = lerpf(1.05, 1.32, t)
	else:
		var t: float = clampf((dist_m - 1500.0) / 1500.0, 0.0, 1.0)
		amp = lerpf(250.0, 380.0, t)
		freq_scale = lerpf(1.32, 1.55, t)

	# FastNoiseLite organic hills + macro rolling flow
	var noise_val: float = _noise.get_noise_1d(world_x * freq_scale)
	var macro_wave: float = sin((world_x + _seed_offset) * 0.0042 * freq_scale) * 0.28

	# Periodic launch ramps & dips past 450m
	var ramp_offset: float = 0.0
	if dist_m > 450.0:
		var ramp_phase: float = fmod(world_x, 1400.0)
		if ramp_phase > 900.0 and ramp_phase < 1180.0:
			var u: float = (ramp_phase - 900.0) / 280.0
			ramp_offset = -sin(u * PI * 0.5) * amp * 0.32

	return 240.0 + (noise_val * 0.95 + macro_wave) * amp * blend_start + ramp_offset * blend_start


func _spawn_chunk(chunk_idx: int) -> Node2D:
	var start_x: float = float(chunk_idx) * GameConfig.CHUNK_WIDTH
	var steps: int = int(round(GameConfig.CHUNK_WIDTH / GameConfig.CHUNK_POINT_STEP))
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(steps + 1)

	for i: int in range(steps + 1):
		var lx: float = float(i) * GameConfig.CHUNK_POINT_STEP
		var wx: float = start_x + lx
		pts[i] = Vector2(lx, sample_height_at(wx))

	var mid_dist_m: float = maxf((start_x + GameConfig.CHUNK_WIDTH * 0.5) / GameConfig.PIXELS_PER_METER, 0.0)
	var biome: Dictionary = GameConfig.get_biome_for_distance(mid_dist_m)

	var bridges: Array[Dictionary] = []
	if mid_dist_m >= 1500.0 and chunk_idx % 2 == 1:
		# Narrow wooden bridge spanning a mid-chunk dip
		var bx0: float = 960.0
		var bx1: float = 1440.0
		var by0: float = sample_height_at(start_x + bx0) - 8.0
		var by1: float = sample_height_at(start_x + bx1) - 8.0
		bridges.append({"x0": bx0, "y0": by0, "x1": bx1, "y1": by1})

	var props: Array[Dictionary] = []
	var signs: Array[Dictionary] = []
	if chunk_idx >= 0:
		for px_i: int in range(4, steps, 7):
			var lx: float = float(px_i) * GameConfig.CHUNK_POINT_STEP
			props.append({
				"x": lx,
				"y": pts[px_i].y,
				"scale": 0.75 + 0.45 * absf(sin(float(chunk_idx * 13 + px_i))),
			})

		# Distance markers every 100 meters
		var start_m: int = int(ceil(start_x / GameConfig.PIXELS_PER_METER / 100.0)) * 100
		var end_m: int = int(floor((start_x + GameConfig.CHUNK_WIDTH) / GameConfig.PIXELS_PER_METER))
		var m: int = maxi(start_m, 100)
		while m <= end_m:
			var sx: float = float(m) * GameConfig.PIXELS_PER_METER - start_x
			if sx >= 0.0 and sx < GameConfig.CHUNK_WIDTH:
				signs.append({
					"x": sx,
					"y": sample_height_at(start_x + sx),
					"label": "%dm" % m,
				})
			m += 100

	var chunk: Node2D = CHUNK_SCENE.instantiate() as Node2D
	add_child(chunk)
	chunk.call("build_chunk", chunk_idx, start_x, pts, biome, bridges, props, signs)

	if chunk_idx >= 0:
		_populate_pickups(chunk, start_x, chunk_idx)

	return chunk


func _populate_pickups(chunk: Node2D, start_x: float, chunk_idx: int) -> void:
	# Coin cluster in a smooth arc over hills (max ~6 coins per chunk so FPS stays rock solid)
	var arc_center_lx: float = 680.0 + float(chunk_idx % 2) * 520.0
	var count: int = 5
	for i: int in range(count):
		var lx: float = arc_center_lx + float(i - 2) * 72.0
		var wx: float = start_x + lx
		if wx < 360.0:
			continue
		var arc_lift: float = 34.0 + (1.0 - pow(float(i - 2) / 2.2, 2.0)) * 28.0
		var coin: Area2D = COIN_SCENE.instantiate() as Area2D
		coin.position = Vector2(lx, sample_height_at(wx) - arc_lift)
		chunk.add_child(coin)

	# Second smaller coin line near end of chunk
	for j: int in range(3):
		var lx2: float = 1780.0 + float(j) * 76.0
		var wx2: float = start_x + lx2
		var coin2: Area2D = COIN_SCENE.instantiate() as Area2D
		coin2.position = Vector2(lx2, sample_height_at(wx2) - 34.0)
		chunk.add_child(coin2)

	# Fuel can strictly every 180 meters
	var chunk_end_x: float = start_x + GameConfig.CHUNK_WIDTH
	while _next_fuel_x >= start_x and _next_fuel_x < chunk_end_x:
		var fuel_lx: float = _next_fuel_x - start_x
		var fuel_can: Area2D = FUEL_SCENE.instantiate() as Area2D
		fuel_can.position = Vector2(fuel_lx, sample_height_at(_next_fuel_x) - 38.0)
		chunk.add_child(fuel_can)
		_next_fuel_x += GameConfig.FUEL_CAN_INTERVAL_METERS * GameConfig.PIXELS_PER_METER
