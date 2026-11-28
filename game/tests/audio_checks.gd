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
	bank.free()
	print("AUDIO_CHECKS: ", checks, " checks, ", failures.size(), " failures")
	quit(0 if failures.is_empty() else 1)
