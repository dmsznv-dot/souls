extends Node
## The opening of the road, in the Ash Court (docs/story.md, "Prologue").
##
## A point of light in the black. The camera draws slowly toward it, and it is the hero, lying
## senseless in nothing, cut out of the dark (only his body is drawn). His thoughts come as
## subtitles in his calm voice (scenes/ui/speech.gd), line by line on their cues. Then the dark
## thins away and the court is there around him: a bonfire in its middle with a sword driven
## into the ashes, and beside it, sitting, his double Anxiety. He gets up.
##
## The Gatekeeper is not there yet. When the hero comes up to Anxiety it talks (he does not
## answer), then it comes apart like the skeleton it is: every piece of it drops to the stones and
## stays there in a heap. The Gatekeeper rises at his post: the fight begins.
##
## After the Gatekeeper the hero can sit on Anxiety's stone; the view goes to a film camera
## around the fire (scenes/intro/fire_watch.gd) until he gets up.
##
## Played once: a retry after a death starts at the bonfire, the talk already over.

const SitPose = preload("res://scenes/characters/sit_pose.gd")
const Props = preload("res://scenes/forest/forest_props.gd")
const Speech = preload("res://scenes/ui/speech.gd")
const ShaderWarmup = preload("res://scenes/fx/shader_warmup.gd")
const FireWatch = preload("res://scenes/intro/fire_watch.gd")
const BoneCollapse = preload("res://scenes/intro/bone_collapse.gd")
const WeaponChoice = preload("res://scenes/intro/weapon_choice.gd")
const FireWeapon = preload("res://scenes/intro/fire_weapon.gd")
const Run = preload("res://scenes/game/run.gd")
const FLASK_SLOT = preload("res://scenes/ui/flask_slot.gd")
const RIG := preload("res://scenes/characters/duelist_rig.tscn")
## What a hero carries when a run somehow skipped the choice.
const DEFAULT_WEAPON := "res://scenes/combat/weapons/longsword.tres"
## The Gatekeeper climbs out of the ground this slowly, from this deep.
const GUARD_RISE := 4.5
const GUARD_DEPTH := 2.6

## The only layer the opening camera draws: the hero's body in the black.
const HERO_LAYER := 1 << 18
## In the middle of the forecourt behind the yard (scenes/expedition/court_extension.gd): the
## hero wakes by the fire, walks up through the old parapet's gap and meets the Gatekeeper in
## his ring by the gate.
const BONFIRE := Vector3(0.0, 0.0, 19.0)
const HERO_LIES := Vector3(0.0, 0.0, 21.7)
const ANXIETY_SEAT := Vector3(1.75, 0.0, 18.3)
## Where a retry stands the hero: beside the fire, facing the yard.
const HERO_RISES := Vector3(-1.2, 0.0, 21.0)
## The approach: from this far off to this near, over this long.
const FAR := 70.0
const NEAR := 3.0
const APPROACH := 26.0
## The opening's lines: [seconds from the start, text]. Calm, in the hero's own voice.
const INTRO_LINES := [
	[2.5, "Нам всем свойственно думать о своих ошибках."],
	[8.5, "Кто-то даже не может спокойно спать, прокручивая их снова и снова."],
	[15.0, "И даже если он пытается идти дальше..."],
	[20.5, "...его всё равно затягивает обратно."],
]
## Anxiety at the bonfire: [speaker, emotion, text]. He does not answer.
const ANXIETY_LINES := [
	[&"anxiety", &"calm", "Проснулся... а какой толк?"],
	[&"anxiety", &"nervous", "Только не говори, что ты хочешь пойти туда... Ты же понимаешь, что это мёртвый номер?"],
	[&"anxiety", &"panic", "Ничего не выйдет! *Опомнись!*"],
	[&"anxiety", &"calm", "..."],
	[&"anxiety", &"resigned", "А знаешь что, дело твоё..."],
]
const SIT_REACH := 1.8
## The free stone shows its prompt from this far, so it can be found.
const SIT_SEEN := 10.0
## Silence between Anxiety's lines, after each has faded.
const LINE_GAP := 0.9
const TALK_REACH := 2.6

signal finished_intro
signal talk_done

