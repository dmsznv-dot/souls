extends SceneTree
## Capture the game's live stereo mix plus the buses needed to check voice placement and levels.

const COURT := "res://scenes/duel/courtyard_duel.tscn"
const BARROWS := "res://scenes/zones/barrows.tscn"
const HAMLET := "res://scenes/zones/hamlet.tscn"
const CRAWLER := "res://scenes/expedition/enemies/ghoul.tscn"
const BUSES := [&"Master", &"Music", &"MobVoice", &"MobVoiceMuffled"]
## Waypoints are [seconds, local x, local z]. Courtyard routes repeat after 26 s.
const ROUTES := {
	"duel": [[0, 0.0, 5.0], [4, -1.0, 0.0], [9, -2.4, -3.0], [15, 0.8, -2.2],
		[21, 2.4, -1.0], [26, 0.0, 5.0]],
	"crawler": [[0, 0.0, 5.0], [4, -3.5, 1.0], [8, -3.0, -2.8], [12, 0.0, -5.2],
		[17, 3.5, -3.0], [21, 3.0, 1.0], [26, 0.0, 5.0]],
	"graves": [[0, 13.0, -15.0], [9, 13.0, -24.0], [19, 9.0, -28.0], [33, 16.0, -36.0],
		[48, 11.0, -46.0], [62, 7.0, -52.0], [78, 17.0, -66.0], [95, 15.0, -76.0],
		[111, 8.0, -85.0], [130, 0.0, -93.0]],
	"hamlet": [[0, 0.0, -9.0], [9, 0.0, -19.5], [18, 1.6, -24.0], [31, 0.2, -32.0],
		[46, 1.0, -40.0], [60, 8.5, -42.0], [74, 10.2, -48.0], [90, 10.0, -60.0],
		[108, 5.0, -69.0], [130, -0.5, -71.0]],
	"fountain": [[0, -4.0, -69.0], [10, -4.0, -80.0], [23, -4.5, -84.5], [36, -4.5, -89.0],
		[52, -3.7, -92.0], [65, -4.0, -86.0], [81, -4.5, -80.0], [98, -4.0, -86.0],
		[115, -4.0, -75.0], [125, -4.0, -68.0]],
}

var _route := ""
var _out := ""
var _seconds := 135.0
var _hero: CharacterBody3D
var _camera: Camera3D
var _area: Node3D
var _court_foe: CharacterBody3D
var _recorders: Dictionary = {}
var _voices: Node
var _seen: Dictionary = {}
var _events: Array[Dictionary] = []
var _start_usec := 0
var _stage := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_route = OS.get_environment("VOICE_ROUTE")
	_out = OS.get_environment("VOICE_OUT")
	if not ROUTES.has(_route) or _out.is_empty():
		printerr("Set VOICE_ROUTE to one of %s and VOICE_OUT to the capture directory." % [ROUTES.keys()])
		quit(2)
		return
	if OS.has_environment("CAPTURE_SECONDS"):
		_seconds = clampf(float(OS.get_environment("CAPTURE_SECONDS")), 1.0, 300.0)
	seed(240829)
	_voices = root.get_node("Voices")
	root.get_node("Music")._rng.seed = 240829
	if not await _load_scene():
		quit(1)
		return
	_start_usec = Time.get_ticks_usec()
	for bus: StringName in BUSES:
		var index := AudioServer.get_bus_index(bus)
		var effect := AudioEffectRecord.new()
		AudioServer.add_bus_effect(index, effect)
		_recorders[bus] = effect
		effect.set_recording_active(true)
	print("VOICE_ROUTE_START ", _route)
	while _elapsed() < _seconds:
		var time := _elapsed()
		_route_step(time)
		_note_voices(time)
		await physics_frame
	var ok := _save()
	quit(0 if ok else 1)


func _load_scene() -> bool:
	var path := COURT if _route in ["duel", "crawler"] else (BARROWS if _route == "graves" else HAMLET)
	if change_scene_to_file(path) != OK:
		printerr("Could not load ", path)
		return false
	await scene_changed
	_area = current_scene.get_node_or_null("Area")
	if _area != null:
		_area.progress["west_done"] = true
		var deadline := Time.get_ticks_msec() + 60000
		while not _area.active and Time.get_ticks_msec() < deadline:
			await process_frame
		if not _area.active:
			printerr("Zone did not start: ", path)
			return false
	_hero = current_scene.get_node("Player")
	var combat := _hero.get_node("Combat")
	combat.max_health = 1e6
	combat.health = combat.max_health
	if _route == "duel":
		_court_foe = current_scene.get_node("Guard")
	elif _route == "crawler":
		var guard := current_scene.get_node("Guard") as CharacterBody3D
		guard.ai_enabled = false
		guard.global_position = Vector3(30.0, 0.02, 30.0)
		guard.hide()
		_court_foe = (load(CRAWLER) as PackedScene).instantiate()
		_court_foe.position = Vector3(0, 0.02, -2.5)
		_court_foe.player = _hero
		current_scene.add_child(_court_foe)
		_court_foe.get_node("Combat").feedback.connect(current_scene._on_feedback)
	elif _route == "graves":
		_area.emergence.state.woken[&"hollow_a"] = true
	elif _route == "hamlet":
		_area.emergence.state.woken[&"street_a"] = true
	if _court_foe != null:
		var foe_combat := _court_foe.get_node("Combat")
		foe_combat.max_health = 1e6
		foe_combat.health = foe_combat.max_health
	_camera = Camera3D.new()
	current_scene.add_child(_camera)
	_camera.make_current()
	_route_step(0.0)
	_hero.reset_physics_interpolation()
	return true


