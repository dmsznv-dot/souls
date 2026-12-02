extends Node3D
## One of the hero's parts, sitting on a stone by a bonfire (docs/story.md, "Voices"): his own
## shape in its own colours (the rig's `shade`), turned to the fire, its head following him.
## Come up to it and it talks; he does not answer, and no name is shown: who it is is for the
## player to work out. Then it comes apart like a skeleton (scenes/intro/bone_collapse.gd) and
## the heap stays. From then on he can sit on its stone, and the view goes to the film camera
## around the fire (scenes/intro/fire_watch.gd) until he gets up.
##
## Talked once per run: `spoken_meta` on the Engine remembers it across a death and a retry.
## Used by Apathy at the Thornwood bonfire (scenes/forest/forest_area.gd) and by Fear at the
## crossing's fire (scenes/zones/crossing_area.gd). One given no lines only sits.

const RIG := preload("res://scenes/characters/duelist_rig.tscn")
const SitPose = preload("res://scenes/characters/sit_pose.gd")
const Speech = preload("res://scenes/ui/speech.gd")
const FireWatch = preload("res://scenes/intro/fire_watch.gd")
const BoneCollapse = preload("res://scenes/intro/bone_collapse.gd")

const TALK_REACH := 2.0
const SIT_REACH := 1.8
## The free stone shows its prompt from this far, so it can be found.
const SIT_SEEN := 10.0
## Silence after each line has faded.
const LINE_GAP := 1.2

signal talked

## &"waiting" (sitting, will talk), &"talk", &"done" (gone; the stone is free).
var phase := &"waiting"
var hero: CharacterBody3D
var host: Node
var speech: Speech
var watch: FireWatch
var bones: Array[RigidBody3D] = []
var speaker: StringName
var lines: Array = []
var spoken_meta: StringName
## What it says if the hero comes before he is meant to (ready() not yet true): it says only this,
## stays sitting and can be spoken to again; the full talk waits until ready() holds.
var early_lines: Array = []
var ready_check: Callable
var _rig: Node3D
var _seat: StaticBody3D
var _fire: Vector3
var _talk_prompt: Label3D
var _sit_prompt: Label3D


## host: the scene that holds the HUD ("Interface") and takes the film camera; fire: the bonfire's
## place; seat: where the stone stands (on the ground).
func setup(host_node: Node, hero_body: CharacterBody3D, fire: Vector3, seat: Vector3, shade: StringName,
		voice: StringName, said: Array, meta: StringName) -> void:
	host = host_node
	hero = hero_body
	_fire = fire
	speaker = voice
	lines = said
	spoken_meta = meta
	speech = Speech.new()
	speech.name = "Speech"
	add_child(speech)
	# A frightened word sets the view shuddering, softly.
	speech.fright.connect(func() -> void:
		var rig := hero.get_node_or_null(^"CameraRig") if hero != null else null
		if rig != null and rig.has_method(&"add_trauma"):
			rig.add_trauma(0.18))
	_build_seat(seat)
	if Engine.get_meta(spoken_meta, false):
		phase = &"done"
		return
	_rig = RIG.instantiate()
	_rig.set("shade", shade)
	_seat.add_child(_rig)
	var held: Node3D = _rig.get("_weapon_root")
	if held != null:
		held.visible = false
	# The rig faces its -Z; the stone faces the fire.
	_rig.position = Vector3(0, 0, 0.05)
	# One with nothing to say just sits.
	if not lines.is_empty():
		_talk_prompt = _prompt("E / A   Говорить", seat + Vector3(0, 1.7, 0))


