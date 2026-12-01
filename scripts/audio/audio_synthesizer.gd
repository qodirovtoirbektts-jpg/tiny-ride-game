extends RefCounted

## Pure procedural 16-bit PCM AudioStreamWAV synthesis and sound bank builder.

const MIX_RATE: int = 22050


static func make_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var count: int = samples.size()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * 2)
	for i: int in range(count):
		var val: int = clampi(int(samples[i] * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, val)
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	return wav


static func build_engine_loop() -> AudioStreamWAV:
	var period_samples: int = 401
	var total: int = period_samples * 10
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	for i: int in range(total):
		var phase: float = float(i % period_samples) / float(period_samples)
		var f1: float = sin(TAU * phase)
		var f2: float = sin(TAU * phase * 2.0) * 0.55
		var f3: float = sin(TAU * phase * 3.0) * 0.28
		var f4: float = sin(TAU * phase * 4.0) * 0.14
		samples[i] = clampf((f1 + f2 + f3 + f4) * 0.36, -0.9, 0.9)
	return make_wav(samples, true)


static func build_wind_loop() -> AudioStreamWAV:
	var total: int = MIX_RATE
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 42
	var lp: float = 0.0
	for i: int in range(total):
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.08)
		var envelope: float = 0.75 + 0.25 * sin(TAU * float(i) / float(total))
		samples[i] = clampf(lp * 0.65 * envelope, -0.9, 0.9)
	return make_wav(samples, true)


static func build_music_loop(energetic: bool) -> AudioStreamWAV:
	var bpm: float = 132.0 if energetic else 102.0
	var step_sec: float = 60.0 / bpm / 2.0
	var notes: Array[float] = [261.63, 329.63, 392.0, 523.25, 293.66, 349.23, 440.0, 587.33]
	if not energetic:
		notes = [220.0, 261.63, 329.63, 392.0, 196.0, 246.94, 293.66, 392.0]
	var total_steps: int = 16
	var step_samples: int = int(round(step_sec * float(MIX_RATE)))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(step_samples * total_steps)

	for s: int in range(total_steps):
		var freq: float = notes[s % notes.size()]
		var bass_freq: float = notes[(s / 4) * 4 % notes.size()] * 0.5
		for j: int in range(step_samples):
			var idx: int = s * step_samples + j
			var t: float = float(j) / float(MIX_RATE)
			var env: float = exp(-t * (8.5 if energetic else 5.5))
			var lead: float = sin(TAU * freq * t) * 0.22 * env
			var bass: float = (1.0 if sin(TAU * bass_freq * t) > 0.0 else -1.0) * 0.08 * exp(-t * 3.0)
			samples[idx] = clampf(lead + bass, -0.8, 0.8)
	return make_wav(samples, true)


static func build_tone_sweep(f0: float, f1: float, dur: float, amp: float, shape: String) -> AudioStreamWAV:
	var total: int = maxi(int(dur * float(MIX_RATE)), 64)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	var phase: float = 0.0
	for i: int in range(total):
		var u: float = float(i) / float(total)
		phase += TAU * lerpf(f0, f1, u) / float(MIX_RATE)
		var env: float = sin(PI * u)
		var raw: float = sin(phase)
		if shape == "square":
			raw = 1.0 if raw >= 0.0 else -1.0
		elif shape == "sawtooth":
			raw = fmod(phase / TAU, 1.0) * 2.0 - 1.0
		elif shape == "triangle":
			raw = 1.0 - 4.0 * absf(fmod(phase / TAU + 0.25, 1.0) - 0.5)
		samples[i] = clampf(raw * amp * env, -0.95, 0.95)
	return make_wav(samples, false)