var court: Node3D
var hero: CharacterBody3D
var guard: CharacterBody3D
var speech: Speech
var anxiety: Node3D
var phase := &"setup"
## The weapon choice while it is on screen.
var choice: CanvasLayer
var _watching_slot := false
var _anxiety_rig: Node3D
var _hero_rig: Node3D
var _camera: Camera3D
var _key: DirectionalLight3D
var _port: SubViewport
var _port_camera: Camera3D
var _game_camera: Camera3D
var _clock := 0.0
var _rise := 0.0
var _prompt: Label3D
var _bonfire: Node3D
var _skip := false
var _seat: StaticBody3D
var _sit_prompt: Label3D
var watch: FireWatch
var bones: Array[RigidBody3D] = []
## "Сменить оружие" over the fire, once the weapon has been taken.
var fire_weapon: FireWeapon


## Whether the prologue runs here: not in headless test runs unless a test asks for it.
static func wanted() -> bool:
	if Engine.has_meta(&"prologue_in_tests"):
		return true
	return DisplayServer.get_name() != "headless"


func setup(court_node: Node3D) -> void:
	court = court_node
	hero = court.get_node("Player")
	guard = court.get_node("Guard")
	_hero_rig = hero.get_node("Heading/Rig")
	speech = Speech.new()
	speech.name = "Speech"
	court.add_child(speech)
	# A stressed word jolts the view.
	speech.accent.connect(func() -> void:
		var rig := hero.get_node_or_null(^"CameraRig")
		if rig != null and rig.has_method(&"add_trauma"):
			rig.add_trauma(0.32))
	_build_bonfire()
	_build_seat()
	fire_weapon = FireWeapon.new()
	fire_weapon.name = "FireWeapon"
	court.add_child(fire_weapon)
	fire_weapon.position = BONFIRE
	fire_weapon.setup(hero, 2.0, func() -> bool: return phase == &"done" and _calm() and not watch.seated)
	fire_weapon.changed.connect(func(_weapon: SoulsWeapon) -> void: save())
	var spoken: bool = Engine.get_meta(&"anxiety_spoken", false)
	# The hero wakes empty-handed; the weapon taken at the fire stays his for the run.
	var taken: String = Engine.get_meta(&"hero_weapon", "")
	if not taken.is_empty():
		hero.arm(load(taken))
	elif not spoken:
		hero.disarm()
	else:
		hero.arm(load(DEFAULT_WEAPON))
	if not spoken:
		_hide_guard(true)
		_seat_anxiety()
	if Engine.get_meta(&"prologue_seen", false):
		phase = &"bonfire" if not spoken else &"done"
		# A retry: up by the fire again, the yard and its Gatekeeper ahead.
		hero.global_position = court.to_global(HERO_RISES) + Vector3(0, 0.03, 0)
		(hero.get_node("Heading") as Node3D).global_rotation.y = 0.0
		var rig := hero.get_node_or_null(^"CameraRig") as Node3D
		if rig != null:
			rig.rotation.y = 0.0
		hero.reset_physics_interpolation()
		return
	_start_intro()


# ---------------------------------------------------------------- the opening

func _start_intro() -> void:
	phase = &"intro"
	Engine.set_meta(&"prologue_seen", true)
	_set_hud(false)
	hero.global_position = court.to_global(HERO_LIES) + Vector3(0, 0.03, 0)
	hero.set("can_fight", false)
	hero.set_physics_process(false)
	(hero.get_node("Heading") as Node3D).global_rotation.y = 0.0
	# The game's camera goes behind him now, looking up the forecourt to the yard: the opening's
	# camera hands over to it at the end, and it must be where he lies, not where the scene
	# first put him (a flight through the walls to the yard's far side, then a jump).
	var orbit := hero.get_node_or_null(^"CameraRig") as Node3D
	if orbit != null:
		orbit.rotation.y = 0.0
		if orbit.has_method(&"snap"):
			orbit.snap()
	_mark_hero(hero)
	_game_camera = court.get_viewport().get_camera_3d()
	# While the screen is black: the court drawn all around where he will stand (reads the game
	# camera's mask now, before the opening's own camera takes over).
	ShaderWarmup.look_around(court, court.to_global(HERO_LIES), 2)
	_camera = Camera3D.new()
	_camera.name = "PrologueCamera"
	_camera.cull_mask = HERO_LAYER
	_camera.fov = 38.0
	var black := Environment.new()
	black.background_mode = Environment.BG_COLOR
	black.background_color = Color(0, 0, 0)
	black.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	black.ambient_light_color = Color(0.55, 0.58, 0.66)
	black.ambient_light_energy = 0.6
	_camera.environment = black
	court.add_child(_camera)
	# A soft key light that falls only on him, so the cut-out reads in the black; it fades as the court appears.
	_key = DirectionalLight3D.new()
	_key.name = "PrologueKey"
	# A light is culled by the camera's mask like any visual, so it sits on his layer too.
	_key.layers = HERO_LAYER
	_key.light_cull_mask = HERO_LAYER
	_key.light_color = Color(0.86, 0.84, 0.8)
	_key.light_energy = 1.3
	_key.shadow_enabled = false
	court.add_child(_key)
	_key.global_rotation = Vector3(deg_to_rad(-58.0), deg_to_rad(28.0), 0.0)
	_place_camera(0.0)
	_camera.current = true
	_prerender_court()
	_speak_intro()


