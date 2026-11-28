extends SceneTree
## Run separately: godot --headless --path <isolated game copy> --script res://tests/audio_checks.gd

var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)


func run() -> void:
	var bank = load("res://scripts/sfx.gd").new()
	var original := load("res://audio/drone.ogg") as AudioStreamOggVorbis
	var original_loop := original.loop
	# Simulate the mapped recording being unavailable to exercise the shipped fallback.
	bank._file_cache["res://audio/freesound/drone.mp3"] = null
	var fallback := bank._load_file("drone") as AudioStreamOggVorbis
	check(fallback != null, "Fallback recording loads without its library recording")
	if fallback != null:
		check(fallback != original, "Fallback uses an independent stream wrapper")
		check(fallback.loop, "Ambience fallback loops")
		check(original.loop == original_loop, "Fallback does not change imported loop flags")
		check(is_equal_approx(fallback.get_length(), original.get_length()), "Fallback preserves recording duration")
		check(fallback.resource_path.is_empty(), "Fallback wrapper has no imported resource path")
	var first_step: AudioStream = bank._load_library_file("step.wav", "step")
	check(bank._load_file("step") == first_step, "First available mapped recording keeps priority")
	bank._file_cache["res://audio/freesound/step.wav"] = null
	var alternate_step: AudioStream = bank._load_library_file("step_alt1.wav", "step")
	check(alternate_step != null, "Alternate step fixture loads")
	check(bank._load_file("step") == alternate_step, "Missing first variant uses the next mapped recording")
	bank._file_cache["res://audio/freesound/step_alt1.wav"] = null
	var last_step: AudioStream = bank._load_library_file("step_alt2.wav", "step")
	check(bank._load_file("step") == last_step, "Missing earlier variants use the last mapped recording")
	bank._file_cache["res://audio/freesound/step_alt2.wav"] = null
	check(bank._load_file("step") is AudioStreamOggVorbis, "Missing all variants still uses the standalone fallback")
	var pickup: AudioStream = bank.stream("pickup_pebbles")
	var dagger_pickup: AudioStream = bank.stream("dagger_pickup")
	check(dagger_pickup == pickup, "Dagger pickup reuses the existing pickup cue")
	check(dagger_pickup.get_length() > 0.05, "Dagger pickup is not the unknown-sound silent fallback")
	bank._cache.erase("dagger_pickup")
	bank._cache["pickup_pebbles"] = bank._build("pickup_pebbles")
	check(bank.stream("dagger_pickup") == bank._cache["pickup_pebbles"], "Dagger pickup also reuses synthesized pickup audio")
	# Duration-to-frame conversions can land just below an integer.
	for fixture in [Vector2i(11025, 15), Vector2i(16000, 1001), Vector2i(44100, 15)]:
		var rate: int = fixture.x
		var frames: int = fixture.y
		for stereo in [false, true]:
			var samples := PackedFloat32Array()
			samples.resize(frames * (2 if stereo else 1))
			var wav: AudioStreamWAV = bank._wav(samples, false, rate)
			wav.stereo = stereo
			bank._set_loop(wav)
			check(wav.loop_end == frames, "WAV loop includes final frame at rate %s stereo=%s" % [rate, stereo])
	bank.free()
	print("AUDIO_CHECKS: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
