extends SceneTree
## Press screenshots for the store page: five 16:9 frames of the game as it plays, each staged
## in its own scene (a run through the Thornwood; the Gatekeeper with the greatsword; the hamlet's
## husks with the maul; the barrows' ghouls with the fast sword; the double on the Summit with
## the classic sword). The hero and the foes are made unkillable, the fight runs on its own AI,
## and each frame is taken at a moment the hero's blade is mid-swing near a foe.
##
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --rendering-driver opengl3 \
##         --resolution 1920x1080 --script res://tools/press_shots.gd -- <out dir>
##
## Writes <out dir>/01_run.png .. 05_double.png (default: user://press/). A second argument
## takes only the shots whose numbers it lists ("13" takes the run and the hamlet).

const WEAPONS := "res://scenes/combat/weapons/%s.tres"
const COURT := "res://scenes/expedition/boss_court.tscn"
const FOREST := "res://scenes/forest/forest.tscn"
const HAMLET := "res://scenes/zones/hamlet.tscn"
const BARROWS := "res://scenes/zones/barrows.tscn"
const BELFRY := "res://scenes/zones/belfry.tscn"

var _out := "user://press/"
var _only := ""
var _hero: CharacterBody3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0].trim_suffix("/") + "/"
	if args.size() > 1:
		_only = args[1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out) if _out.begins_with("user://") else _out)
	Engine.set_meta(&"prologue_seen", true)
	Engine.set_meta(&"anxiety_spoken", true)
	_run.call_deferred()


func _run() -> void:
	if _wanted(1):
		await _run_shot()
	if _wanted(2):
		await _court_shot()
	if _wanted(3):
		await _zone_shot(HAMLET, "03_hamlet", "hammer", Vector3(-8.0, 0, -80.0), [[&"husk", Vector3(-8.0, 0, -84.0)],
			[&"spearman", Vector3(-10.5, 0, -85.5)], [&"hooker", Vector3(-5.5, 0, -86.0)]])
	if _wanted(4):
		await _zone_shot(BARROWS, "04_barrows", "katana", Vector3(16.0, 0, -50.0), [[&"ghoul", Vector3(16.0, 0, -54.0)],
			[&"ghoul", Vector3(18.5, 0, -55.0)], [&"brute", Vector3(13.0, 0, -56.0)]])
	if _wanted(5):
		await _double_shot()
	print("press shots written to ", _out)
	quit()


func _wanted(shot: int) -> bool:
	return _only.is_empty() or _only.contains(str(shot))


## 1. A sprint down the Thornwood road at night, seen from ahead and to the side.
func _run_shot() -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % "longsword")
	await _open(FOREST)
	var area := current_scene.get_node("Area")
	while not area.built:
		await physics_frame
	for foe: Node in area.enemies():
		foe.process_mode = Node.PROCESS_MODE_DISABLED
	_hide_hud()
	# Down the lantern-lit road, from one bend toward the next.
	var world: Object = area.get("world")
	var from: Vector3 = area.to_global(world.call(&"point", -5.6, -47.0))
	var goal: Vector3 = area.to_global(world.call(&"point", -3.0, -70.0))
	_hero.global_position = from + Vector3.UP * 0.3
	var rig: Node3D = _hero.get_node("CameraRig")
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for i in 130:
		_face(_hero, goal)
		await physics_frame
	var heading := -rig.global_basis.z
	heading.y = 0.0
	heading = heading.normalized()
	var side := heading.cross(Vector3.UP)
	var shot := Camera3D.new()
	shot.fov = 46.0
	current_scene.add_child(shot)
	var space := _hero.get_world_3d().direct_space_state
	var offset := heading * 6.2 + side * 1.2
	for i in 20:
		_face(_hero, goal)
		await physics_frame
		var at := _hero.global_position
		# Ahead over the road, a little to one side (trees stand off the road), clear of anything solid.
		for candidate: Vector3 in [heading * 6.2 + side * 1.2, heading * 6.2 - side * 1.2, heading * 5.0 + side * 0.6]:
			var lens := at + candidate + Vector3.UP * 1.2
			var query := PhysicsRayQueryParameters3D.create(lens, at + Vector3.UP * 1.0)
			query.exclude = [_hero.get_rid()]
			if space.intersect_ray(query).is_empty():
				offset = candidate
				break
		shot.global_position = at + offset + Vector3.UP * 1.5
		shot.look_at(at + Vector3.UP * 0.95)
		shot.current = true
	await _snap("01_run")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")


