extends SceneTree
## The run's save (scenes/game/run.gd) and the weapon change at the fires
## (scenes/intro/fire_weapon.gd): a save written at a fire reads back as it was; "Продолжить"
## wakes the hero by the crossing's fire with the Thornwood as he left it (the clearing's fire
## lit, the Gatekeeper gone, his weapon, his flasks); at a lit fire "Сменить оружие" shows, opens
## the four frames on the weapon in hand, a new one is taken and saved, Esc keeps the one he has;
## resting saves the fire as the place to wake.

const Run = preload("res://scenes/game/run.gd")
const GAME := "res://scenes/expedition/boss_court.tscn"
const GREATSWORD := "res://scenes/combat/weapons/greatsword.tres"
const HAMMER := "res://scenes/combat/weapons/hammer.tres"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# A save as the crossing's fire would write it, from a stand-in for the Thornwood.
	Run.erase()
	_check(not Run.has_save(), "no save at first")
	var stand_in := GDScript.new()
	stand_in.source_code = "extends Node\nvar progress := {}\nvar bonfire_lit := true\n"
	stand_in.reload()
	var forest_like: Node = stand_in.new()
	forest_like.progress = {"boss_done": true, "west_done": true, "gate_set": true, "crossing_fire": true,
			"graves_barrows": {"spent": {&"a": true}, "woken": {}}}
	for key in [&"prologue_seen", &"anxiety_spoken", &"apathy_spoken", &"fear_spoken"]:
		Engine.set_meta(key, true)
	Engine.set_meta(&"hero_weapon", GREATSWORD)
	Run.save(&"crossing", forest_like)
	forest_like.free()
	Run.reset()
	_check(Run.has_save() and not Engine.has_meta(&"hero_weapon"), "the save is on disk; a reset leaves it there")
	_check(Run.load_save() and Engine.get_meta(&"hero_weapon", "") == GREATSWORD and Engine.get_meta(&"fear_spoken", false),
			"read back, the run's metas are as they were")
	var resume: Dictionary = Engine.get_meta(Run.RESUME, {})
	_check(resume.get("bonfire") == &"crossing" and resume.get("gatekeeper_done") and resume.get("clearing_lit")
			and (resume.get("progress", {}) as Dictionary).get("boss_done") and resume.progress.graves_barrows.spent.has(&"a"),
			"with the fire, the Gatekeeper beaten and the zones' progress")

	# Продолжить: the court loads, the Thornwood is built under the veil, the hero wakes by the crossing's fire.
	change_scene_to_file(GAME)
	await scene_changed
	var court := current_scene
	var hero := court.get_node("Player") as CharacterBody3D
	var deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < deadline and not (court.zone == &"forest" and hero.is_physics_processing() and hero.can_fight):
		await process_frame
	var forest: Node3D = court.forest
	_check(forest != null and court.zone == &"forest" and hero.can_fight, "Продолжить wakes the hero in the Thornwood")
	if forest == null:
		_finish()
		return
	var fire: Node3D = forest.crossing.bonfire if forest.crossing.prepared else null
	_check(fire != null and hero.global_position.distance_to(fire.global_position) < 4.0,
			"by the crossing's fire (%.1f m)" % (hero.global_position.distance_to(fire.global_position) if fire != null else -1.0))
	_check(hero.weapons.size() == 1 and hero.weapons[0].resource_path == GREATSWORD, "with the greatsword he carried")
	_check(forest.bonfire_lit and forest.crossing.fire_lit() and forest.progress.get("boss_done"), "the fires lit, the Grown-Together dead")
	_check(hero.flask_max == 3, "a flask of three: one and one per fire lit (%d)" % hero.flask_max)
	_check(court.outcome == &"victory" and not court.get_node("Guard").visible, "the Gatekeeper is not at his post")
	await _frames(20)
	var held := 0
	for i in 120:
		await physics_frame
		if hero.is_on_floor():
			held += 1
	_check(held > 100, "standing on the crossing's ground (%d/120 ticks)" % held)

	# Сменить оружие at the fire.
	var changer: Node3D = forest.fire_weapon
	await _frames(5)
	_check(changer.can_change() and changer.prompt.visible, "\"Сменить оружие\" shows over the lit fire")
	changer.open()
	await _frames(3)
	var choice: CanvasLayer = changer.choice
	_check(choice != null and root.get_viewport().gui_get_focus_owner() == choice.cards[2] and not hero.is_physics_processing(),
			"the four frames open on the greatsword, the hero still")
	choice.choose(3)
	await _frames(3)
	var file := ConfigFile.new()
	file.load(Run.path())
	_check(hero.weapons[0].resource_path == HAMMER and Engine.get_meta(&"hero_weapon", "") == HAMMER
			and file.get_value("meta", "hero_weapon", "") == HAMMER and file.get_value("run", "bonfire", "") == "crossing"
			and hero.is_physics_processing(), "the hammer taken, kept in the save at this fire")
	changer.open()
	await _frames(3)
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	Input.parse_input_event(cancel)
	await _frames(3)
	_check(changer.choice == null and hero.weapons[0].resource_path == HAMMER, "Esc leaves the frames with the hammer still in hand")
	# Resting saves the fire.
	Run.erase()
	forest.rest()
	_check(Run.has_save() and Run.load_save() and (Engine.get_meta(Run.RESUME, {}) as Dictionary).get("bonfire") == &"crossing",
			"resting at the fire writes the save")
	# Saved at the court's fire after the Gatekeeper: Продолжить finds him gone and the seal ready.
	Run.erase()
	Engine.set_meta(&"prologue_seen", true)
	Engine.set_meta(&"anxiety_spoken", true)
	Engine.set_meta(&"hero_weapon", HAMMER)
	Run.save(&"court", null, true)
	Run.load_save()
	change_scene_to_file(GAME)
	await scene_changed
	await _frames(5)
	court = current_scene
	_check(court.zone == &"court" and court.outcome == &"victory" and not court.get_node("Guard").visible
			and court.get_node("GatePrompt").visible and court.forest == null, "at the court's fire: the Gatekeeper gone, the seal ready")
	for path in ["res://scenes/expedition/outer_ruins_area.tscn"]:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await process_frame
	Run.erase()
	_finish()


func _finish() -> void:
	print("Save: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
