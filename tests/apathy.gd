extends SceneTree
## Apathy at the Thornwood bonfire (scenes/intro/fire_double.gd, scenes/forest/forest_area.gd):
## it sits on a stone by the fire in its ashen colours; near it the bonfire's rest waits and
## "Talk" shows; it says its five slow lines, unnamed, ~отдых~ drawn out in its drawl with a
## sinking sigh; it comes apart into a still heap; then the hero sits on its stone and the film
## camera runs through its set-ups; he gets up, and the bonfire takes a rest again.

const FOREST := "res://scenes/forest/forest.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# The lines are checked as written (Russian), whatever language the settings start in.
	var settings: Node = root.get_node("Settings")
	settings.choice[&"language"] = 0
	settings.apply(&"language")
	Engine.remove_meta(&"apathy_spoken")
	change_scene_to_file(FOREST)
	await scene_changed
	var area := current_scene.get_node("Area")
	var hero := current_scene.get_node("Player") as CharacterBody3D
	while not area.built:
		await physics_frame
	for foe: Node in area.enemies():
		foe.process_mode = Node.PROCESS_MODE_DISABLED
	var apathy: Node3D = area.apathy
	var fire: Vector3 = (area.get("_bonfire") as Node3D).global_position
	_check(apathy != null and apathy.phase == &"waiting", "Apathy sits by the Thornwood bonfire")
	var rig: Node = apathy.get("_rig")
	_check(rig != null and rig.get("shade") == &"apathy", "in its own ashen colours")
	var seat: Vector3 = apathy.seat_position()
	_check(seat.distance_to(fire) > 2.0 and seat.distance_to(fire) < 3.6, "its stone a few steps from the fire (%.1f m)" % seat.distance_to(fire))
	# Close to it: Talk, not Rest.
	hero.global_position = seat + (fire - seat).normalized() * 1.1 + Vector3.UP * 0.1
	await _frames(4)
	_check(apathy.can_talk() and not area.can_rest(), "beside it, it can be spoken to and the bonfire's rest waits")
	var sinks := [0]
	apathy.speech.drawl.connect(func() -> void: sinks[0] += 1)
	var heard: Array[String] = []
	var named := false
	apathy.talk()
	var deadline := Time.get_ticks_msec() + 110000
	while Time.get_ticks_msec() < deadline and apathy.phase != &"done":
		await process_frame
		var shown: String = apathy.speech.shown_text()
		if shown != "" and (heard.is_empty() or heard[-1] != shown):
			heard.append(shown)
		if apathy.speech.get("_name").text != "":
			named = true
	_check(heard.size() == 5 and heard[1] == "Мне кажется, тебе нужен отдых." and heard[4].begins_with("Кстати") and not named,
			"five lines, unnamed, the marks gone from the text, the last pointing to the graveyard (%s)" % [heard])
	var parsed: Array = apathy.speech._parse("Мне кажется, тебе нужен ~отдых~.")
	_check(parsed[1][24] == 3 and parsed[1][0] == 0, "~отдых~ is drawn out, the rest plain")
	_check(sinks[0] == 1 and apathy.speech._has_bank(&"apathy", &"weary") and apathy.speech._has_bank(&"apathy", &"drawl")
			and ResourceLoader.exists("res://assets/audio/speech/apathy/sink.wav"), "its weary voice, and the drawl with a sinking sigh")
	# It fell apart.
	await _frames(240)
	var near := 0
	var still := 0
	for piece: RigidBody3D in apathy.bones:
		if piece.global_position.distance_to(seat) < 2.4 and piece.global_position.y > seat.y - 0.5:
			near += 1
		if piece.freeze or piece.linear_velocity.length() < 0.2:
			still += 1
	_check(apathy.bones.size() >= 12 and near >= apathy.bones.size() * 0.8 and still == apathy.bones.size(),
			"it came apart into a still heap of %d pieces by its stone (%d near)" % [apathy.bones.size(), near])
	for i in 600:
		if _gone(apathy.bones):
			break
		await _frames(1)
	_check(_gone(apathy.bones), "then the heap is gone (within ten seconds)")
	# Sit and watch.
	hero.global_position = seat + (fire - seat).normalized() * 0.9 + Vector3.UP * 0.1
	await _frames(3)
	_check(apathy.can_sit(), "now he can sit on its stone")
	apathy.sit()
	await _frames(3)
	var film := root.get_viewport().get_camera_3d()
	_check(apathy.watch.seated and film != null and film.name == "FireWatchCamera", "seated, the film camera has the view")
	var lenses := {}
	for i in apathy.watch.SHOTS.size():
		await _frames(2)
		lenses[roundi(root.get_viewport().get_camera_3d().fov)] = true
		apathy.watch.next_shot(1)
	_check(lenses.size() >= 5, "its set-ups and lenses run round the fire (%d lenses)" % lenses.size())
	apathy.watch.stand()
	await _frames(3)
	_check(not apathy.watch.seated and hero.is_physics_processing(), "he gets up")
	# On the far side of the fire the bonfire is his again.
	hero.global_position = fire + (fire - seat).normalized() * 1.6 + Vector3.UP * 0.1
	await _frames(3)
	_check(area.can_rest(), "away from the stone the bonfire takes a rest again (fire %.1f m, busy %s, threatened %s, active %s)" % [
			hero.global_position.distance_to(fire), apathy.busy(), area._threatened(), area.active])
	Engine.remove_meta(&"apathy_spoken")
	print("Apathy: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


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