## 2. The Ash Gatekeeper in his court, the greatsword against him.
func _court_shot() -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % "greatsword")
	await _open(COURT)
	var guard: CharacterBody3D = current_scene.get_node("Guard")
	await _ticks(30)
	_sturdy(guard)
	var at := guard.global_position + guard.global_basis.z * 3.4
	_hero.global_position = at + Vector3(0.6, 0.05, 0)
	_face(_hero, guard.global_position)
	guard.set("ai_enabled", true)
	await _fight("02_gatekeeper", [guard])


## 3 and 4. A fight in a zone with a few foes of its kinds.
func _zone_shot(scene: String, name: String, weapon: String, hero_at: Vector3, foes: Array) -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % weapon)
	await _open(scene)
	var zone: Node3D = current_scene.get("_area")
	while not zone.prepared:
		await physics_frame
	await _ticks(20)
	for foe in zone.enemies():
		foe.queue_free()
	if "emergence" in zone and zone.emergence != null:
		zone.emergence.cap = 0
	_hero.global_position = _ground(zone, hero_at) + Vector3(0, 0.05, 0)
	var fighters: Array = []
	for spec: Array in foes:
		var local: Vector3 = zone.to_local(_ground(zone, spec[1]))
		var d: Vector3 = hero_at - spec[1]
		var foe: CharacterBody3D = zone.spawn_foe(spec[0], local + Vector3(0, 0.05, 0), atan2(-d.x, -d.z))
		foe.ai_enabled = true
		_sturdy(foe)
		fighters.append(foe)
	_face(_hero, fighters[0].global_position)
	await _fight(name, fighters)


## 5. The double on the Summit, lit red, the classic sword against it.
func _double_shot() -> void:
	Engine.set_meta(&"hero_weapon", WEAPONS % "longsword")
	await _open(BELFRY)
	var area: Node3D = current_scene.get("_area")
	while not area.active:
		await physics_frame
	area.progress["boss_done"] = true
	area.progress["proving_done"] = true
	for foe in area.enemies():
		foe.queue_free()
	area.call(&"_dock")
	await _ticks(10)
	var double: CharacterBody3D = area.double
	_sturdy(double)
	_hero.global_position = double.global_position + double.global_basis.z * 3.2 + Vector3(0, 0.1, 0)
	_face(_hero, double.global_position)
	await _fight("05_double", [double])


## Lets the fight run on its own, the hero swinging, and takes the frame when his blade is
## mid-swing within reach of a foe that stands in the picture.
func _fight(name: String, foes: Array) -> void:
	var combat := _hero.get_node("Combat")
	var rig: Node = _hero.get_node("CameraRig")
	var camera := root.get_viewport().get_camera_3d()
	var light := true
	for tick in 60 * 14:
		await physics_frame
		var nearest: Node3D = null
		for foe: Node3D in foes:
			if is_instance_valid(foe) and (nearest == null or foe.global_position.distance_to(_hero.global_position) < nearest.global_position.distance_to(_hero.global_position)):
				nearest = foe
		if nearest == null:
			break
		if rig.get("lock_target") == null and nearest.has_node(^"LockPoint"):
			rig.set("lock_target", nearest.get_node(^"LockPoint"))
		var gap := nearest.global_position.distance_to(_hero.global_position)
		# Close in, then swing: lights mostly, a heavy now and then.
		_face(_hero, nearest.global_position)
		if gap > 2.4:
			Input.action_press(&"move_forward")
		else:
			Input.action_release(&"move_forward")
		if tick % 40 == 0 and gap < 3.2 and combat.action == &"":
			var press := &"light_attack" if light else &"heavy_attack"
			light = tick % 160 != 0
			_press(press)
		var attack = combat.get("attack")
		if tick > 150 and attack != null and combat.action == attack.clip and gap < 3.4:
			var age: float = combat.action_age
			if age > attack.windup * 0.9 and age < attack.windup + attack.active:
				_frame(nearest)
				await _snap(name)
				Input.action_release(&"move_forward")
				return
	Input.action_release(&"move_forward")
	await _snap(name)


