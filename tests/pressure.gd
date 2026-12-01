extends SceneTree
## How hard a foe presses a hero who keeps moving (docs/enemy-ai.md, "Pressure"): the hero
## circles the foe at a walk (as on the lock-on), stepping in to 1.8 m and back to 3.5 m every
## 3 s, and never strikes back, for 20 s; the foe's landed
## blows and the damage taken are counted. A foe that only swings where the hero stood lands
## little on a moving hero; one that leads its target, turns its swing toward where the hero
## will be and cuts off his path lands often.
##
## Pass --report for the table only.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const KINDS := ["husk", "spearman", "ghoul", "watchman", "hooker", "shieldbearer", "thrower", "brute"]
const SECONDS := 20.0
## A moving hero is hit at least this often (blows per 20 s). The ghoul strikes and springs
## away, so it lands fewer and wears the hero down; the brute is not counted (it hits hard).
const MIN_HITS := 4
## The thrower keeps its distance and throws: fewer, from afar.
const MIN_HITS_THROWER := 2
## The ghoul is the most variable (it strikes and springs away): over the mean of two runs.
const MIN_HITS_GHOUL := 3.0

var _checks := 0
var _failures := 0
var _report := false
var _runs := 0


func _initialize() -> void:
	_report = OS.get_cmdline_user_args().has("--report")
	_run.call_deferred()


func _run() -> void:
	print("%-13s %6s %8s %8s" % ["foe", "hits", "damage", "dmg/hit"])
	var only := []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	for kind: String in KINDS:
		if not only.is_empty() and not kind in only:
			continue
		var result := await _circle(kind)
		print("%-13s %6d %8.0f %8.1f  swings %d" % [kind, result.hits, result.damage, result.damage / maxf(1.0, result.hits), result.swings])
		if kind != "brute":
			var least: float = MIN_HITS_GHOUL if kind == "ghoul" else float(MIN_HITS_THROWER if kind == "thrower" else MIN_HITS)
			var hits := float(result.hits)
			if hits < least or kind == "ghoul":
				# Navigation answers on its own thread, so two runs of the same fight differ by a
				# blow or so: a short count is measured once more and the two averaged.
				var again := await _circle(kind)
				print("%-13s %6d %8.0f %8.1f  swings %d  (second run)" % [kind, again.hits, again.damage, again.damage / maxf(1.0, again.hits), again.swings])
				hits = (hits + float(again.hits)) * 0.5
			_check(hits >= least, "%s lands %.1f blows in %.0f s on a hero circling it" % [kind, hits, SECONDS])
	print("Pressure: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 or _report else 1)


func _circle(kind: String) -> Dictionary:
	change_scene_to_file(ARENA)
	await scene_changed
	# The foes' choices draw on the global generator: the same draws each run, so a count is
	# the foe's, not the dice's.
	seed(hash(kind) + _runs)
	_runs += 1
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old: Node3D = current_scene.get_node("Guard")
	old.process_mode = Node.PROCESS_MODE_DISABLED
	old.global_position = Vector3(40, -30, 40)
	var hero: CharacterBody3D = current_scene.get_node("Player")
	var hero_combat: Node = hero.get_node("Combat")
	hero_combat.max_health = 100000.0
	hero_combat.health = 100000.0
	var foe: CharacterBody3D = (load("res://scenes/expedition/enemies/%s.tscn" % kind) as PackedScene).instantiate()
	foe.set("player", hero)
	foe.set("ai_enabled", true)
	current_scene.add_child(foe)
	foe.global_position = Vector3(0, 0.02, 0)
	hero.global_position = Vector3(0, 0.02, 3.0)
	(foe.get_node("Heading") as Node3D).rotation.y = PI
	var camera: Node3D = hero.get_node("CameraRig")
	# A lambda captures locals by value: count in a shared array.
	var hits := [0]
	hero_combat.struck.connect(func(outcome: StringName, _away: Vector3, _weight: float) -> void:
		if outcome in [&"hurt", &"stagger", &"death", &"guard_break"]:
			hits[0] += 1)
	# Strafing at a walk, as with the lock-on (about 2 m/s).
	Input.action_press(&"move_forward", 0.55)
	var start: float = hero_combat.health
	var swings := 0
	var last_serial := -1
	var branches := {}
	for i in int(SECONDS * 60.0):
		var foe_combat: Node = foe.get_node("Combat")
		if foe_combat.attack != null and foe_combat.action_serial != last_serial:
			last_serial = foe_combat.action_serial
			swings += 1
		var b: StringName = foe.get("debug_branch")
		branches[b] = int(branches.get(b, 0)) + 1
		# Round the foe at a walk, in and out between 1.8 and 3.5 m every 3 s, as a player
		# circling a foe on the lock-on steps in and backs off.
		var out := hero.global_position - foe.global_position
		out.y = 0.0
		var radial := out.normalized() if out.length() > 0.01 else Vector3(0, 0, 1)
		var side := radial.cross(Vector3.UP)
		var ring := 2.65 + 0.85 * sin(i / 60.0 * TAU / 3.0)
		var steer := side + radial * clampf((ring - out.length()) * 1.5, -1.0, 1.0)
		camera.rotation.y = atan2(-steer.x, -steer.z)
		await physics_frame
	Input.action_release(&"move_forward")
	return {hits = hits[0], damage = start - hero_combat.health, swings = swings, branches = branches}


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		if _report:
			print("OVER: ", description)
		else:
			printerr("FAIL: ", description)
	return passed