## The court is not drawn at all in the opening, so the first frame of the dissolve would compile
## every one of its shaders at once (a freeze of a second or more). Draw it once now, unseen,
## from where the dissolve will look, while the screen is still black; the dissolve reuses it.
func _prerender_court() -> void:
	_port = SubViewport.new()
	_port.name = "CourtView"
	_port.size = court.get_viewport().get_visible_rect().size
	_port.world_3d = court.get_viewport().world_3d
	_port.render_target_update_mode = SubViewport.UPDATE_ONCE
	court.add_child(_port)
	_port_camera = Camera3D.new()
	_port_camera.fov = _camera.fov
	_port.add_child(_port_camera)
	var target := court.to_global(HERO_LIES) + Vector3(0, 0.35, 0)
	_port_camera.global_position = target + Vector3(0.35, 0.45, 1.0).normalized() * NEAR
	_port_camera.look_at(target, Vector3.UP)
	_port_camera.current = true


## Every visible part of the hero is drawn on the opening's own layer too.
func _mark_hero(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers |= HERO_LAYER
	for child in node.get_children():
		_mark_hero(child)


## The camera on its way in: high and far over the body, settling low and near.
func _place_camera(t: float) -> void:
	var eased := 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 2.4)
	var distance := lerpf(FAR, NEAR, eased)
	var target := court.to_global(HERO_LIES) + Vector3(0, 0.35, 0)
	var direction := Vector3(0.35, lerpf(0.9, 0.45, eased), 1.0).normalized()
	_camera.global_position = target + direction * distance
	_camera.look_at(target, Vector3.UP)


func _speak_intro() -> void:
	var start := Time.get_ticks_msec()
	for line: Array in INTRO_LINES:
		var due := start + int(float(line[0]) * 1000.0)
		while Time.get_ticks_msec() < due and not _skip:
			await court.get_tree().process_frame
		if _skip:
			return
		await speech.say(&"hero", &"calm", String(line[1]), 1.6)


## The dark thins away: the court is drawn into the frame over a few seconds (a second view of
## the whole world, the same camera, laid over the black and brought up).
func _dissolve() -> void:
	phase = &"dissolve"
	# Skipped early: the camera settles near him first, so the court still comes up round him.
	if _clock < APPROACH:
		var settle := court.create_tween()
		settle.tween_method(_place_camera, clampf(_clock / APPROACH, 0.0, 1.0), 1.0, 1.2).set_trans(Tween.TRANS_SINE)
		await settle.finished
	var port := _port
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_port_camera.global_transform = _camera.global_transform
	var layer := CanvasLayer.new()
	layer.layer = 30
	court.add_child(layer)
	var view := TextureRect.new()
	view.texture = port.get_texture()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.modulate.a = 0.0
	layer.add_child(view)
	var tween := court.create_tween()
	tween.tween_property(view, ^"modulate:a", 1.0, 3.5).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(_key, ^"light_energy", 0.0, 3.5)
	await tween.finished
	_key.queue_free()
	_camera.cull_mask = 0xFFFFF
	_camera.environment = null
	layer.queue_free()
	port.queue_free()
	# Over to the game's own camera, then the hero gets up.
	var to_game := court.create_tween()
	to_game.tween_property(_camera, ^"global_transform", _game_camera.global_transform, 1.4).set_trans(Tween.TRANS_SINE)
	await to_game.finished
	_game_camera.current = true
	_camera.queue_free()
	phase = &"rise"
	_rise = 0.0


