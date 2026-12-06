extends SceneTree
## The opening in the Ash Court (scenes/intro/court_prologue.gd): the hero alone in the black,
## the camera drawing in, his calm lines on their cues with a voice of syllables; the dark
## thins into the court; he gets up by a bonfire with a sword in its ashes, Anxiety sitting
## beside it, the Gatekeeper nowhere; talking to Anxiety, it falls away and the Gatekeeper
## rises. A retry starts at the bonfire with the talk over and the Gatekeeper there.

const Run = preload("res://scenes/game/run.gd")
const COURT := "res://scenes/expedition/boss_court.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# The lines are checked as written (Russian), whatever language the settings start in.
	var settings: Node = root.get_node("Settings")
	settings.choice[&"language"] = 0
	settings.apply(&"language")
	Engine.set_meta(&"prologue_in_tests", true)
	Run.erase()
	change_scene_to_file(COURT)
	await scene_changed
	await physics_frame
	await physics_frame
	var court := current_scene
	var prologue: Node = court.get("prologue")
	var hero: CharacterBody3D = court.get_node("Player")
	var guard: CharacterBody3D = court.get_node("Guard")
	_check(prologue != null and prologue.phase == &"intro", "the game opens on the prologue")
	var camera := root.get_viewport().get_camera_3d()
	_check(camera != null and camera.cull_mask == prologue.HERO_LAYER and camera.environment != null
			and camera.environment.background_color == Color(0, 0, 0), "only the hero is drawn, in the black")
	var far := camera.global_position.distance_to(hero.global_position)
	_check(not hero.is_physics_processing() and not guard.visible and not guard.ai_enabled, "he lies still; the Gatekeeper is nowhere")
	var hud: CanvasLayer = court.get_node("Interface")
	_check(not hud.visible, "no HUD in the opening")
	# The lines come on their cues, in order, voiced.
	var heard: Array[String] = []
	var speech: Node = prologue.speech
	var deadline := Time.get_ticks_msec() + 40000
	var near := far
	while Time.get_ticks_msec() < deadline and prologue.phase == &"intro":
		await process_frame
		var shown: String = speech.shown_text()
		if shown != "" and (heard.is_empty() or heard[-1] != shown):
			heard.append(shown)
		var cam := root.get_viewport().get_camera_3d()
		if cam != null and cam.name == "PrologueCamera":
			near = minf(near, cam.global_position.distance_to(hero.global_position))
	_check(heard.size() == prologue.INTRO_LINES.size() and heard[0].begins_with("Нам всем"), "the four lines are spoken in order (%d: %s)" % [heard.size(), heard])
	_check(far > 50.0 and near < 4.0, "the camera draws in from a point to the body (%.0f m to %.1f m)" % [far, near])
	var bank: AudioStream = prologue.speech.get("_banks").get("hero/calm")
	_check(bank != null, "his calm voice plays under the lines")
	# The dark thins, he gets up, the game is his.
	deadline = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and prologue.phase in [&"intro", &"dissolve", &"rise"]:
		await process_frame
	_check(prologue.phase == &"bonfire" and hero.is_physics_processing() and hud.visible, "the court appears and he gets up (%s)" % prologue.phase)
	var bonfire: Node3D = court.find_child("Bonfire", true, false)
	_check(bonfire != null and bonfire.find_child("Sword", true, false) != null, "a bonfire burns in the court's middle, a sword in its ashes")
	_check(is_instance_valid(prologue.anxiety) and not guard.visible, "Anxiety sits by it; the Gatekeeper has not come")
	# The talk: Anxiety falls away, the Gatekeeper rises.
	hero.global_position = prologue.anxiety.global_position + Vector3(0, 0.05, 1.4)
	await physics_frame
	await physics_frame
	_check(prologue.can_talk(), "the hero can speak to Anxiety")
	var jolts := [0]
	prologue.speech.accent.connect(func() -> void: jolts[0] += 1)
	var hero_combat := hero.get_node("Combat")
	var held: Node3D = hero.get_node("Heading/Rig").get("_weapon_root")
	_check(hero_combat.weapon == null and hero.weapons.is_empty() and (held == null or not held.visible),
			"he woke with empty hands (%s, %d, %s)" % [hero_combat.weapon, hero.weapons.size(), held.visible if held else null])
	prologue.talk()
	deadline = Time.get_ticks_msec() + 45000
	while Time.get_ticks_msec() < deadline and prologue.choice == null:
		await process_frame
	var choice: CanvasLayer = prologue.choice
	_check(choice != null and choice.cards.size() == 4 and not guard.visible and not is_instance_valid(prologue.anxiety),
			"after the talk, with Anxiety gone, four weapons are offered and the Gatekeeper has not come")
	await process_frame
	_check(root.get_viewport().gui_get_focus_owner() == choice.cards[0], "the first card has the focus")
	var ports := choice.find_children("*", "SubViewport", true, false)
	var turning := ports.size() == 4
	for port in ports:
		turning = turning and port.own_world_3d and not port.find_children("*", "MeshInstance3D", true, false).is_empty()
	var links: Array = choice.get("_links")
	var written := links.size() == 4
	for list: Node in links:
		written = written and list.get_child_count() == 6
	_check(turning and written, "each frame turns its weapon in a world of its own and lists three links")
	# Meanwhile Anxiety has come apart: its pieces lie in a heap by the stone, on the ground, still.
	var stone: Node3D = court.find_child("AnxietySeat", true, false)
	var heap := 0
	var sunk := 0
	var moving := 0
	# Settled within a few seconds (a last piece may still be rolling to rest at two).
	for attempt in 4:
		for i in 60:
			await physics_frame
		heap = 0
		sunk = 0
		moving = 0
		for piece in prologue.bones:
			if not is_instance_valid(piece):
				continue
			if piece.global_position.distance_to(stone.global_position) < 2.2:
				heap += 1
			if piece.global_position.y < stone.global_position.y - 0.3:
				sunk += 1
			if not piece.freeze and piece.linear_velocity.length() > 0.2:
				moving += 1
		if attempt >= 1 and moving == 0:
			break
	_check(prologue.bones.size() >= 12 and heap >= prologue.bones.size() * 0.8 and sunk == 0 and moving == 0,
			"Anxiety fell apart into a still heap of %d pieces by the stone (%d near, %d sunk, %d moving)" % [prologue.bones.size(), heap, sunk, moving])
	choice.choose(2)
	await physics_frame
	await physics_frame
	var rig := guard.get_node("Heading/Rig") as Node3D
	_check(hero_combat.weapon != null and hero_combat.weapon.resource_path.ends_with("greatsword.tres") and hero.weapons.size() == 1
			and Engine.get_meta(&"hero_weapon", "").ends_with("greatsword.tres"), "the greatsword is taken and kept for the run")
	var saved := ConfigFile.new()
	_check(saved.load(Run.path()) == OK and saved.get_value("run", "bonfire", "") == "court"
			and String(saved.get_value("meta", "hero_weapon", "")).ends_with("greatsword.tres") and not saved.get_value("run", "gatekeeper_done", true),
			"taking it saves the run at the court's fire")
	_check(prologue.phase == &"rising" and guard.visible and not guard.ai_enabled and rig.position.y < -1.0,
			"the Gatekeeper begins to climb out of the ground (%s, %.1f m down)" % [prologue.phase, rig.position.y])
	deadline = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and prologue.phase != &"done":
		await process_frame
	await physics_frame
	_check(prologue.phase == &"done" and absf(rig.position.y) < 0.01 and guard.visible and guard.ai_enabled,
			"once up, the Gatekeeper stands ready")
	var parsed: Array = prologue.speech._parse("Ничего не выйдет! *Опомнись!*")
	var styles: PackedInt32Array = parsed[1]
	_check(parsed[0] == "Ничего не выйдет! Опомнись!" and styles[0] == 1 and styles[16] == 1 and styles[18] == 2 and styles[-1] == 2
			and prologue.speech._parse("Проснулся... а какой толк?")[1][0] == 0,
			"a sentence ending in ! is irritated, *Опомнись!* is stressed, the rest plain")
	_check(jolts[0] == 1 and prologue.speech._has_bank(&"anxiety", &"irritated") and prologue.speech._has_bank(&"anxiety", &"accent")
			and ResourceLoader.exists("res://assets/audio/speech/anxiety/sting.wav"),
			"Anxiety snaps in its irritated voice and the stressed word lands with a jolt (%d)" % jolts[0])
	_check(prologue.ANXIETY_LINES.size() == 5 and prologue.speech.get("_banks").has("anxiety/nervous") and prologue.speech.get("_banks").has("anxiety/resigned"),
			"Anxiety's five lines are voiced, nerves and resignation among them")
	var seat: Node3D = court.find_child("AnxietySeat", true, false)
	for i in 600:
		if _gone(prologue.bones):
			break
		await physics_frame
	_check(_gone(prologue.bones),
			"then the heap shrinks into the ground and is gone: nothing lies or hangs there")
	# Once the Gatekeeper is down: "Сменить оружие" over the fire; sit on the stone, a film
	# camera, cuts and lenses; get up again.
	court._finish(&"victory")
	var changer: Node3D = prologue.fire_weapon
	hero.global_position = court.to_global(prologue.BONFIRE) + Vector3(-1.6, 0.05, 0.6)
	for i in 3:
		await physics_frame
	_check(changer.can_change() and changer.prompt.visible and changer.prompt.position.y > 1.5,
			"by the court's fire, \"Сменить оружие\" hangs over it")
	# The free stone shows its prompt from well off, not only at arm's length.
	hero.global_position = seat.global_position + Vector3(4.0, 0.05, 3.0)
	for i in 3:
		await physics_frame
	_check(prologue.get("_sit_prompt").visible and not prologue.can_sit(), "five metres off, the stone's prompt already shows")
	hero.global_position = seat.global_position + (court.to_global(prologue.BONFIRE) - seat.global_position).normalized() * 0.9 + Vector3.UP * 0.05
	await physics_frame
	await physics_frame
	_check(prologue.can_sit(), "after the Gatekeeper he can sit on Anxiety's stone")
	prologue.sit()
	await physics_frame
	await process_frame
	saved.load(Run.path())
	_check(saved.get_value("run", "gatekeeper_done", false), "sitting by the fire saves the run, the Gatekeeper beaten")
	var watch: Node = prologue.watch
	var film := root.get_viewport().get_camera_3d()
	_check(watch.seated and film != null and film.name == "FireWatchCamera" and not hero.is_physics_processing() and not hud.visible,
			"seated, the view is the film camera's, no HUD")
	var looks := {}
	var lenses := {}
	var framed := 0
	for i in watch.SHOTS.size():
		await physics_frame
		await process_frame
		var cam := root.get_viewport().get_camera_3d()
		looks[cam.global_position.snapped(Vector3.ONE * 0.5)] = true
		lenses[roundi(cam.fov)] = true
		# The hero is in frame (his head in front of the lens, inside the picture).
		var head: Vector3 = hero.global_position + Vector3.UP * 1.1
		var in_frame := false
		if not cam.is_position_behind(head):
			var at := cam.unproject_position(head)
			var size := root.get_viewport().get_visible_rect().size
			in_frame = at.x > size.x * 0.05 and at.x < size.x * 0.95 and at.y > size.y * 0.12 and at.y < size.y * 0.88
		if in_frame:
			framed += 1
		else:
			print("  out of frame: ", watch.SHOTS[watch.shot].name)
		watch.next_shot(1)
	_check(looks.size() == watch.SHOTS.size() and lenses.size() >= 5, "%d set-ups, %d lenses" % [looks.size(), lenses.size()])
	_check(framed == watch.SHOTS.size(), "the hero is in frame in every set-up (%d / %d)" % [framed, watch.SHOTS.size()])
	var seated_at := hero.global_position
	_check(absf(seated_at.distance_to(seat.global_position)) < 0.3, "he sits on the stone")
	watch.stand()
	await physics_frame
	await process_frame
	_check(not watch.seated and root.get_viewport().get_camera_3d().name != "FireWatchCamera" and hero.is_physics_processing() and hud.visible,
			"he gets up: the game's own camera, the HUD, control back")
	# A retry: no opening, no Anxiety, the Gatekeeper there.
	change_scene_to_file(COURT)
	await scene_changed
	await physics_frame
	await physics_frame
	var again: Node = current_scene.get("prologue")
	var guard_again: Node3D = current_scene.get_node("Guard")
	_check(again.phase == &"done" and guard_again.visible and root.get_viewport().get_camera_3d().name != "PrologueCamera",
			"a retry starts at the bonfire, the talk over, the Gatekeeper there")
	for path in ["res://scenes/expedition/outer_ruins_area.tscn"]:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await process_frame
	Engine.remove_meta(&"prologue_in_tests")
	Run.erase()
	print("Prologue: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed


## Whether every piece of a heap has been freed (a freed object is not passed to a typed lambda).
func _gone(pieces: Array) -> bool:
	for piece in pieces:
		if is_instance_valid(piece):
			return false
	return true