static func build_fuel_glug() -> AudioStreamWAV:
	var total: int = int(0.34 * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	var phase: float = 0.0
	for i: int in range(total):
		var u: float = float(i) / float(total)
		var freq: float = 280.0 + 420.0 * u + 80.0 * sin(u * PI * 6.0)
		phase += TAU * freq / float(MIX_RATE)
		var env: float = absf(sin(u * PI * 3.0)) * (1.0 - 0.35 * u)
		samples[i] = clampf(sin(phase) * 0.55 * env, -0.95, 0.95)
	return make_wav(samples, false)


static func build_impact_thud() -> AudioStreamWAV:
	var total: int = int(0.16 * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 77
	var phase: float = 0.0
	for i: int in range(total):
		var u: float = float(i) / float(total)
		phase += TAU * lerpf(150.0, 48.0, u) / float(MIX_RATE)
		var body: float = sin(phase) * 0.65 + rng.randf_range(-0.25, 0.25)
		samples[i] = clampf(body * exp(-u * 6.5), -0.95, 0.95)
	return make_wav(samples, false)


static func build_chord_chime(freqs: Array[float], dur: float) -> AudioStreamWAV:
	var total: int = int(dur * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	for i: int in range(total):
		var t: float = float(i) / float(MIX_RATE)
		var u: float = float(i) / float(total)
		var acc: float = 0.0
		for k: int in range(freqs.size()):
			var delay: float = float(k) * 0.035
			if t >= delay:
				var lt: float = t - delay
				acc += sin(TAU * freqs[k] * lt) * exp(-lt * 7.0) * 0.3
		samples[i] = clampf(acc * (1.0 - u * 0.3), -0.95, 0.95)
	return make_wav(samples, false)


static func build_noise_whoosh(dur: float) -> AudioStreamWAV:
	var total: int = int(dur * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 99
	var lp: float = 0.0
	for i: int in range(total):
		var u: float = float(i) / float(total)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.15 + 0.25 * u)
		samples[i] = clampf(lp * 0.7 * sin(PI * u), -0.95, 0.95)
	return make_wav(samples, false)


static func build_crash_sound() -> AudioStreamWAV:
	var total: int = int(0.42 * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1337
	for i: int in range(total):
		var u: float = float(i) / float(total)
		var t: float = float(i) / float(MIX_RATE)
		var clang: float = sin(TAU * 185.0 * t) * 0.35 + sin(TAU * 312.0 * t) * 0.25
		var crunch: float = rng.randf_range(-0.6, 0.6)
		samples[i] = clampf((clang + crunch) * exp(-u * 5.0), -0.95, 0.95)
	return make_wav(samples, false)


static func build_neck_snap_sound() -> AudioStreamWAV:
	var total: int = int(0.24 * float(MIX_RATE))
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(total)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2026
	var p1: float = 0.0
	var p2: float = 0.0
	for i: int in range(total):
		var t: float = float(i) / float(MIX_RATE)
		p1 += TAU * 1950.0 * exp(-t * 45.0) / float(MIX_RATE)
		p2 += TAU * 920.0 / float(MIX_RATE)
		var env1: float = exp(-t * 68.0) if t < 0.06 else 0.0
		var t2: float = maxf(t - 0.062, 0.0)
		var env2: float = exp(-t2 * 42.0) if t >= 0.062 else 0.0
		var crack: float = (sin(p1) * 0.55 + rng.randf_range(-0.85, 0.85)) * env1
		var crunch: float = (sin(p2) * 0.5 + rng.randf_range(-0.9, 0.9)) * env2
		samples[i] = clampf(crack + crunch, -0.98, 0.98)
	return make_wav(samples, false)


static func synthesize_sound_bank() -> Dictionary:
	var chime_freqs: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	return {
		"engine": build_engine_loop(),
		"wind": build_wind_loop(),
		"music_menu": build_music_loop(false),
		"music_race": build_music_loop(true),
		"coin": build_tone_sweep(980.0, 1480.0, 0.11, 0.55, "sine"),
		"fuel": build_fuel_glug(),
		"land": build_impact_thud(),
		"stunt": build_chord_chime(chime_freqs, 0.28),
		"nitro": build_noise_whoosh(0.45),
		"crash": build_crash_sound(),
		"neck_snap": build_neck_snap_sound(),
		"click": build_tone_sweep(620.0, 460.0, 0.05, 0.35, "triangle"),
		"low_fuel": build_tone_sweep(880.0, 880.0, 0.10, 0.40, "square"),
		"tick": build_tone_sweep(540.0, 540.0, 0.08, 0.45, "triangle"),
		"go": build_tone_sweep(784.0, 1174.0, 0.22, 0.55, "sawtooth"),
	}
