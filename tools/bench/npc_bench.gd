extends Node3D
## Each fixture uses the same courtyard, camera and scripted hero path.

const COURT := preload("res://scenes/duel/courtyard_duel.tscn")
const HAMLET := preload("res://scenes/zones/hamlet_area.tscn")
const ENEMY := "res://scenes/expedition/enemies/%s.tscn"
const WARMUP_SECONDS := 6.0
const GROUP := ["husk", "spearman", "ghoul", "brute", "husk", "spearman", "ghoul", "shieldbearer"]

@export_enum("group", "grown", "torches") var fixture: String = "group"

var _court: Node3D
var _hero: CharacterBody3D
var _camera: Camera3D
var _foes: Array[CharacterBody3D] = []
var _time := 0.0
var _seconds := 15.0
var _last_frame := 0
var _frame_ms := PackedFloat32Array()
var _pose_ms := PackedFloat32Array()
var _ik_ms := PackedFloat32Array()
var _max_grown_distance := 0.0
var _min_active := 8
var _min_fires := 2
var _max_fires := 0


func _ready() -> void:
	seed(240829)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			_seconds = clampf(float(arg.trim_prefix("--seconds=")), 1.0, 300.0)
	_court = COURT.instantiate()
	add_child(_court)
	_court.set_process(false)
	_court.set_physics_process(false)
	_court.get_node("Interface").hide()
	_court.get_node("Guard").queue_free()
	_hero = _court.get_node("Player")
	_hero.set_physics_process(false)
	var combat := _hero.get_node("Combat")
	combat.max_health = 1e6
	combat.health = combat.max_health
	_hero.global_position = Vector3(1.8, 0.03, -2.0)
	_hero.reset_physics_interpolation()
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.make_current()
	_frame_camera()
	match fixture:
		"group":
			for i in GROUP.size():
				var angle := TAU * i / GROUP.size()
				_spawn(GROUP[i], Vector3(cos(angle) * 5, 0.03, -2.0 + sin(angle) * 5))
		"grown":
			_spawn_grown()
		"torches":
			_spawn("watchman", Vector3(-2.5, 0.03, -4.5))
			_spawn("watchman", Vector3(2.5, 0.03, -4.5))


func _spawn(kind: String, at: Vector3) -> void:
	var foe: CharacterBody3D = (load(ENEMY % kind) as PackedScene).instantiate()
	foe.position = at
	foe.player = _hero
	_court.add_child(foe)
	foe.rouse()
	_foes.append(foe)


func _spawn_grown() -> void:
	# Use the hamlet's real boss, without loading the hamlet's terrain.
	var area := HAMLET.instantiate() as Node3D
	_court.add_child(area)
	area.player = _hero
	area._enemies = Node3D.new()
	area._enemies.position = Vector3(0, 0.03, -5.0) - area.BOSS_POST
	area.add_child(area._enemies)
	area._spawn_boss()
	area.boss.get_node("Heading/Rig").wake()
	area.boss.ai_enabled = true
	area.boss.rouse()
	_foes.append(area.boss)


func _physics_process(delta: float) -> void:
	_time += delta
	var angle := _time * TAU / 6.0
	_hero.global_position = Vector3(cos(angle) * 1.8, 0.03, -2.0 + sin(angle) * 1.8)
	_hero.get_node("Combat").advance(delta)
	_frame_camera()


func _frame_camera() -> void:
	var at := _hero.global_position
	_camera.position = at + Vector3(3.3, 2.7, 5.4)
	_camera.look_at(at + Vector3(0, 1.5, -1.4))


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var elapsed := float(now - _last_frame) / 1000.0
	_last_frame = now
	if _time < WARMUP_SECONDS:
		return
	var active := 0
	for foe in _foes:
		active += int(foe.is_engaged())
	_min_active = mini(_min_active, active)
	var fires := LightBudget.active_mobile_fires()
	_min_fires = mini(_min_fires, fires)
	_max_fires = maxi(_max_fires, fires)
	_frame_ms.append(elapsed)
	_pose_ms.append(Perf.pose_ms)
	_ik_ms.append(Perf.ik_ms)
	if fixture == "grown":
		_max_grown_distance = maxf(_max_grown_distance, _camera.global_position.distance_to(_foes[0].global_position))
	if _time >= WARMUP_SECONDS + _seconds:
		_report()


func _report() -> void:
	var viewport := get_viewport().get_visible_rect().size
	print("NPC_BENCH ", JSON.stringify({
		"fixture": fixture, "adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "display": DisplayServer.get_name(),
		"viewport": [viewport.x, viewport.y], "physics_hz": Engine.physics_ticks_per_second,
		"seconds": _seconds, "frames": _frame_ms.size(), "foes": _foes.size(), "min_active": _min_active,
		"min_mobile_fires": _min_fires, "max_mobile_fires": _max_fires,
		"camera_to_grown_max_m": snappedf(_max_grown_distance, 0.01) if fixture == "grown" else null,
		"frame_ms": _summary(_frame_ms), "pose_ms": _summary(_pose_ms), "ik_ms": _summary(_ik_ms),
	}))
	var active_ok := _min_active == _foes.size()
	var fires_ok := _min_fires == (2 if fixture == "torches" else 0) and _min_fires == _max_fires
	get_tree().quit(0 if active_ok and fires_ok else 1)


static func _summary(samples: PackedFloat32Array) -> Dictionary:
	var total := 0.0
	for sample in samples:
		total += sample
	samples.sort()
	return {
		"mean": snappedf(total / samples.size(), 0.001),
		"p95": snappedf(samples[ceili(samples.size() * 0.95) - 1], 0.001),
	}