func _physics_process(delta: float) -> void:
	_clock += delta
	match phase:
		&"intro":
			_hero_rig.apply_motion(&"dead", 1.0, Vector2.ZERO, delta)
			_place_camera(_clock / APPROACH)
			if _clock >= APPROACH or _skip:
				_dissolve()
		&"dissolve":
			_hero_rig.apply_motion(&"dead", 1.0, Vector2.ZERO, delta)
		&"rise":
			# Getting up: the fall played back, slowly.
			_rise += delta / 1.6
			_hero_rig.apply_motion(&"dead", clampf(1.0 - _rise, 0.0, 1.0), Vector2.ZERO, delta)
			if _rise >= 1.0:
				hero.set_physics_process(true)
				hero.set("can_fight", true)
				_set_hud(true)
				finished_intro.emit()
				phase = &"bonfire" if is_instance_valid(anxiety) else &"done"
		&"bonfire":
			_tend_anxiety(delta)
		&"done":
			if is_instance_valid(_sit_prompt):
				_sit_prompt.visible = _seat_free() and hero.global_position.distance_to(_seat.global_position) < SIT_SEEN
	if is_instance_valid(_anxiety_rig) and phase in [&"intro", &"dissolve", &"rise", &"bonfire", &"talk"]:
		_anxiety_rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, delta)
		SitPose.apply(_anxiety_rig.get("skeleton"), 0.37, 0.35)


func _unhandled_input(event: InputEvent) -> void:
	if phase == &"intro" and _clock > 1.0 and (event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_cancel")):
		_skip = true
		get_viewport().set_input_as_handled()
	elif phase == &"bonfire" and event.is_action_pressed(&"interact") and can_talk():
		get_viewport().set_input_as_handled()
		talk()
	elif event.is_action_pressed(&"interact") and can_sit():
		get_viewport().set_input_as_handled()
		sit()


# ---------------------------------------------------------------- the bonfire and Anxiety

func _build_bonfire() -> void:
	_bonfire = lit_bonfire()
	court.add_child(_bonfire)
	_bonfire.position = BONFIRE


## A lit bonfire with the hero's own sword driven into the ashes at a slant (also the title's).
static func lit_bonfire(with_sword: bool = true) -> Node3D:
	var bonfire: Node3D = Props.bonfire(false)
	var fire := bonfire.get_node("Fire")
	for flames in fire.find_children("*", "CPUParticles3D", true, false):
		# Started once the bonfire is in the world (emitting reads its place).
		flames.set_deferred(&"emitting", true)
	var light := fire.get_node("BonfireLight") as OmniLight3D
	light.light_energy = 3.4
	light.omni_range = 7.0
	if not with_sword:
		return bonfire
	var sword := blade()
	bonfire.add_child(sword)
	sword.position = Vector3(0.05, -0.15, 0.0)
	sword.rotation = Vector3(0.18, 0.4, -0.22)
	return bonfire


## The hero's sword on its own, point down, the blade's tip at the origin.
static func blade() -> Node3D:
	var sword := Node3D.new()
	sword.name = "Sword"
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.72, 0.74, 0.76)
	steel.metallic = 0.6
	steel.roughness = 0.35
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.12, 0.1)
	for part: Array in [[Vector3(0, 0.55, 0), Vector3(0.07, 1.1, 0.016), steel], [Vector3(0, 1.12, 0), Vector3(0.34, 0.05, 0.06), dark],
			[Vector3(0, 1.32, 0), Vector3(0.045, 0.36, 0.045), dark], [Vector3(0, 1.52, 0), Vector3(0.08, 0.06, 0.08), steel]]:
		var view := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[1]
		view.mesh = mesh
		view.material_override = part[2]
		sword.add_child(view)
		view.position = part[0]
	return sword


func _seat_anxiety() -> void:
	anxiety = Node3D.new()
	anxiety.name = "Anxiety"
	court.add_child(anxiety)
	anxiety.position = ANXIETY_SEAT
	# The double on the stone, turned to the fire.
	_anxiety_rig = RIG.instantiate()
	_anxiety_rig.set("shade", &"anxiety")
	_anxiety_rig.set("weapon", null)
	anxiety.add_child(_anxiety_rig)
	_anxiety_rig.position = Vector3(0, 0, 0.1)
	# Empty-handed, as every double by a fire.
	var held: Node3D = _anxiety_rig.get("_weapon_root")
	if held != null:
		held.visible = false
	var to_fire := BONFIRE - ANXIETY_SEAT
	# The rig faces its -Z: turned so that -Z points at the fire.
	anxiety.rotation.y = atan2(-to_fire.x, -to_fire.z)
	_prompt = Label3D.new()
	_prompt.text = "E / A   Говорить"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 40
	_prompt.pixel_size = 0.004
	_prompt.outline_size = 8
	_prompt.visible = false
	court.add_child(_prompt)
	_prompt.position = ANXIETY_SEAT + Vector3(0, 1.7, 0)


