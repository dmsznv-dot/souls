extends SceneTree
## The opening in the Ash Court (scenes/intro/court_prologue.gd): the hero alone in the black,
## the camera drawing in, his calm lines on their cues with a voice of syllables; the dark
## thins into the court; he gets up by a bonfire with a sword in its ashes, Anxiety sitting
## beside it, the Gatekeeper nowhere; talking to Anxiety, it falls away and the Gatekeeper
## rises. A retry starts at the bonfire with the talk over and the Gatekeeper there.

const COURT := "res://scenes/expedition/boss_court.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.set_meta(&"prologue_in_tests", true)
	Engine.remove_meta(&"prologue_seen")
	Engine.remove_meta(&"anxiety_spoken")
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
	var label: Label = prologue.speech.get_node("Control/Line") if prologue.speech.has_node("Control/Line") else prologue.speech.find_child("Line", true, false)
	var deadline := Time.get_ticks_msec() + 40000
	var near := far
	while Time.get_ticks_msec() < deadline and prologue.phase == &"intro":
		await process_frame
		if label.text != "" and (heard.is_empty() or heard[-1] != label.text):
			heard.append(label.text)
		var cam := root.get_viewport().get_camera_3d()
		if cam != null and cam.name == "PrologueCamera":
			near = minf(near, cam.global_position.distance_to(hero.global_position))
	_check(heard.size() == prologue.INTRO_LINES.size() and heard[0].begins_with("Мы все"), "the four lines are spoken in order (%d: %s)" % [heard.size(), heard])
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
	prologue.talk()
	deadline = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline and prologue.phase != &"done":
		await process_frame
	await physics_frame
	_check(prologue.phase == &"done" and not is_instance_valid(prologue.anxiety) and guard.visible and guard.ai_enabled,
			"after the talk Anxiety is gone and the Gatekeeper stands ready")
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
