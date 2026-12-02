extends SceneTree
## Gameplay footage for the store page: short fights staged in the game's own scenes, the hero
## driven by a simple fighter (close in, strings of light blows, a heavy now and then, a roll away
## from a foe's windup), each episode with its own weapon and its own camera work. Recorded with
## Godot's Movie Maker (fixed time step, so a slow machine still gives smooth footage); one
## episode per run, cut and joined by tools/gameplay_video.sh.
##
##     godot --path . --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 30 \
##         --write-movie out.avi --script res://tools/gameplay_video.gd -- <episode>
##
## Prints "ACTION <first frame> <last frame>" (frames of the movie) for the cut.
## Episodes: road, gatekeeper, hamlet, barrows, grown, double.

const WEAPONS := "res://scenes/combat/weapons/%s.tres"
const COURT := "res://scenes/expedition/boss_court.tscn"
const FOREST := "res://scenes/forest/forest.tscn"
const HAMLET := "res://scenes/zones/hamlet.tscn"
const BARROWS := "res://scenes/zones/barrows.tscn"
const BELFRY := "res://scenes/zones/belfry.tscn"
const SIZE := Vector2i(1920, 1080)

var _hero: CharacterBody3D
var _foes: Array = []
var _camera: Camera3D
## Camera work for the episode: [[seconds, mode], ...]; modes: game, side, orbit, low, high, back.
var _shots: Array = []
var _shot_clock := 0.0
var _orbit := 0.0
var _rng := RandomNumberGenerator.new()
## The fighter's state: ticks until the next press, presses left in the string, roll cooldown.
var _wait := 0
var _string := 0
var _roll_rest := 0
var _ticks := 0
## Extra height for the director's lenses (the barrows' headstones stand tall around a fight).
var _lift := 0.0
## How far the orbiting lens circles (the Summit is a platform in the sky: no lens past its rim).
var _radius := 6.0


func _initialize() -> void:
	Engine.set_meta(&"prologue_seen", true)
	Engine.set_meta(&"anxiety_spoken", true)
	Engine.set_meta(&"apathy_spoken", true)
	Engine.set_meta(&"fear_spoken", true)
	_rng.seed = 4177
	_run.call_deferred()


func _run() -> void:
	var episode: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "hamlet"
	_size()
	match episode:
		"road":
			await _road()
		"gatekeeper":
			await _gatekeeper()
		"hamlet":
			await _zone(HAMLET, "katana", Vector3(-8.0, 0, -80.0), [[&"husk", Vector3(-8.0, 0, -86.0)],
					[&"spearman", Vector3(-11.5, 0, -87.0)], [&"hooker", Vector3(-4.5, 0, -88.0)], [&"husk", Vector3(-7.0, 0, -92.0)]],
					[[7.0, &"orbit"], [6.0, &"side"], [8.0, &"low"]], 21.0)
		"barrows":
			_lift = 1.4
			await _zone(BARROWS, "hammer", Vector3(16.0, 0, -50.0), [[&"ghoul", Vector3(16.0, 0, -56.0)],
					[&"ghoul", Vector3(19.5, 0, -57.0)], [&"brute", Vector3(12.0, 0, -58.0)], [&"husk", Vector3(17.0, 0, -61.0)]],
					[[7.0, &"high"], [7.0, &"side"], [7.0, &"orbit"]], 21.0)
		"grown":
			await _grown()
		"double":
			await _double()
	quit()


# ---------------------------------------------------------------- episodes