## The stone by the fire: Anxiety's seat, and the hero's once the Gatekeeper is down.
func _build_seat() -> void:
	_seat = StaticBody3D.new()
	_seat.name = "AnxietySeat"
	_seat.collision_layer = 1
	_seat.collision_mask = 0
	court.add_child(_seat)
	_seat.position = ANXIETY_SEAT
	var to_fire := BONFIRE - ANXIETY_SEAT
	_seat.rotation.y = atan2(-to_fire.x, -to_fire.z)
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
	_sit_prompt = Label3D.new()
	_sit_prompt.text = "E / A   Сесть"
	_sit_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sit_prompt.no_depth_test = true
	_sit_prompt.font_size = 40
	_sit_prompt.pixel_size = 0.004
	_sit_prompt.outline_size = 8
	_sit_prompt.visible = false
	court.add_child(_sit_prompt)
	_sit_prompt.position = ANXIETY_SEAT + Vector3(0, 1.2, 0)
	watch = FireWatch.new()
	watch.name = "FireWatch"
	add_child(watch)
	watch.setup(court, hero, _seat.global_transform, court.to_global(BONFIRE))


## Once Anxiety is gone: near the stone, not already sitting, and not while the Gatekeeper hunts
## the hero or once the hero has fallen: before the fight, after it, and after every retry.
func can_sit() -> bool:
	return _seat_free() and hero.global_position.distance_to(_seat.global_position) < SIT_REACH


func _seat_free() -> bool:
	return phase == &"done" and _calm() and not watch.seated and hero.is_physics_processing()


## Not while the Gatekeeper hunts the hero, nor once the hero has fallen.
func _calm() -> bool:
	var guard: Node = court.get_node_or_null(^"Guard")
	var hunted: bool = guard != null and guard.is_visible_in_tree() and guard.has_method(&"is_engaged") and guard.is_engaged()
	return court.get("outcome") != &"defeat" and not hunted


## The court's fire as the place to wake (scenes/game/run.gd), the Gatekeeper dead or not.
func save() -> void:
	Run.save(&"court", null, court.get("outcome") == &"victory")


func sit() -> void:
	if not can_sit():
		return
	_sit_prompt.visible = false
	# Whatever of Anxiety lies on the stone is brushed off to its foot.
	BoneCollapse.clear_seat(bones, _seat, FireWatch.SEAT_TOP)
	watch.sit()
	save()


func can_talk() -> bool:
	return phase == &"bonfire" and is_instance_valid(anxiety) and not speech.speaking \
			and hero.global_position.distance_to(anxiety.global_position) < TALK_REACH


func _tend_anxiety(_delta: float) -> void:
	if is_instance_valid(_prompt):
		_prompt.visible = can_talk()
	# Its head follows the hero.
	if is_instance_valid(_anxiety_rig):
		_anxiety_rig.set("look_target", hero.global_position + Vector3(0, 1.5, 0))


## The talk; then Anxiety falls away into ash and the Gatekeeper rises.
func talk() -> void:
	if phase != &"bonfire":
		return
	phase = &"talk"
	_prompt.visible = false
	hero.set("can_fight", false)
	for line: Array in ANXIETY_LINES:
		var who: StringName = line[0]
		var text := String(line[2])
		# Unnamed: who speaks is for the player to work out.
		await speech.say(who, line[1], text, 1.2 if text == "..." else 2.0)
		# It takes its time between lines.
		await court.get_tree().create_timer(LINE_GAP, false).timeout
	Engine.set_meta(&"anxiety_spoken", true)
	var fx := court.get_node_or_null(^"/root/RetroFX")
	if fx != null:
		fx.dust(anxiety.global_position + Vector3(0, 0.6, 0), 18, 0.5)
	_collapse()
	await court.get_tree().create_timer(1.6, false).timeout
	# Empty hands: a weapon is taken at the fire before anything else.
	await _choose_weapon()
	await _raise_guard()
	hero.set("can_fight", true)
	phase = &"done"
	talk_done.emit()