func _build_seat(at: Vector3) -> void:
	_seat = StaticBody3D.new()
	_seat.name = "Seat"
	_seat.collision_layer = 1
	_seat.collision_mask = 0
	add_child(_seat)
	_seat.global_position = at
	var to_fire := _fire - at
	_seat.global_rotation.y = atan2(-to_fire.x, -to_fire.z)
	var view := MeshInstance3D.new()
	var block := BoxMesh.new()
	block.size = Vector3(0.7, FireWatch.SEAT_TOP, 0.55)
	view.mesh = block
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.3, 0.29, 0.3)
	stone.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	view.material_override = stone
	_seat.add_child(view)
	view.position = Vector3(0, FireWatch.SEAT_TOP * 0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = block.size
	shape.shape = box
	_seat.add_child(shape)
	shape.position = view.position
	_sit_prompt = _prompt("E / A   Сесть", at + Vector3(0, 1.2, 0))
	watch = FireWatch.new()
	watch.name = "FireWatch"
	add_child(watch)
	watch.setup(host, hero, _seat.global_transform, _fire)


func _prompt(text: String, at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 40
	label.pixel_size = 0.004
	label.outline_size = 8
	label.visible = false
	add_child(label)
	label.global_position = at
	return label


func _reach(to: float) -> bool:
	return hero != null and hero.is_physics_processing() and hero.global_position.distance_to(_seat.global_position) < to


func can_talk() -> bool:
	return phase == &"waiting" and not lines.is_empty() and is_instance_valid(_rig) and not speech.speaking and _reach(TALK_REACH)


func can_sit() -> bool:
	return phase == &"done" and not watch.seated and _reach(SIT_REACH)


## Whether this has the interact button near the fire just now (the bonfire's own rest waits).
func busy() -> bool:
	return can_talk() or can_sit() or phase in [&"talk", &"early"] or watch.seated


func _physics_process(delta: float) -> void:
	if is_instance_valid(_rig):
		_rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, delta)
		SitPose.apply(_rig.get("skeleton"), 0.37, 0.4)
		if hero != null:
			_rig.set("look_target", hero.global_position + Vector3(0, 1.5, 0))
	if is_instance_valid(_talk_prompt):
		_talk_prompt.visible = can_talk()
	_sit_prompt.visible = phase == &"done" and not watch.seated and _reach(SIT_SEEN)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact"):
		return
	if can_talk():
		get_viewport().set_input_as_handled()
		talk()
	elif can_sit():
		get_viewport().set_input_as_handled()
		sit()


## It talks, unanswered, line by line; then it comes apart. Come too early, it says its early
## words and stays.
func talk() -> void:
	if phase != &"waiting":
		return
	if not early_lines.is_empty() and ready_check.is_valid() and not ready_check.call():
		await _say_early()
		return
	phase = &"talk"
	if is_instance_valid(_talk_prompt):
		_talk_prompt.queue_free()
	hero.set("can_fight", false)
	for line: Array in lines:
		var text := String(line[1])
		await speech.say(speaker, line[0], text, 1.4 if text == "..." else 2.4)
		await get_tree().create_timer(LINE_GAP, false).timeout
	Engine.set_meta(spoken_meta, true)
	var fx := get_node_or_null(^"/root/RetroFX")
	if fx != null:
		fx.dust(_seat.global_position + Vector3(0, 0.6, 0), 18, 0.5)
	bones = BoneCollapse.scatter(_rig, self, _seat.global_position + Vector3(0, 0.75, 0), _seat.global_position - _fire, 11)
	_rig = null
	hero.set("can_fight", true)
	phase = &"done"
	talked.emit()


func _say_early() -> void:
	phase = &"early"
	if is_instance_valid(_talk_prompt):
		_talk_prompt.visible = false
	hero.set("can_fight", false)
	for line: Array in early_lines:
		await speech.say(speaker, line[0], String(line[1]), 2.4)
		await get_tree().create_timer(LINE_GAP, false).timeout
	hero.set("can_fight", true)
	phase = &"waiting"


func sit() -> void:
	if not can_sit():
		return
	_sit_prompt.visible = false
	BoneCollapse.clear_seat(bones, _seat, FireWatch.SEAT_TOP)
	watch.sit()


func seat_position() -> Vector3:
	return _seat.global_position