## The Thornwood road at night, the classic sword: things leap out of the trees.
func _road() -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % "longsword")
	await _open(FOREST)
	var area := current_scene.get_node("Area")
	while not area.built or not area.has_meta(&"navigation_ready"):
		await physics_frame
	var world: Object = area.get("world")
	# A few metres before the first ambush, walking on.
	var from: Vector3 = area.to_global(world.call(&"point", world.call(&"road_x", -26.0), -26.0))
	_hero.global_position = from + Vector3.UP * 0.2
	var ahead: Vector3 = area.to_global(world.call(&"point", world.call(&"road_x", -40.0), -40.0))
	_face(ahead)
	_hero.get_node("CameraRig").call(&"snap")
	await _ticks_wait(20)
	_shots = [[5.0, &"back"], [8.0, &"game"], [8.0, &"side"]]
	var start := _frame()
	Input.action_press(&"move_forward")
	var clock := 0.0
	while clock < 21.0:
		await physics_frame
		clock += 1.0 / 60.0
		_foes = area.enemies().filter(func(foe: Node) -> bool: return foe.visible)
		if _foes.is_empty():
			_face(ahead)
			Input.action_press(&"move_forward")
		else:
			_fight()
		_direct(1.0 / 60.0)
	_done(start)


## The Ash Gatekeeper in his court, the greatsword against him.
func _gatekeeper() -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % "greatsword")
	await _open(COURT)
	await _ticks_wait(30)
	var guard: CharacterBody3D = current_scene.get_node("Guard")
	_sturdy(guard)
	_hero.global_position = guard.global_position + guard.global_basis.z * 5.0 + Vector3(0.4, 0.05, 0)
	_face(guard.global_position)
	guard.set("ai_enabled", true)
	_foes = [guard]
	await _fight_for([[6.0, &"side"], [7.0, &"low"], [7.0, &"game"]], 20.0)


## A zone with a handful of its foes: they die when beaten, the hero does not.
func _zone(scene: String, weapon: String, hero_at: Vector3, foes: Array, shots: Array, seconds: float) -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % weapon)
	await _open(scene)
	var zone: Node3D = current_scene.get("_area")
	while not zone.prepared:
		await physics_frame
	await _ticks_wait(20)
	for foe in zone.enemies():
		foe.queue_free()
	if "emergence" in zone and zone.emergence != null:
		zone.emergence.cap = 0
	_hero.global_position = _ground(zone, hero_at) + Vector3(0, 0.05, 0)
	for spec: Array in foes:
		var local: Vector3 = zone.to_local(_ground(zone, spec[1]))
		var d: Vector3 = hero_at - spec[1]
		var foe: CharacterBody3D = zone.spawn_foe(spec[0], local + Vector3(0, 0.05, 0), atan2(-d.x, -d.z))
		foe.ai_enabled = true
		_foes.append(foe)
	_face(_foes[0].global_position)
	_hero.get_node("CameraRig").call(&"snap")
	await _fight_for(shots, seconds)


## The Grown-Together in the hamlet's square, the classic sword.
func _grown() -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % "longsword")
	await _open(HAMLET)
	var zone: Node3D = current_scene.get("_area")
	while not zone.prepared or not is_instance_valid(zone.get("boss")):
		await physics_frame
	await _ticks_wait(20)
	var boss: CharacterBody3D = zone.get("boss")
	_sturdy(boss)
	_hero.global_position = boss.global_position + boss.global_basis.z * 7.0 + Vector3(0, 0.3, 0)
	_face(boss.global_position)
	_hero.get_node("CameraRig").call(&"snap")
	# Into the square: it stirs and gets up; give it time to stand.
	for i in 60 * 4:
		await physics_frame
		if boss.ai_enabled:
			break
	await _ticks_wait(90)
	_foes = [boss]
	await _fight_for([[7.0, &"game"], [6.0, &"high"], [7.0, &"orbit"]], 20.0)


## The double on the Summit, lit red, the fast sword against it.
func _double() -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % "katana")
	await _open(BELFRY)
	var area: Node3D = current_scene.get("_area")
	while not area.active:
		await physics_frame
	area.progress["boss_done"] = true
	area.progress["proving_done"] = true
	for foe in area.enemies():
		foe.queue_free()
	area.call(&"_dock")
	await _ticks_wait(10)
	var double: CharacterBody3D = area.double
	_sturdy(double)
	_hero.global_position = double.global_position + double.global_basis.z * 4.5 + Vector3(0, 0.1, 0)
	_face(double.global_position)
	_hero.get_node("CameraRig").call(&"snap")
	await _ticks_wait(30)
	_foes = [double]
	_radius = 4.2
	await _fight_for([[7.0, &"orbit"], [6.0, &"low"], [7.0, &"game"]], 20.0)