## A camera off to the side of the line between the hero and the foe, on whichever side has no
## wall in the way, both in the picture.
func _frame(foe: Node3D) -> void:
	_hide_hud()
	var hero := _hero.global_position
	var line := foe.global_position - hero
	line.y = 0.0
	var mid := hero + line * 0.5 + Vector3.UP * 1.05
	var side := line.normalized().cross(Vector3.UP)
	var space := _hero.get_world_3d().direct_space_state
	var best := mid + side * 4.8 - line.normalized() * 1.6 + Vector3.UP * 1.2
	# Round the pair from the side to three-quarters behind the hero, near then farther, until
	# a lens sees both of them whole, knees to heads, past every grave and pillar.
	var found := false
	for distance: float in [4.8, 6.0]:
		for back: float in [1.6, 0.0, 3.2]:
			for sign: float in [1.0, -1.0]:
				var at := mid + side * sign * distance - line.normalized() * back + Vector3.UP * 1.2
				if _sees(space, at, [hero, foe.global_position]):
					best = at
					found = true
					break
			if found:
				break
		if found:
			break
	var shot := Camera3D.new()
	shot.fov = 50.0
	current_scene.add_child(shot)
	shot.global_position = best
	shot.look_at(mid - Vector3.UP * 0.15)
	shot.current = true


## The hero reads blows from input events, as a pad or a mouse sends them.
func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await physics_frame
	await physics_frame
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


func _open(path: String) -> void:
	change_scene_to_file(path)
	await scene_changed
	await _ticks(4)
	_hero = current_scene.get_node("Player") as CharacterBody3D
	var combat := _hero.get_node("Combat")
	combat.max_health = 1000000.0
	combat.health = 1000000.0
	# The zones' own scenes hand the hero the first of every weapon: the shot's weapon, alone.
	_hero.arm(load(Engine.get_meta(&"hero_weapon")))


func _sturdy(foe: Node) -> void:
	var combat := foe.get_node_or_null(^"Combat")
	if combat != null:
		combat.max_health = 1000000.0
		combat.health = 1000000.0


func _face(body: Node3D, target: Vector3) -> void:
	var rig := body.get_node_or_null(^"CameraRig") as Node3D
	var to := target - body.global_position
	if rig != null:
		rig.rotation.y = atan2(-to.x, -to.z)


## Whether a lens at `at` sees each body at its knees, its chest and its head.
func _sees(space: PhysicsDirectSpaceState3D, at: Vector3, bodies: Array) -> bool:
	for body: Vector3 in bodies:
		for height: float in [0.45, 1.1, 1.6]:
			# Every layer: braziers and headstones stand on layers of their own.
			var query := PhysicsRayQueryParameters3D.create(at, body + Vector3.UP * height)
			var hit := space.intersect_ray(query)
			if not hit.is_empty() and hit.position.distance_to(body + Vector3.UP * height) > 0.6:
				return false
	return true


func _ground(zone: Node3D, local: Vector3) -> Vector3:
	var space := zone.get_world_3d().direct_space_state
	var from := zone.to_global(local + Vector3(0, 6.0, 0))
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 20.0, 1))
	return hit.position if not hit.is_empty() else zone.to_global(local)


func _hide_hud() -> void:
	for layer in current_scene.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false


func _snap(name: String) -> void:
	# Full HD, drawn at that size: a script's root does not follow the window by itself (the
	# game's settings size the window at start), and the interface's scaling, hidden here anyway,
	# would draw the frame at the base 1152 x 648.
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1920, 1080)
	await process_frame
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(_out + name + ".png")
	print("  ", name)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