## The four weapons on offer (scenes/intro/weapon_choice.gd); the hero stands still meanwhile.
func _choose_weapon() -> void:
	phase = &"choose"
	hero.set_physics_process(false)
	hero.velocity = Vector3.ZERO
	var mouse_before := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# No pause over the choice: Enter takes a card here.
	court.add_to_group(&"no_pause")
	choice = WeaponChoice.new()
	court.add_child(choice)
	var weapon: SoulsWeapon = await choice.chosen
	choice = null
	court.remove_from_group(&"no_pause")
	Input.mouse_mode = mouse_before
	hero.arm(weapon)
	Engine.set_meta(&"hero_weapon", weapon.resource_path)
	hero.set_physics_process(true)
	save()


## The Gatekeeper climbs out of the ground at his post: dust and the ground shaking as his body
## comes up over a few seconds; he can be struck, locked and fights only once he stands.
func _raise_guard() -> void:
	phase = &"rising"
	var rig := guard.get_node("Heading/Rig") as Node3D
	guard.visible = true
	guard.process_mode = Node.PROCESS_MODE_INHERIT
	guard.set("ai_enabled", false)
	(guard as CollisionObject3D).collision_layer = 0
	var lock := guard.get_node_or_null(^"LockPoint") as Node3D
	if lock != null:
		lock.visible = false
	rig.position.y = -GUARD_DEPTH
	var fx := court.get_node_or_null(^"/root/RetroFX")
	var camera := hero.get_node_or_null(^"CameraRig")
	var tween := court.create_tween()
	tween.tween_property(rig, ^"position:y", 0.0, GUARD_RISE).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var clock := 0.0
	while clock < GUARD_RISE:
		if fx != null:
			fx.dust(guard.global_position + Vector3.UP * 0.1, 14, 0.9)
		if camera != null and camera.has_method(&"add_trauma"):
			camera.add_trauma(0.12)
		await court.get_tree().create_timer(0.5, false).timeout
		clock += 0.5
	if fx != null:
		fx.shockwave(guard.global_position + Vector3.UP * 0.1, 1.2)
	rig.position.y = 0.0
	_hide_guard(false)
	if lock != null:
		lock.visible = true
	if guard.has_method(&"hold_attacks"):
		guard.hold_attacks(0.8)


## Anxiety comes apart like the skeleton it is: every piece of the body leaves its bone and falls
## as a loose body of its own, the legs giving first, the skull last, tipping back off the stone
## away from the fire; after a few seconds the heap is still for good.
func _collapse() -> void:
	var rig := _anxiety_rig
	_anxiety_rig = null
	if not is_instance_valid(rig):
		return
	bones = BoneCollapse.scatter(rig, court, anxiety.global_position + Vector3(0, 0.75, 0), anxiety.global_position - court.to_global(BONFIRE))
	anxiety.queue_free()
	anxiety = null


func _hide_guard(hidden: bool) -> void:
	guard.visible = not hidden
	guard.process_mode = Node.PROCESS_MODE_DISABLED if hidden else Node.PROCESS_MODE_INHERIT
	guard.set("ai_enabled", not hidden)
	var meters := court.get_node_or_null(^"Interface/GuardMeters")
	if meters != null:
		(meters as CanvasItem).visible = not hidden
	(guard as CollisionObject3D).collision_layer = 0 if hidden else 4


func _set_hud(on: bool) -> void:
	var hud := court.get_node_or_null(^"Interface")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = on
	# The flask's slot is a layer of the hero's own (scenes/ui/flask_slot.gd).
	var slot := hero.get_node_or_null(^"FlaskSlot") as CanvasLayer
	if slot != null:
		slot.visible = on
	elif not on and not _watching_slot:
		# Added a frame after the hero, and named only in its own _ready: know it by its script.
		_watching_slot = true
		hero.child_entered_tree.connect(func(node: Node) -> void:
			if node.get_script() == FLASK_SLOT and phase in [&"intro", &"dissolve", &"rise"]:
				(node as CanvasLayer).visible = false)
	if on and not is_instance_valid(anxiety):
		return
	var meters := court.get_node_or_null(^"Interface/GuardMeters")
	if meters != null and is_instance_valid(anxiety):
		(meters as CanvasItem).visible = false