func _fight_for(shots: Array, seconds: float) -> void:
	_shots = shots
	var start := _frame()
	var clock := 0.0
	while clock < seconds:
		await physics_frame
		clock += 1.0 / 60.0
		_foes = _foes.filter(func(foe: Variant) -> bool: return is_instance_valid(foe) and foe.get_node("Combat").health > 0.0)
		_fight()
		_direct(1.0 / 60.0)
	_done(start)


# ---------------------------------------------------------------- the fighter

## One tick of the hero's fight against the nearest foe.
func _fight() -> void:
	_ticks += 1
	var combat := _hero.get_node("Combat")
	combat.health = combat.max_health
	combat.stamina = 100.0
	var rig: Node3D = _hero.get_node("CameraRig")
	var target: Node3D = null
	for foe: Node3D in _foes:
		if is_instance_valid(foe) and (target == null or foe.global_position.distance_to(_hero.global_position) < target.global_position.distance_to(_hero.global_position)):
			target = foe
	if target == null:
		Input.action_release(&"move_forward")
		rig.set("lock_target", null)
		return
	if target.has_node(^"LockPoint") and rig.get("lock_target") != target.get_node(^"LockPoint"):
		rig.set("lock_target", target.get_node(^"LockPoint"))
	_face(target.global_position)
	var gap := target.global_position.distance_to(_hero.global_position)
	var weapon = combat.get("weapon")
	var reach := 2.3 if weapon == null else clampf(float(weapon.light(0).reach) + 0.6, 1.8, 3.4)
	_roll_rest -= 1
	_wait -= 1
	# A foe's blow coming: now and then roll out of it, aside and back.
	var foe_combat := target.get_node_or_null(^"Combat")
	var foe_attack = foe_combat.get("attack") if foe_combat != null else null
	if foe_attack != null and foe_combat.action == foe_attack.clip and foe_combat.action_age < foe_attack.windup * 0.6 \
			and gap < 3.4 and _roll_rest <= 0 and combat.action == &"" and _rng.randf() < 0.35:
		_roll_rest = 100
		Input.action_release(&"move_forward")
		Input.action_press(&"move_left" if _rng.randf() < 0.5 else &"move_right")
		_press(&"roll")
		_release_later(&"move_left", 14)
		_release_later(&"move_right", 14)
		_wait = 22
		return
	if gap > reach:
		Input.action_press(&"move_forward")
		return
	Input.action_release(&"move_forward")
	if _wait > 0:
		return
	if _string <= 0:
		_string = [3, 2, 1, 3, 2][_rng.randi() % 5]
	_string -= 1
	# The last press of a string is sometimes heavy (light then heavy chains on every weapon).
	var heavy := _string == 0 and _rng.randf() < 0.45
	_press(&"heavy_attack" if heavy else &"light_attack")
	_wait = 13 if _string > 0 else 46 + _rng.randi() % 30


# ---------------------------------------------------------------- the camera

