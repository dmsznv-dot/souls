extends SceneTree
## A pack keeps the pressure on (scenes/duel/guard.gd, docs/enemy-ai.md "Pack"). Three foes
## stand in a file before the hero, a fourth off to the side. The first sees him and cries out:
## the file joins down the line and comes for the hero (not for the spot of the cry); the one to
## the side, out of earshot of every cry, waits. The first falls: the one to the side learns
## where the hero is and comes too. Six seconds on, all are still hunting him and closer than
## they started; none has turned away.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const FOE := "res://scenes/expedition/enemies/spearman.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old: Node3D = current_scene.get_node("Guard")
	old.process_mode = Node.PROCESS_MODE_DISABLED
	old.remove_from_group(&"foes")
	old.global_position = Vector3(40, -30, 40)
	var hero: CharacterBody3D = current_scene.get_node("Player")
	var hero_combat: Node = hero.get_node("Combat")
	hero_combat.max_health = 100000.0
	hero_combat.health = 100000.0
	hero.global_position = Vector3(0, 0.02, 4.0)
	var foes: Array[CharacterBody3D] = []
	for at: Vector3 in [Vector3(0, 0.02, 0.5), Vector3(0, 0.02, -7.5), Vector3(0, 0.02, -10.5)]:
		foes.append(_spawn(hero, at))
	await _frames(10)
	foes[0].rouse()
	await _frames(30)
	# The one to the side comes in after the cries, facing away, too far to see him.
	foes.append(_spawn(hero, Vector3(6.0, 0.02, -6.0)))
	await _frames(30)
	var start_far := foes[3].global_position.distance_to(hero.global_position)
	var start_file := foes[2].global_position.distance_to(hero.global_position)
	_check(foes[0].is_engaged() and foes[1].is_engaged() and foes[2].is_engaged(), "the first sees him; the file behind joins down the line")
	_check(not foes[3].is_engaged(), "the one to the side, out of earshot, still waits")
	# The first falls.
	var front: Node = foes[0].get_node("Combat")
	front.health = 0.0
	front.defeated.emit()
	await _frames(20)
	_check(foes[3].is_engaged(), "it learns where he is when the first falls, and comes")
	await _frames(360)
	var close := foes[1].global_position.distance_to(hero.global_position)
	var file := foes[2].global_position.distance_to(hero.global_position)
	var far := foes[3].global_position.distance_to(hero.global_position)
	_check(foes[1].is_engaged() and foes[2].is_engaged() and foes[3].is_engaged(), "six seconds on, all still hunt him")
	_check(close < 4.0 and file < start_file - 3.0 and far < start_far - 3.0,
			"and all have come at him (%.1f, %.1f and %.1f m; the last two from %.1f and %.1f m)" % [close, file, far, start_file, start_far])
	print("Pack: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _spawn(hero: CharacterBody3D, at: Vector3) -> CharacterBody3D:
	var foe: CharacterBody3D = (load(FOE) as PackedScene).instantiate()
	foe.set("player", hero)
	foe.set("ai_enabled", true)
	foe.set("leash", 40.0)
	current_scene.add_child(foe)
	foe.global_position = at
	# Facing away from the hero: only the first is turned to him, by the test.
	(foe.get_node("Heading") as Node3D).rotation.y = 0.0
	return foe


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