func _route_step(time: float) -> void:
	var at := _position(time)
	_hero.global_position = at
	_hero.velocity = Vector3.ZERO
	_camera.global_position = at + Vector3(0.0, 1.8, 2.8)
	_camera.look_at(at + Vector3.FORWARD * 4.0 + Vector3.UP)
	if _court_foe != null:
		_court_combat(time)
	elif _route == "graves" and _stage == 0 and time >= 10.0:
		_area.emergence.wake(&"hollow_a", 4)
		_stage += 1
	elif _route == "hamlet" and _stage == 0 and time >= 10.0:
		_area.emergence.wake(&"street_a", 2)
		_stage += 1
	elif _route == "fountain" and _stage == 0 and time >= 52.0 and is_instance_valid(_area.boss):
		var combat: Node = _area.boss.get_node("Combat")
		combat.health = combat.max_health * 0.5
		_stage += 1


func _court_combat(time: float) -> void:
	# Trade blows in the duel. In the Crawler route the player keeps circling instead.
	if _route != "duel" or int(time / 3.0) <= _stage:
		return
	if _hero.global_position.distance_to(_court_foe.global_position) > 2.4:
		return
	var offset := _court_foe.global_position - _hero.global_position
	_hero.get_node("Heading").rotation.y = atan2(-offset.x, -offset.z)
	var combat := _hero.get_node("Combat")
	var attack = combat.heavy_attack if _stage % 3 == 2 else combat.light_attack
	if combat.start_attack(attack):
		_stage = int(time / 3.0)


func _position(time: float) -> Vector3:
	var route: Array = ROUTES[_route]
	if _court_foe != null:
		time = fposmod(time, float(route[-1][0]))
	var from: Array = route[0]
	var result := Vector2(from[1], from[2])
	for i in range(1, route.size()):
		var to: Array = route[i]
		var next := Vector2(to[1], to[2])
		if time <= float(to[0]):
			result = result.lerp(next, inverse_lerp(float(from[0]), float(to[0]), time))
			break
		result = next
		from = to
	if _area == null:
		return Vector3(result.x, 0.025, result.y)
	var at := Vector3(result.x, 0.025, result.y)
	if _route == "graves":
		at = _area.point(result.x, result.y) + Vector3.UP * 0.025
	return _area.to_global(at)


func _note_voices(time: float) -> void:
	for entry: Dictionary in _voices.journal:
		var key := "%s/%s/%s/%s/%s" % [entry.tick, entry.emitter, entry.event, entry.cue, entry.result]
		if not _seen.has(key):
			_seen[key] = true
			var event := entry.duplicate()
			event.seconds = snappedf(time, 0.001)
			if entry.result == &"played":
				for active: Dictionary in _voices._active:
					if active.emitter == entry.emitter and active.cue == entry.cue:
						var offset := _camera.to_local(active.player.global_position)
						event.listener_side_m = snappedf(offset.x, 0.01)
						break
			_events.append(event)


func _elapsed() -> float:
	return float(Time.get_ticks_usec() - _start_usec) / 1e6


func _save() -> bool:
	var ok := true
	var stems := {}
	for bus: StringName in _recorders:
		var effect: AudioEffectRecord = _recorders[bus]
		effect.set_recording_active(false)
		var wave := effect.get_recording()
		var file := _out.path_join("%s-%s.wav" % [_route, bus])
		if wave == null or wave.save_to_wav(file) != OK:
			printerr("Could not save ", file)
			ok = false
			continue
		stems[bus] = wave.get_length()
	var report := {"route": _route, "stems_seconds": stems, "voice_events": _events}
	var file := FileAccess.open(_out.path_join(_route + ".json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(report, "\t") + "\n")
	print("VOICE_ROUTE ", JSON.stringify({"route": _route, "stems_seconds": stems, "voice_events": _events.size()}))
	return ok