## Moves the episode's camera: the game's own, or a lens of the director's.
func _direct(delta: float) -> void:
	if _shots.is_empty():
		return
	_shot_clock += delta
	var total := 0.0
	var mode: StringName = _shots[-1][1]
	for shot: Array in _shots:
		total += float(shot[0])
		if _shot_clock < total:
			mode = shot[1]
			break
	var game := _hero.get_node("CameraRig").get_node_or_null(^"SpringArm3D/Camera3D") as Camera3D
	if game == null:
		for cam in _hero.find_children("*", "Camera3D", true, false):
			game = cam
	_hud(mode == &"game")
	if mode == &"game":
		if game != null:
			game.current = true
		return
	if _camera == null:
		_camera = Camera3D.new()
		_camera.fov = 52.0
		current_scene.add_child(_camera)
	var target: Node3D = _foes[0] if not _foes.is_empty() and is_instance_valid(_foes[0]) else null
	var hero := _hero.global_position
	var focus := hero + Vector3.UP * 1.1
	var line := Vector3(0, 0, -1)
	if target != null:
		line = target.global_position - hero
		line.y = 0.0
		if line.length() > 0.1:
			focus = hero.lerp(target.global_position, 0.5) + Vector3.UP * 1.1
		line = line.normalized() if line.length() > 0.1 else Vector3(0, 0, -1)
	var side := line.cross(Vector3.UP)
	var want: Vector3
	match mode:
		&"side":
			want = focus + side * 5.6 - line * 1.2 + Vector3.UP * 0.7
		&"low":
			want = focus - line * 3.6 + side * 2.4 - Vector3.UP * 0.45
		&"high":
			want = focus - line * 6.5 + side * 3.0 + Vector3.UP * 5.5
		&"back":
			want = hero - line * 4.2 + side * 1.1 + Vector3.UP * 2.1
		_:
			_orbit += delta * 0.32
			want = focus + Vector3(cos(_orbit), 0, sin(_orbit)) * _radius + Vector3.UP * 1.3
	want = _clear(focus, want + Vector3.UP * _lift)
	var first := not _camera.current
	_camera.global_position = want if first else _camera.global_position.lerp(want, clampf(delta * 2.2, 0.0, 1.0))
	_camera.look_at(focus, Vector3.UP)
	_camera.current = true


## Pulls the lens in towards the focus until nothing solid stands between them.
func _clear(focus: Vector3, at: Vector3) -> Vector3:
	var space := _hero.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(focus, at)
	var skip: Array[RID] = [_hero.get_rid()]
	for foe: Variant in _foes:
		if is_instance_valid(foe):
			skip.append((foe as CollisionObject3D).get_rid())
	query.exclude = skip
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return at
	return focus.lerp(hit.position, 0.85)


func _hud(shown: bool) -> void:
	for layer in current_scene.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = shown
	for layer in _hero.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = shown


# ---------------------------------------------------------------- helpers

func _open(path: String) -> void:
	change_scene_to_file(path)
	await scene_changed
	_size()
	await _ticks_wait(4)
	_hero = current_scene.get_node("Player") as CharacterBody3D
	var combat := _hero.get_node("Combat")
	combat.max_health = 1000000.0
	combat.health = 1000000.0
	# The zones' own scenes hand the hero the first of every weapon; the court's prologue arms
	# him from the meta. Either way: the episode's weapon, alone.
	_hero.arm(load(Engine.get_meta(&"hero_weapon")))


## Full HD, drawn at that size (the game's settings size the window at start).
func _size() -> void:
	DisplayServer.window_set_size(SIZE)
	root.size = SIZE


func _frame() -> int:
	return Engine.get_frames_drawn()


func _done(start: int) -> void:
	Input.action_release(&"move_forward")
	print("ACTION %d %d" % [start, _frame()])


func _sturdy(foe: Node) -> void:
	var combat := foe.get_node_or_null(^"Combat")
	if combat != null:
		combat.max_health = 1000000.0
		combat.health = 1000000.0


func _face(target: Vector3) -> void:
	var rig := _hero.get_node_or_null(^"CameraRig") as Node3D
	var to := target - _hero.global_position
	if rig != null and rig.get("lock_target") == null:
		rig.rotation.y = atan2(-to.x, -to.z)


## The hero reads blows from input events, as a pad or a mouse sends them.
func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	_release_later(action, 2)


func _release_later(action: StringName, ticks: int) -> void:
	await _ticks_wait(ticks)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	Input.action_release(action)


func _ground(zone: Node3D, local: Vector3) -> Vector3:
	var space := zone.get_world_3d().direct_space_state
	var from := zone.to_global(local + Vector3(0, 6.0, 0))
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 20.0, 1))
	return hit.position if not hit.is_empty() else zone.to_global(local)


func _ticks_wait(count: int) -> void:
	for i in count:
		await physics_frame
