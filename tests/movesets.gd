extends SceneTree
## Movesets (docs/movesets.md): every melee weapon has its own light chain, a heavy finisher out
## of a light, a running attack and (but the hammer) a rolling attack. The longsword thrusts and
## the tachi sweeps, so the two swords no longer share a single motion. Each new blow lands.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
## Weapon order on the player: longsword, katana, greatsword, dagger, hammer, staff.
const NAMES := ["longsword", "katana", "greatsword", "dagger", "hammer"]
const RANGE := {0: 1.8, 1: 1.8, 2: 2.0, 3: 1.25, 4: 1.9}

var _player: CharacterBody3D
var _guard: CharacterBody3D
var _hero: Node
var _foe: Node
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_chains()
	await _test_finisher_window()
	await _test_running_and_rolling()
	await _test_whirl()
	await _test_new_blows_land()
	print("Movesets: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


## Plays the light chain as fast as it opens; returns the clips in order.
func _chain(weapon_index: int) -> Array:
	await _arena(6.0, weapon_index)
	var clips := []
	_hero.stamina = 100.0
	_hero.start_light()
	clips.append(_hero.action)
	for i in 400:
		await physics_frame
		_hero.stamina = 100.0
		if _hero.action != &"" and _hero.can_cancel_into(&"light_attack"):
			_hero.cancel_recovery()
			_hero.start_light()
			clips.append(_hero.action)
		elif _hero.action == &"":
			break
	return clips


func _test_chains() -> void:
	var longsword := await _chain(0)
	var tachi := await _chain(1)
	_check(longsword == [&"light", &"light_b", &"lunge_thrust"], "the longsword chains slash, return cut, lunging thrust %s" % [longsword])
	_check(tachi == [&"diag_cut", &"rising_cut", &"sweep_cut"], "the tachi chains a diagonal, a rising cut and a sweep %s" % [tachi])
	var shared := longsword.filter(func(c: StringName) -> bool: return c in tachi)
	_check(shared.is_empty(), "the two swords share no motion")
	await _arena(6.0, 0)
	_hero.start_heavy()
	_check(_hero.action == &"lunge_thrust" and _hero.attack.damage_type == DuelAttack.DamageType.PIERCE, "the longsword's heavy is a lunging thrust")
	var hammer := await _chain(4)
	_check(hammer.size() == 2 and hammer[1] == &"light_b", "the hammer has a backhand return %s" % [hammer])


func _test_finisher_window() -> void:
	for index in NAMES.size():
		await _arena(6.0, index)
		_hero.start_light()
		var link: DuelAttack = _hero.attack
		var opened := -1.0
		for i in 200:
			await physics_frame
			if _hero.can_cancel_into(&"heavy_attack"):
				opened = _hero.action_age
				break
		var recovery_start := link.windup + link.active
		var earliest := recovery_start + link.recovery * minf(link.chain_point, 0.4)
		_hero.cancel_recovery()
		_hero.start_heavy()
		var weapon: SoulsWeapon = _hero.weapon
		_check(opened >= earliest - 0.001 and _hero.attack == weapon.combo_heavy,
				"%s: heavy cuts into the finisher (%s) from %.2f s, not in the windup or the cut" % [NAMES[index], _hero.action, opened])
	await _arena(6.0, 0)
	_hero.start_light()
	await _ticks(90)
	_hero.start_heavy()
	_check(_hero.attack == _hero.heavy_attack, "long after a light, heavy is the plain heavy again")


func _test_running_and_rolling() -> void:
	for index in NAMES.size():
		await _arena(6.0, index)
		var weapon: SoulsWeapon = _hero.weapon
		_hero.running = true
		_hero.start_light()
		var ran: bool = _hero.attack == weapon.running_attack and _hero.combo_step == 1
		await _ticks(90)
		_hero.start_roll(Vector3.FORWARD)
		while _hero.action == &"roll":
			await physics_frame
		_hero.start_light()
		var rolled: bool = weapon.rolling_attack == null or _hero.attack == weapon.rolling_attack
		_check(ran and rolled, "%s: a light from a sprint is the running attack, out of a roll the rolling attack" % NAMES[index])
	await _arena(6.0, 0)
	_hero.start_roll(Vector3.FORWARD)
	while _hero.action == &"roll":
		await physics_frame
	await _ticks(30)
	_hero.start_light()
	_check(_hero.action == &"light", "half a second after a roll a light is the chain's first link again")


func _test_whirl() -> void:
	await _arena(6.0, 1)
	_hero.start_light()
	for i in 200:
		await physics_frame
		if _hero.can_cancel_into(&"heavy_attack"):
			break
	_hero.cancel_recovery()
	_hero.start_heavy()
	var heading: Node3D = _player.get_node("Heading")
	var last := heading.rotation.y
	var turned := 0.0
	while _hero.action == &"spin_slash":
		await physics_frame
		turned += absf(angle_difference(last, heading.rotation.y))
		last = heading.rotation.y
	_check(turned > 5.5, "the tachi's finisher whirls the body round (%.1f rad)" % turned)


func _test_new_blows_land() -> void:
	for index in NAMES.size():
		var weapon: SoulsWeapon = (await _weapon_at(RANGE[index], index))
		var landed := []
		for kind in ["finisher", "running", "rolling", "third"]:
			var definition: DuelAttack = {
				"finisher": weapon.combo_heavy, "running": weapon.running_attack,
				"rolling": weapon.rolling_attack, "third": weapon.light_chain[mini(2, weapon.light_chain.size() - 1)],
			}[kind]
			if definition == null:
				continue
			await _weapon_at(RANGE[index] + (0.9 if kind == "running" else 0.0), index)
			_foe.health = 100.0
			_hero.start_attack(definition)
			await _ticks(int((definition.windup + definition.active + definition.recovery) * 60.0) + 12)
			if _foe.health >= 100.0:
				landed.append("%s missed" % kind)
		_check(landed.is_empty(), "%s: finisher, running, rolling and third blows all land %s" % [NAMES[index], landed])


func _weapon_at(distance: float, index: int) -> SoulsWeapon:
	await _arena(distance, index)
	return _hero.weapon


func _arena(distance: float, weapon_index: int) -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	_player = current_scene.get_node("Player")
	_guard = current_scene.get_node("Guard")
	_hero = _player.get_node("Combat")
	_foe = _guard.get_node("Combat")
	_guard.ai_enabled = false
	_player.global_position = Vector3(0.0, 0.02, 0.0)
	_guard.global_position = Vector3(0.0, 0.02, -distance)
	_guard.get_node("Heading").rotation.y = PI
	await _ticks(4)
	for i in weapon_index:
		_player.cycle_weapon()
	await _ticks(2)


func _ticks(count: int) -> void:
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
